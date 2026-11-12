import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/music_recent_store.dart';
import '../domain/music_track.dart';

/// The songs that began to play, newest first, each once, at most [limit].
class MusicRecent extends ChangeNotifier {
  MusicRecent(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final MusicRecentStore _store;
  final DateTime Function() _now;
  static const limit = 100;

  List<MusicPlay> _plays = const [];
  List<MusicPlay> get plays => _plays;
  bool _loaded = false;
  bool get loaded => _loaded;
  Future<void>? _loading;
  var _writing = Future<void>.value();
  bool _disposed = false;

  Future<void> load() => _loading ??= _store.read().then((plays) {
    // A play recorded while the file was read stays on top.
    final seen = {for (final play in _plays) play.track.id};
    _plays = [
      ..._plays,
      ...plays.where((play) => !seen.contains(play.track.id)),
    ].take(limit).toList();
    _loaded = true;
    _notify();
  });

  void add(MusicTrack track) {
    _plays = [
      (track: track, playedAt: _now().toUtc()),
      ..._plays.where((play) => play.track.id != track.id),
    ].take(limit).toList();
    _notify();
    _save();
  }

  /// Empties the list once the file is gone; a failed removal throws and
  /// leaves the list as it was, so it does not come back on the next run.
  Future<void> clear() {
    final run = _writing
        .then((_) => load())
        .then((_) => _store.write(const []));
    _writing = run.catchError((Object _) {});
    return run.then((_) {
      _plays = const [];
      _notify();
    });
  }

  /// Writes the list as it is by then, after the first read, so an early
  /// play never overwrites the older ones.
  void _save() {
    _writing = _writing
        .then((_) => load())
        .then((_) => _store.write(_plays))
        .catchError((Object _) {
          // The list in memory stays right; the next play tries again.
        });
    unawaited(_writing);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
