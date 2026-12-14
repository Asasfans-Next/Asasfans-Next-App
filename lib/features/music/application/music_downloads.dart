import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/music_download_store.dart';
import '../data/music_stream_repository.dart';
import '../domain/music_track.dart';

/// Songs saved for offline play, and those still downloading. The player
/// asks [of] before it requests a stream.
class MusicDownloads extends ChangeNotifier {
  MusicDownloads(this._store, this._streams);
  final MusicDownloadStore _store;
  final MusicStreamRepository _streams;
  var _done = <String, MusicDownload>{};
  final _progress = <String, double>{};
  final _cancels = <String, CancelToken>{};
  Future<void>? _loading;
  bool _loaded = false;
  bool _failed = false;
  bool _disposed = false;

  bool get loaded => _loaded;

  /// The saved songs could not be read.
  bool get failed => _failed;

  /// Newest first.
  List<MusicDownload> get items =>
      _done.values.toList()..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  int get bytes => _done.values.fold(0, (sum, item) => sum + item.bytes);
  MusicDownload? of(String id) => _done[id];

  /// Whether [track] can be saved to the device: only songs with a source
  /// that is one file of the song itself, not a stretch of a whole replay.
  Future<bool> canDownload(MusicTrack track) async {
    final first = (await _streams.sources(track.id)).firstOrNull;
    return first != null && first.kind != MusicSourceKind.replay;
  }

  /// 0–1 while [id] is downloading.
  double? progressOf(String id) => _progress[id];

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final items = await _store.list();
      _done = {for (final item in items) item.track.id: item};
    } on Object {
      _failed = true;
    }
    _loaded = true;
    _notify();
  }

  /// Songs of a [downloadAll] still to go: how many are done of how many.
  ({int done, int total})? get batch => _batch;
  ({int done, int total})? _batch;

  /// The [downloadAll] under way, if any; [cancelAll] lets it go.
  int? _run;
  var _runs = 0;
  String? _batchCurrent;

  /// Saves [track]. Returns why it failed, or null once saved or cancelled.
  Future<String?> download(MusicTrack track) async =>
      (await _save(track)).message;

  /// Saves each of [tracks] not saved yet, one after another, so the
  /// service is not asked for many at once. A song the service will not
  /// serve is passed over; a failed request stops the rest, as an offline
  /// queue would only fail again. Returns why it stopped or what was
  /// passed over, or null. A second call while one runs does nothing.
  Future<String?> downloadAll(List<MusicTrack> tracks) async {
    if (_run != null) return null;
    final run = _run = ++_runs;
    bool stopped() => _run != run || _disposed;
    try {
      await load();
      if (stopped()) return null;
      final todo = [
        for (final track in tracks)
          if (!_done.containsKey(track.id)) track,
      ];
      if (todo.isEmpty) return null;
      _batch = (done: 0, total: todo.length);
      _notify();
      var passed = 0;
      for (final (index, track) in todo.indexed) {
        _batchCurrent = track.id;
        final (:message, :fatal) = await _save(track, abandoned: stopped);
        // What a cancelled run ended with is no longer news.
        if (stopped()) return null;
        if (fatal) return message;
        if (message != null) passed++;
        _batch = (done: index + 1, total: todo.length);
        _notify();
      }
      return passed == 0 ? null : '$passed 首暂时无法下载，已跳过';
    } finally {
      if (_run == run) {
        _run = null;
        _batch = null;
        _batchCurrent = null;
        _notify();
      }
    }
  }

  /// Stops a [downloadAll], the song under way included; what was saved
  /// stays, and another run can start at once.
  void cancelAll() {
    if (_run == null) return;
    _run = null;
    _batch = null;
    if (_batchCurrent case final id?) cancel(id);
    _batchCurrent = null;
    _notify();
  }

  /// Each song's save under way, cancelled ones included until they end.
  final _saving = <String, Future<({String? message, bool fatal})>>{};

  /// Why [track] was not saved, and whether that would stop any other song
  /// from saving too. A save of it already under way is waited for, so one
  /// cancelled a moment ago is not taken for done; if meanwhile the caller
  /// was [abandoned], or this was disposed, nothing more is asked for.
  Future<({String? message, bool fatal})> _save(
    MusicTrack track, {
    bool Function()? abandoned,
  }) async {
    final id = track.id;
    // A [cancel] meanwhile reaches a request still waiting its turn too.
    final cancels = _cancelled[id] ?? 0;
    for (var earlier = _saving[id]; earlier != null; earlier = _saving[id]) {
      await earlier;
    }
    if (_disposed ||
        (abandoned?.call() ?? false) ||
        (_cancelled[id] ?? 0) != cancels) {
      return (message: null, fatal: false);
    }
    final run = _saveNow(track);
    _saving[id] = run;
    try {
      return await run;
    } finally {
      if (identical(_saving[id], run)) unawaited(_saving.remove(id));
    }
  }

  Future<({String? message, bool fatal})> _saveNow(MusicTrack track) async {
    final id = track.id;
    // The listing clears unfinished files, so it runs before any download.
    await load();
    if (_failed) return (message: '无法读取本机已下载的歌', fatal: true);
    if (_done.containsKey(id)) return (message: null, fatal: false);
    final cancel = _cancels[id] = CancelToken();
    _progress[id] = 0;
    _notify();
    MusicStream? stream;
    try {
      stream = await _streams.resolve(id);
      if (stream == null) {
        return (message: '「${track.title}」暂时无法下载', fatal: false);
      }
      var shown = 0;
      _done[id] = await _store.save(
        track,
        stream,
        cancel: cancel,
        onProgress: (received, total) {
          if (total <= 0) return;
          final percent = received * 100 ~/ total;
          if (percent == shown) return;
          shown = percent;
          _progress[id] = received / total;
          _notify();
        },
      );
      return (message: null, fatal: false);
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) return (message: null, fatal: false);
      if (stream?.source.neteaseId case final key?) _streams.invalidate(key);
      return (message: '「${track.title}」下载失败，请检查网络', fatal: true);
    } on Object {
      return (message: '「${track.title}」下载失败', fatal: true);
    } finally {
      _progress.remove(id);
      _cancels.remove(id);
      _notify();
    }
  }

  /// How many times each song's download was cancelled, so a request that
  /// waited behind the cancelled one does not start it again.
  final _cancelled = <String, int>{};

  void cancel(String id) {
    _cancelled[id] = (_cancelled[id] ?? 0) + 1;
    _cancels[id]?.cancel();
  }

  /// Returns why it failed, or null once removed.
  Future<String?> delete(String id) async {
    final item = _done[id];
    if (item == null) return null;
    try {
      await _store.delete(item);
    } on Object {
      return '「${item.track.title}」删除失败';
    }
    _done.remove(id);
    _notify();
    return null;
  }

  /// Removes every saved song. Returns how many could not be removed, or
  /// null once all are gone.
  Future<String?> deleteAll() async {
    var failed = 0;
    for (final item in List.of(_done.values)) {
      try {
        await _store.delete(item);
        _done.remove(item.track.id);
      } on Object {
        failed++;
      }
    }
    _notify();
    return failed == 0 ? null : '$failed 首删除失败';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final token in _cancels.values) {
      token.cancel();
    }
    super.dispose();
  }
}
