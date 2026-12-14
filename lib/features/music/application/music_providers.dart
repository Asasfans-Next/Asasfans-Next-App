import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;

import '../../../core/config/app_version.dart';
import '../../../core/storage/storage_providers.dart';
import '../../preferences/application/preferences_controller.dart';
import '../data/music_catalog_repository.dart';
import '../data/music_download_store.dart';
import '../data/music_queue_store.dart';
import '../data/music_recent_store.dart';
import '../data/music_stream_repository.dart';
import '../domain/music_track.dart';
import 'music_audio_handler.dart';
import 'music_browse.dart';
import 'music_downloads.dart';
import 'music_recent.dart';

final musicDioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'User-Agent': appUserAgent},
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});
final musicCatalogRepositoryProvider = Provider(
  (ref) => MusicCatalogRepository(ref.watch(musicDioProvider)),
);
final musicCatalogProvider = FutureProvider<MusicCatalog>(
  (ref) => ref.watch(musicCatalogRepositoryProvider).load(),
);
final musicStreamRepositoryProvider = Provider(
  (ref) => MusicStreamRepository(
    ref.watch(musicDioProvider),
    api: ref.watch(asfmApiProvider),
    lookup: ref.watch(musicLookupProvider).current,
  ),
);

/// Saved songs live beside the personal database, outside it and backups.
final musicDownloadsProvider = ChangeNotifierProvider<MusicDownloads>((ref) {
  final downloads = MusicDownloads(
    MusicDownloadStore(
      ref.watch(musicDioProvider),
      () async => Directory(
        path.join(path.dirname(await resolvePersonalDatabasePath()), 'music'),
      ),
    ),
    ref.watch(musicStreamRepositoryProvider),
  );
  unawaited(downloads.load());
  return downloads;
});
final musicMoreMembersProvider = StateProvider<bool>((ref) => false);

/// Every day a song of this title was sung, newest first, from the catalogue
/// on the device; members who have left only once 更多成员 is open.
final musicVersionsProvider = Provider.autoDispose
    .family<List<MusicTrack>, String>((ref, title) {
      final key = musicTitleKey(title);
      final more = ref.watch(musicMoreMembersProvider);
      return musicTitles([
            for (final song
                in ref.watch(musicCatalogProvider).valueOrNull?.tracks ??
                    const <MusicTrack>[])
              if (musicTitleKey(song.title) == key &&
                  (more || !song.hasMoreMembers))
                song,
          ]).firstOrNull?.versions ??
          const [];
    });

/// A title for the music page to search for when it next builds, as a
/// global search's 查看全部 leaves it.
final musicKeywordRequestProvider = StateProvider<String?>((ref) => null);

/// Songs that began to play, beside the personal database and outside
/// backups.
final musicRecentProvider = ChangeNotifierProvider<MusicRecent>((ref) {
  final recent = MusicRecent(
    MusicRecentStore(
      () async => File(
        path.join(
          path.dirname(await resolvePersonalDatabasePath()),
          'music_recent.json',
        ),
      ),
    ),
  );
  unawaited(recent.load());
  return recent;
});

/// The last run's queue, beside the personal database and outside backups.
final musicQueueStoreProvider = Provider(
  (ref) => MusicQueueStore(
    () async => File(
      path.join(
        path.dirname(await resolvePersonalDatabasePath()),
        'music_queue.json',
      ),
    ),
  ),
);

final musicAudioHandlerProvider = ChangeNotifierProvider<MusicAudioHandler>((
  ref,
) {
  final downloads = ref.read(musicDownloadsProvider);
  final recent = ref.read(musicRecentProvider);
  final handler = MusicAudioHandler(
    ref.read(musicStreamRepositoryProvider),
    offline: downloads.of,
    downloadsReady: downloads.load(),
    onPlay: recent.add,
  );
  ref.listen(
    preferencesControllerProvider.select((s) => s.values.musicLoudnessEnabled),
    (_, enabled) {
      unawaited(handler.setLoudnessEnabled(enabled));
    },
    fireImmediately: true,
  );
  ref.listen(
    preferencesControllerProvider.select((s) => s.values.musicVolume),
    (_, volume) => unawaited(handler.setVolume(volume)),
    fireImmediately: true,
  );
  _keepQueue(ref, handler, ref.read(musicQueueStoreProvider));
  return handler;
});

/// Puts back the last run's queue, paused where it stopped, then keeps the
/// file in step: when the songs or the current one change, when playback
/// pauses, every half minute while it plays and when the app is hidden.
void _keepQueue(Ref ref, MusicAudioHandler handler, MusicQueueStore store) {
  var ready = false;
  var revision = handler.queueRevision;
  var index = handler.index;
  var playing = handler.playing;
  var position = handler.position;
  var savedAt = DateTime.now();
  var writing = Future<void>.value();
  void save() {
    // Until the old queue has been read, an empty one must not erase it.
    if (!ready) return;
    savedAt = DateTime.now();
    final tracks = handler.tracks.toList();
    final at = handler.index;
    final position = handler.position;
    writing = writing.then((_) => store.write(tracks, at, position)).catchError(
      (Object _) {
        // The next change tries again; playback does not depend on it.
      },
    );
  }

  void changed() {
    final moved = handler.queueRevision != revision || handler.index != index;
    final paused = playing && !handler.playing;
    // While paused the position only moves by a seek.
    final sought = !handler.playing && handler.position != position;
    revision = handler.queueRevision;
    index = handler.index;
    playing = handler.playing;
    position = handler.position;
    if (moved ||
        paused ||
        sought ||
        (playing &&
            DateTime.now().difference(savedAt) > const Duration(seconds: 30))) {
      save();
    }
  }

  handler.addListener(changed);
  // The half-minute save and a seek while paused only show in the position.
  handler.positionListenable.addListener(changed);
  final lifecycle = AppLifecycleListener(onHide: save);
  ref.onDispose(() {
    handler.removeListener(changed);
    handler.positionListenable.removeListener(changed);
    lifecycle.dispose();
  });
  unawaited(
    store.read().then((saved) {
      if (saved != null) {
        handler.restore(saved.tracks, index: saved.index, at: saved.at);
      }
      ready = true;
    }),
  );
}
