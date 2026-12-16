import '../data/asfm_api.dart';
import '../data/music_stream_repository.dart';
import '../domain/music_track.dart';

final _ignored = RegExp(r'[\p{P}\p{White_Space}]', unicode: true);

String _key(String text) {
  // Fold full-width Latin letters and digits before comparing mixed scripts.
  final folded = String.fromCharCodes([
    for (final c in text.runes) c >= 0xff01 && c <= 0xff5e ? c - 0xfee0 : c,
  ]);
  return folded.toLowerCase().replaceAll(_ignored, '');
}

/// Repeated choruses match by occurrence, including earlier untimed lines.
MusicLyricLine? findMatchingLyricLine(
  List<MusicLyricLine> lines,
  int index,
  List<MusicLyricLine> candidate,
) {
  if (index < 0 || index >= lines.length) return null;
  final key = _key(lines[index].text);
  if (key.isEmpty) return null;
  var occurrence = lines
      .take(index + 1)
      .where((l) => _key(l.text) == key)
      .length;
  for (final entry in candidate) {
    if (_key(entry.text) == key && --occurrence == 0) return entry;
  }
  return null;
}

/// Source offsets are measured before clipping. For a replay, lyricsTiming
/// already maps the replay start back to the original recording.
Duration? lyricPlaybackTime(
  Duration? at,
  Iterable<MusicSource> segments,
  FmLyrics lyrics,
) {
  if (at == null || at.isNegative || !lyrics.live) return null;
  var elapsed = Duration.zero;
  for (final segment in segments) {
    final (:source, :start) = segment.lyricsTiming;
    final offset = lyrics.offsets[source];
    final length = segment.end == null ? null : segment.end! - segment.start;
    if (lyrics.audioSource == 'any' ||
        lyrics.audioSource == source ||
        offset != null) {
      final relative =
          at +
          Duration(
            microseconds: ((offset ?? 0) * Duration.microsecondsPerSecond)
                .round(),
          ) -
          start;
      if (relative.inMicroseconds >= -1000 &&
          (length == null || relative < length)) {
        return elapsed + (relative.isNegative ? Duration.zero : relative);
      }
    }
    if (length != null) elapsed += length;
  }
  return null;
}

typedef LyricVersion = ({
  MusicTrack track,
  MusicSourceKind source,
  Duration at,
});
typedef LyricMatches = ({List<LyricVersion> matches, bool failed});

/// Only the first target of each kind can be selected by the player.
Iterable<MusicSource> _targets(List<MusicSource> available) sync* {
  final seen = <MusicSourceKind>{};
  for (final item in available) {
    if (seen.add(item.kind)) yield item;
  }
}

Future<MusicSourceKind?> findSyncSource(
  AsfmApi api,
  MusicStreamRepository streams,
  String id,
  MusicSourceKind? current,
  List<MusicSourceKind> available,
) async {
  for (final target in _targets(await streams.sources(id))) {
    if (target.kind == current || !available.contains(target.kind)) continue;
    try {
      final data = await api.lyrics(id, source: target.lyricsTiming.source);
      if (parseLyrics(data.text ?? '').lines.any(
        (line) => lyricPlaybackTime(line.at, target.segments, data) != null,
      )) {
        return target.kind;
      }
    } on Exception {
      // Other sources can still provide a usable timeline.
      continue;
    }
  }
  return null;
}

// Kept for the run, as the web radio keeps them, so asking again at
// another line does not fetch the work and every version's lyrics anew.
final _works = <String, Future<FmWork>>{};
final _lyrics = <(String, String?), Future<FmLyrics>>{};

Future<T> _remember<K, T>(
  Map<K, Future<T>> cache,
  K key,
  Future<T> Function() load,
) => cache[key] ??= load().catchError((Object error, StackTrace stack) {
  cache.remove(key);
  Error.throwWithStackTrace(error, stack);
});

Future<LyricMatches> findLyricVersions(
  AsfmApi api,
  MusicStreamRepository streams, {
  required String workId,
  required String id,
  required MusicSourceKind? preferred,
  required MusicSourcePreference preference,
  required bool fromReplay,
  required List<MusicLyricLine> lines,
  required int index,
}) async {
  final work = await _remember(_works, workId, () => api.work(workId));
  var failed = false;
  Future<LyricVersion?> match(FmPerformance version) async {
    final targets = _targets(await streams.sources(version.id)).toList();
    var priority = targets.indexWhere((t) => t.kind == preferred);
    if (priority < 0 && targets.length > 1) {
      final ordered = await streams.playbackSources(
        version.id,
        targets,
        preference,
        fromReplay: fromReplay,
      );
      priority = targets.indexOf(ordered.first);
    }
    if (priority > 0) targets.insert(0, targets.removeAt(priority));
    var loaded = false;
    for (final target in targets) {
      try {
        final source = target.lyricsTiming.source;
        final data = await _remember(_lyrics, (
          version.id,
          source,
        ), () => api.lyrics(version.id, source: source));
        loaded = true;
        final parsed = parseLyrics(data.text ?? '');
        if (!parsed.timed) continue;
        final line = findMatchingLyricLine(lines, index, parsed.lines);
        final at = lyricPlaybackTime(line?.at, target.segments, data);
        if (at != null) {
          return (track: version.track, source: target.kind, at: at);
        }
      } on Exception {
        continue;
      }
    }
    if (!loaded && targets.isNotEmpty) failed = true;
    return null;
  }

  final results = await Future.wait([
    for (final version in work.performances)
      if (version.id != id && version.hasLyrics) match(version),
  ]);
  return (matches: results.nonNulls.toList(), failed: failed);
}
