import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../../core/storage/local_database.dart';
import '../../library/data/cloud_collections.dart';
import '../../library/data/cloud_music.dart';
import '../../library/data/library_codec.dart';
import '../../library/domain/library_repository.dart';
import '../domain/main_account.dart';
import 'main_account_controller.dart';

class CollectionSyncController extends ChangeNotifier {
  CollectionSyncController(this.account, this.db, this.library) {
    _subscription = library.collectionChanges.listen((_) => schedule());
  }
  final MainAccountController account;
  final LocalDatabase db;
  final LibraryRepository library;
  late final StreamSubscription<int> _subscription;
  Timer? _timer;
  bool busy = false;
  bool _closed = false;
  bool _again = false;
  String? error;
  DateTime? syncedAt;
  int unknownCount = 0;
  void _notify() {
    if (!_closed) notifyListeners();
  }

  void schedule({Duration delay = const Duration(seconds: 3)}) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (busy) {
        _again = true;
      } else {
        unawaited(sync());
      }
    });
  }

  Future<void> sync() async {
    final session = account.session;
    if (_closed || busy || session == null) return;
    bool active() => !_closed && account.session?.token == session.token;
    busy = true;
    error = null;
    _notify();
    final store = CloudCollections(db, session.user.id);
    try {
      await account.api.me(session.token);
      if (!active()) return;
      final pending = await store.pending(all: true);
      final unknown = <String>{};
      for (var offset = 0; offset < pending.length; offset += 200) {
        final batch = pending.sublist(
          offset,
          min(offset + 200, pending.length),
        );
        final missing = await account.api.push(session.token, [
          for (final row in batch) {'key': row['key'], 'op': row['op']},
        ]);
        if (!active()) return;
        await store.acknowledge(batch, missing);
        unknown.addAll(missing);
      }
      final remote = await account.api.favorites(session.token);
      if (!active()) return;
      await store.reconcile(remote);
      if (!active()) return;
      library.notifyCloudCommit();
      await _syncMusic(session.token, session.user.id, active);
      if (!active()) return;
      library.notifyCloudCommit();
      unknownCount = unknown.length;
      syncedAt = DateTime.now();
    } on MainAccountFailure catch (failure) {
      if (active()) {
        if (failure.expired) {
          await account.expire(session.token);
        } else {
          error = failure.message;
        }
      }
    } catch (_) {
      if (active()) error = '收藏同步失败，请重试';
    } finally {
      busy = false;
      _notify();
      if (_again && !_closed) {
        _again = false;
        schedule();
      }
    }
  }

  /// Kept songs go as changes and come back whole; a playlist goes whole,
  /// the last one sent standing, and comes back when its version moved.
  Future<void> _syncMusic(
    String token,
    String owner,
    bool Function() active,
  ) async {
    final api = account.api;
    final music = CloudMusic(db, owner);
    final songs = await music.pending('song');
    // In small calls: at most 100 changes and about 40 KB each.
    for (var offset = 0; offset < songs.length;) {
      final batch = <SqlRow>[];
      final ops = <Map<String, Object?>>[];
      var bytes = 0;
      while (offset < songs.length && batch.length < 100 && bytes < 40000) {
        final row = songs[offset++];
        batch.add(row);
        final id = (row['key'] as String).substring(5);
        if (row['op'] == 'remove') {
          ops.add({'op': 'remove', 'id': id});
        } else if (row['snapshot'] case final String snapshot) {
          // A song that cannot be synced stays on the device only.
          final song = cloudSong(LibraryCodec.decodeSong(snapshot));
          if (song != null) {
            ops.add({
              'op': 'add',
              'song': song,
              'addedAt': DateTime.fromMillisecondsSinceEpoch(
                row['added_at'] as int,
                isUtc: true,
              ).toIso8601String(),
            });
            bytes += utf8.encode(jsonEncode(ops.last)).length;
          }
        }
      }
      if (ops.isNotEmpty) await api.pushSongs(token, ops);
      if (!active()) return;
      await music.acknowledge(batch);
    }
    final kept = await api.songs(token);
    if (!active()) return;
    await music.reconcileSongs(kept);

    for (final row in await music.pending('playlist')) {
      final id = (row['key'] as String).substring(9);
      final local = row['op'] == 'add' ? await music.playlist(id) : null;
      if (row['op'] == 'remove') {
        await api.deletePlaylist(token, id);
      } else if (local != null) {
        final version = await api.putPlaylist(token, id, local.name, [
          for (final track in local.tracks) ?cloudSong(track),
        ]);
        if (!active()) return;
        await music.pushed(row, id, version);
        continue;
      }
      if (!active()) return;
      await music.acknowledge([row]);
    }
    final remote = await api.playlists(token);
    if (!active()) return;
    final settled = await music.settledVersions();
    for (final playlist in remote) {
      if (settled[playlist.id] == playlist.version) continue;
      final whole = await api.playlist(token, playlist.id);
      if (!active()) return;
      if (whole != null) await music.replace(whole);
    }
    await music.keepOnly(remote.map((playlist) => playlist.id));
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
