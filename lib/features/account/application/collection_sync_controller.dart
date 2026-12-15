import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../../core/storage/local_database.dart';
import '../../library/data/cloud_collections.dart';
import '../../library/data/cloud_music.dart';
import '../../library/domain/library_repository.dart';
import '../../music/data/asfm_api.dart';
import '../../music/domain/music_track.dart';
import '../domain/main_account.dart';
import 'main_account_controller.dart';

class CollectionSyncController extends ChangeNotifier {
  CollectionSyncController(this.account, this.db, this.library, this.lookup) {
    _subscription = library.collectionChanges.listen((_) => schedule());
  }
  final MainAccountController account;
  final LocalDatabase db;
  final LibraryRepository library;

  /// The radio's current records for kept song ids, 500 at most a call.
  final Future<FmLookup> Function(List<String> ids) lookup;

  /// Kept song ids looked up in this run: each is checked once for a new
  /// number in the radio's catalogue.
  final _checked = <String>{};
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

  Future<void> _syncMusic(
    String token,
    String owner,
    bool Function() active,
  ) async {
    final api = account.api;
    final music = CloudMusic(db, owner);
    final songs = await music.pending();
    for (var offset = 0; offset < songs.length; offset += 100) {
      final batch = songs.sublist(offset, min(offset + 100, songs.length));
      await api.fmSyncFavorites(token, [
        for (final row in batch)
          (op: row['op'] as String, id: (row['key'] as String).substring(5)),
      ]);
      if (!active()) return;
      await music.acknowledge(batch);
    }
    var remote = await api.fmFavorites(token);
    if (!active()) return;
    // A song new to this device needs its record; one the radio has since
    // renumbered moves to its new id, oldest first so the order holds.
    final local = await music.ids();
    final asked = [
      for (final entry in remote.reversed)
        if (!local.contains(entry.id) || !_checked.contains(entry.id)) entry.id,
    ];
    final found = <String, MusicTrack>{};
    final renumbered = <FmOp>[];
    for (var start = 0; start < asked.length; start += 500) {
      final chunk = asked.sublist(start, min(start + 500, asked.length));
      final result = await lookup(chunk);
      if (!active()) return;
      for (final id in chunk) {
        _checked.add(id);
        if (result.performances[id] case final song?) {
          found[song.id] = song.track;
          if (song.id != id) {
            renumbered.addAll([
              (op: 'remove', id: id),
              (op: 'add', id: song.id),
            ]);
          }
        } else if (result.removed[id] case final removal?
            when removal.title.trim().isNotEmpty) {
          found[id] = MusicTrack(
            id: id,
            date: null,
            title: removal.title,
            members: const [],
            duration: Duration.zero,
            status: '',
          );
        }
      }
    }
    for (var offset = 0; offset < renumbered.length; offset += 100) {
      await api.fmSyncFavorites(
        token,
        renumbered.sublist(offset, min(offset + 100, renumbered.length)),
      );
      if (!active()) return;
    }
    if (renumbered.isNotEmpty) {
      remote = await api.fmFavorites(token);
      if (!active()) return;
    }
    await music.reconcile(remote, found);
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
