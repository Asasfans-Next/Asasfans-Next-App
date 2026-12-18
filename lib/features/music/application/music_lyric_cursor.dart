import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/music_track.dart';
import 'music_audio_handler.dart';
import 'music_browse.dart';
import 'music_providers.dart';

/// The lyric line sung now and the one after it, for the floating lyrics
/// and anything else that shows one line at a time. It notifies only when
/// the line changes, not with every position tick.
class MusicLyricCursor extends ChangeNotifier {
  MusicLyricCursor(this._handler, this.lyrics) {
    _handler.positionListenable.addListener(_moved);
    _handler.addListener(_playback);
    _playback();
  }

  final MusicAudioHandler _handler;
  final sweep = ValueNotifier<LyricSweep?>(null);
  late final _hasWords =
      lyrics?.lines.any((line) => line.words.isNotEmpty) ?? false;
  Timer? _clock;

  void _playback() {
    if (_hasWords && _handler.playing && !_handler.loading) {
      _clock ??= Timer.periodic(
        const Duration(seconds: 1) ~/ 30,
        (_) => _moved(),
      );
    } else {
      _clock?.cancel();
      _clock = null;
    }
    _moved();
  }

  /// The playing song's lyrics; null while loading, after a failure and
  /// when the song has none.
  final MusicLyrics? lyrics;

  /// The line sung now, -1 before the first line and without times.
  int get index => _index;
  var _index = -1;

  /// The lyrics follow the audio being played.
  bool get synced => lyrics?.timed ?? false;

  MusicLyricLine? get current => synced && _index >= 0 ? _line(_index) : null;

  /// The line after [current]; the first line before the singing starts.
  MusicLyricLine? get next => synced ? _line(_index + 1) : null;

  MusicLyricLine? _line(int at) {
    final lines = lyrics!.lines;
    return at >= 0 && at < lines.length ? lines[at] : null;
  }

  void _moved() {
    final position = _handler.position;
    final at = lyrics?.indexAt(position) ?? -1;
    final changed = at != _index;
    _index = at;
    sweep.value = current?.sweepAt(position);
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _handler.removeListener(_playback);
    _handler.positionListenable.removeListener(_moved);
    sweep.dispose();
    super.dispose();
  }
}

/// [MusicLyricCursor] over [musicLyricsProvider]; a new cursor for each
/// song and each time its lyrics load.
final musicLyricCursorProvider =
    ChangeNotifierProvider.autoDispose<MusicLyricCursor>((ref) {
      final handler = ref.watch(musicAudioHandlerProvider.notifier);
      final lyrics = ref.watch(musicLyricsProvider).valueOrNull;
      return MusicLyricCursor(handler, lyrics);
    });
