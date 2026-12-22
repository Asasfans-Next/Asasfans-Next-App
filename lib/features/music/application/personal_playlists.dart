import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/storage/storage_providers.dart';
import '../../account/application/main_account_providers.dart';
import '../../account/data/main_account_api.dart';
import '../../account/domain/main_account.dart';
import '../data/asfm_api.dart';
import '../data/playlist_cache.dart';
import '../domain/personal_playlist.dart';
import 'music_browse.dart';

final playlistSessionProvider = Provider(
  (ref) => ref.watch(mainAccountControllerProvider.select((v) => v.session)),
);

final personalPlaylistsProvider = Provider.autoDispose((ref) {
  final session = ref.watch(playlistSessionProvider);
  if (session == null) return null;
  return PersonalPlaylists(
    ref.watch(mainAccountApiProvider).playlists,
    session,
    ref.watch(asfmApiProvider),
    PlaylistCache(resolvePersonalDatabasePath, session.user.id),
  );
});

final playlistShelfProvider = FutureProvider.autoDispose((ref) async {
  final library = ref.watch(personalPlaylistsProvider);
  return library == null ? <PlaylistEntry>[] : await library.entries();
});

typedef PlaylistKey = ({String id, bool shared});
final playlistDetailProvider = FutureProvider.autoDispose
    .family<PlaylistDetail, PlaylistKey>((ref, key) async {
      if (key.shared) {
        final fm = ref.watch(asfmApiProvider);
        final list = await ref
            .watch(mainAccountApiProvider)
            .playlists
            .resolve(key.id);
        return (
          list: list,
          songs: await playlistSongs(fm, list.ids),
          offline: false,
        );
      }
      final library = ref.watch(personalPlaylistsProvider);
      if (library == null) throw const MainAccountFailure('登录后查看我的歌单');
      return library.open(key.id);
    });

Future<List<PlaylistSong>> playlistSongs(AsfmApi api, List<String> ids) async {
  final seen = <String>{};
  final rows = <PlaylistSong>[];
  for (var start = 0; start < ids.length;) {
    var end = start;
    var size = 0;
    while (end < ids.length &&
        size + Uri.encodeComponent(ids[end]).length + 5 <= 7200) {
      size += Uri.encodeComponent(ids[end++]).length + 5;
    }
    final chunk = ids.sublist(start, end);
    final result = await api.lookup(chunk);
    for (final original in chunk) {
      final song = result.performances[original];
      final removal = result.removed[original];
      final track = song?.track;
      final id = track?.id ?? original;
      if (seen.add(id)) {
        rows.add((
          id: id,
          title: track?.title ?? removal?.title ?? original,
          track: track,
          date: track?.date ?? removal?.date,
          order: song?.trackOrder,
        ));
      }
    }
    start = end;
  }
  return rows;
}

class PersonalPlaylists {
  PersonalPlaylists(this.api, this.session, this.fm, this.cache);
  final AccountPlaylists api;
  final MainSession session;
  final AsfmApi fm;
  final PlaylistCache cache;

  Future<List<PlaylistEntry>> entries() async {
    try {
      final entries = await api.list(session.token);
      await cache.saveEntries(entries);
      return entries;
    } on MainAccountFailure catch (e) {
      if (!e.unavailable) rethrow;
      final entries = await cache.entries();
      if (entries == null) rethrow;
      return entries;
    }
  }

  Future<PlaylistDetail> open(String id) async {
    if (!RegExp(
      r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$',
    ).hasMatch(id)) {
      throw const MainAccountFailure('歌单编号无效');
    }
    try {
      final list = await api.get(session.token, id);
      final detail = (
        list: list,
        songs: await playlistSongs(fm, list.ids),
        offline: false,
      );
      await cache.save(detail);
      return detail;
    } on Object catch (e) {
      if (e is! ApiFailure && !(e is MainAccountFailure && e.unavailable)) {
        rethrow;
      }
      final cached = await cache.get(id);
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<PersonalPlaylist> add(
    String id,
    String name,
    List<String> ids, {
    required bool create,
  }) async {
    final existing = create ? null : await api.get(session.token, id);
    final order = existing == null
        ? <String>{}
        : (await playlistSongs(
            fm,
            existing.ids,
          )).map((song) => song.id).toSet();
    final before = order.length;
    order.addAll(ids);
    if (ids.isNotEmpty && before == order.length) {
      throw const MainAccountFailure('所选演唱已经在歌单里');
    }
    return api.save(
      session.token,
      PersonalPlaylist(
        id,
        existing?.name ?? name,
        existing?.revision ?? 0,
        false,
        order.toList(),
      ),
    );
  }
}
