import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account/application/main_account_controller.dart';
import '../../account/application/main_account_providers.dart';
import '../../account/domain/main_account.dart';
import '../../library/data/cloud_music.dart';

enum MusicRecentStatus { idle, loading, ready, error }

/// Recent plays of the account with a verified email; null for visitors,
/// who keep none. A new account gets a new store, which reads at once.
final musicRecentProvider = ChangeNotifierProvider<MusicRecent?>((ref) {
  if (ref.watch(collectionOwnerProvider) == 'local') return null;
  final recent = MusicRecent(ref.read(mainAccountControllerProvider));
  // Providers are made while a frame builds; the read starts after it.
  scheduleMicrotask(recent.load);
  return recent;
});

/// One account's recent plays and whether it keeps new ones, held in memory
/// only. Reads, plays, deletes and the switch go out one at a time in the
/// order they start, so a late play cannot come back after a clear and a
/// read cannot undo a later change.
class MusicRecent extends ChangeNotifier {
  MusicRecent(this.account);
  final MainAccountController account;

  /// As many plays as the account keeps.
  static const max = 200;

  /// Newest first; null until a read succeeds.
  List<FmEntry>? items;
  bool historyEnabled = true;
  var status = MusicRecentStatus.idle;

  /// Whether the last read that ended succeeded; a new read leaves it as it
  /// was until it ends.
  var _lastReadOk = false;
  Future<void>? _loading;
  Future<void> _queue = Future.value();
  var _closed = false;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  /// Sends one request in turn with the token signed in when its turn comes;
  /// [apply] runs only if that token is still signed in. A 401 signs out.
  Future<void> _send<T>(
    Future<T> Function(String token) send,
    void Function(T result) apply,
  ) {
    final task = _queue.then((_) async {
      final token = account.session?.token;
      if (_closed || token == null) {
        throw const MainAccountFailure('登录状态已变化，请重试');
      }
      try {
        final result = await send(token);
        if (!_closed && account.session?.token == token) {
          apply(result);
          _notify();
        }
      } on MainAccountFailure catch (failure) {
        if (failure.expired) await account.expire(token);
        rethrow;
      }
    });
    _queue = task.then((_) {}, onError: (Object _) {});
    return task;
  }

  /// Reads the account's plays; a read under way is shared. Never throws:
  /// a failed read sets [status] to error and keeps what was read before.
  Future<void> load() {
    if (_loading case final loading?) return loading;
    status = MusicRecentStatus.loading;
    _notify();
    final task =
        _send(account.api.fmRecent, (result) {
          items = result.items;
          historyEnabled = result.historyEnabled;
          _lastReadOk = true;
          status = MusicRecentStatus.ready;
        }).catchError((Object _) {
          _lastReadOk = false;
          status = MusicRecentStatus.error;
          _notify();
        });
    _loading = task.whenComplete(() => _loading = null);
    return _loading!;
  }

  /// A round of [id] was heard. It goes out only while the last read
  /// succeeded and keeping is on; otherwise a read goes first, since another
  /// device may have just turned keeping on. A play that fails to go out is
  /// dropped, as on the web.
  Future<void> record(String id) async {
    bool keeping() => _lastReadOk && historyEnabled;
    if (status != MusicRecentStatus.loading && !keeping()) unawaited(load());
    try {
      await _send(
        (token) async => keeping() ? account.api.fmRecord(token, id) : null,
        (recorded) {
          if (recorded == null) return;
          if (!recorded) {
            historyEnabled = false;
            return;
          }
          items = [
            (id: id, at: DateTime.now().millisecondsSinceEpoch),
            ...?items?.where((item) => item.id != id),
          ].take(max).toList();
        },
      );
    } on Object catch (_) {}
  }

  /// Deletes one song, under every id the account kept it by.
  Future<void> forget(Set<String> ids) => _send(
    (token) =>
        Future.wait([for (final id in ids) account.api.fmForget(token, id)]),
    (_) => items = [...?items?.where((item) => !ids.contains(item.id))],
  );

  Future<void> clear() =>
      _send(account.api.fmForgetAll, (_) => items = const []);

  /// Off keeps no new plays and leaves the kept ones.
  Future<void> setHistoryEnabled(bool enabled) => _send(
    (token) => account.api.fmKeepHistory(token, enabled),
    (saved) => historyEnabled = saved,
  );
}
