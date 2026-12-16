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
    _moved();
  }

  final MusicAudioHandler _handler;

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
    final at = lyrics?.indexAt(_handler.position) ?? -1;
    if (at == _index) return;
    _index = at;
    notifyListeners();
  }

  @override
  void dispose() {
    _handler.positionListenable.removeListener(_moved);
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
