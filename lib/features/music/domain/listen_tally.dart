/// A round of one song counts as heard once this much of it has played.
const listenThreshold = Duration(seconds: 10);

/// How long one round of one song has really played, for recent plays.
///
/// A run of progress starts where playback does and breaks at a seek, a new
/// load or a pause; inside a run every step forward counts, a step back does
/// not. Positions are within the whole song, so a change of source keeps the
/// round going. A round counts once. Playing a song to its end closes its
/// round, so playing it again, as repeat-one does, starts the next one; a
/// song shorter than [listenThreshold] counts when it plays to its end.
class ListenTally {
  String? _key;

  /// The last position of the current run; null once it broke.
  Duration? _last;
  var _played = Duration.zero;
  var _counted = false;

  /// Whether the position got where it is by playing, not by a jump.
  var _advanced = false;

  /// A position while playing; true when the round just counted.
  bool progress(String key, Duration at) {
    if (key != _key) _start(key);
    final last = _last;
    _last = at;
    if (last == null || at == last) return false;
    if (at < last) {
      _advanced = false;
      return false;
    }
    _advanced = true;
    _played += at - last;
    return _settle(_played >= listenThreshold);
  }

  /// A seek or a new load: what it skips does not count.
  void jump() {
    _last = null;
    _advanced = false;
  }

  /// Playback stopped at [at]; returns as [progress] does.
  bool pause(String key, Duration at) {
    final counted = progress(key, at);
    _last = null;
    return counted;
  }

  /// The song, [length] long, played to its end at [at]; returns as
  /// [progress] does.
  bool finish(String key, Duration at, Duration length) {
    final counted = progress(key, at);
    final short = _settle(_advanced && length < listenThreshold);
    _start(key);
    return counted || short;
  }

  /// Another song: the next position starts a new round.
  void reset() => _start(null);

  bool _settle(bool reached) {
    if (!reached || _counted) return false;
    _counted = true;
    return true;
  }

  void _start(String? key) {
    _key = key;
    _last = null;
    _played = Duration.zero;
    _counted = false;
    _advanced = false;
  }
}
