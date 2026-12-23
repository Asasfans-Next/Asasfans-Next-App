import 'dart:math' as math;

/// One sung performance from the radio's catalogue (A-SOUL FM), or a saved
/// snapshot of one. [id] is the radio's performance id: a NetEase song id,
/// or one of the prefixed forms [isMusicId] accepts. The fields after
/// [status] are null for snapshots saved before the radio catalogue.
class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.date,
    required this.title,
    required this.members,
    required this.duration,
    required this.status,
    this.workId,
    this.sessionId,
    this.versionType,
    this.cover,
    this.frame,
  });
  final String id;

  /// The Beijing calendar day it was sung, null for a release without one.
  final DateTime? date;
  final String title;
  final List<String> members;

  /// Zero when the catalogue has no reliable length.
  final Duration duration;
  final String status;

  /// The song (work) this is a version of.
  final String? workId;

  /// The live session it was sung in.
  final String? sessionId;

  /// One of the keys of [musicVersionLabels].
  final String? versionType;

  /// The cover image as the catalogue gives it, an https URL.
  final String? cover;

  /// A still from the replay, used instead of [cover] when the cover is a
  /// generic one; resolved with [musicImageUrl].
  final String? frame;

  /// Whether this is a release from QQ 音乐: [date] is when it came out.
  bool get isRelease => id.startsWith('qq:');

  bool get isLive => status.toLowerCase().contains('live');
  String get singers => members.join('、');
  String get dateLabel => switch (date) {
    final date? =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}',
    null => '',
  };

  /// [dateLabel] for a line of its own words, telling a release's date apart.
  String get dateLine => isRelease ? '发行于 $dateLabel' : dateLabel;

  /// What kind of version this is, empty when unknown.
  String get versionLabel => musicVersionLabels[versionType] ?? '';
}

/// The radio's version types and how the app names them.
const musicVersionLabels = {
  'live_clip': '现场',
  'live_replay': '录播',
  'studio_remix': '精修',
  'official_cover': '官方翻唱',
  'official_mv': '官方 MV',
  'original_recording': '原曲',
};

final _musicIds = RegExp(
  r'^(?:[1-9][0-9]{0,15}'
  r'|qq:[1-9][0-9]{0,15}'
  r'|bili:BV[0-9A-Za-z]{10}(?::p[1-9][0-9]*)?'
  r'|(?:sweep|audio):BV[0-9A-Za-z]{10}:p[1-9][0-9]*:(?:0|[1-9][0-9]*)'
  r'|vtb:A[0-9]{6})$',
);

/// Whether [id] is a radio performance id.
bool isMusicId(String id) => id.length <= 64 && _musicIds.hasMatch(id);

/// The device-local day a catalogue day falls on, as a UTC-carried date.
/// The catalogue gives each song its Beijing day without a time; streams
/// are mostly in the Beijing evening, so 20:00 that day stands for when it
/// was sung. [offset] replaces the device's own zone, for tests.
DateTime musicLocalDay(DateTime date, {Duration? offset}) {
  final evening = DateTime.utc(date.year, date.month, date.day, 12);
  final local = offset == null ? evening.toLocal() : evening.add(offset);
  return DateTime.utc(local.year, local.month, local.day);
}

String musicDuration(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

/// 60% is the unattenuated reference; the upper range gives extra gain.
double musicVolume(double gain, {double volume = .6}) =>
    volume / .6 * math.pow(10, gain / 20).toDouble();

/// The studio's search vocabulary changes when the group expands.
String musicSearchMembers(MusicTrack track) {
  final expanded = track.date?.isAfter(DateTime(2023, 10, 15)) ?? true;
  final newer = track.members.contains('心宜') || track.members.contains('思诺');
  if (expanded &&
      track.members.length >= 5 &&
      track.members.contains('心宜') &&
      track.members.contains('思诺')) {
    return '枝江';
  }
  if (track.members.length >= 3 && (!expanded || !newer)) return 'A-SOUL';
  return track.members.join(' ');
}

Uri musicSearchLink(
  MusicTrack track, {
  required bool replay,
  required bool mobile,
  DateTime? now,
}) {
  final date = track.date;
  var keyword = '${replay ? '直播录像' : track.title} ${musicSearchMembers(track)}';
  if (mobile && date != null) keyword += ' ${date.year}.${date.month}';
  final query = <String, String>{'keyword': keyword};
  if (!mobile && date != null) {
    // Catalogue dates are Beijing calendar days.
    final start = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).subtract(const Duration(hours: 8));
    final end = start.add(const Duration(days: 5));
    final current = (now ?? DateTime.now()).toUtc();
    query['pubtime_begin_s'] = '${start.millisecondsSinceEpoch ~/ 1000}';
    query['pubtime_end_s'] =
        '${(end.isBefore(current) ? end : current).millisecondsSinceEpoch ~/ 1000}';
  }
  if (!mobile && replay) query['duration'] = '4';
  return Uri.https('search.bilibili.com', '/all', query);
}

/// Where a song is played from. The radio may offer several for one
/// performance; `MusicStreamRepository.playbackSources` orders them.
enum MusicSourceKind {
  studio('网易云精修'),
  netease('网易云'),
  bilibili('B 站'),
  replay('录播'),
  cdn('AS CDN');

  const MusicSourceKind(this.label);
  final String label;
}

typedef MusicWord = ({String text, int startMs, int durationMs});

/// UTF-16 offsets match TextPainter, Core Text, Android Paint and Windows.
typedef LyricSweep = ({int from, int to, double fraction});

/// One line of lyrics; [at] is where it starts in the audio being played,
/// null for lyrics without times.
class MusicLyricLine {
  const MusicLyricLine(this.at, this.text, [this.words = const []]);
  final List<MusicWord> words;
  final Duration? at;
  final String text;

  LyricSweep? sweepAt(Duration position) {
    if (at == null || words.isEmpty) return null;
    final elapsed =
        (position - at!).inMicroseconds / Duration.microsecondsPerMillisecond;
    var from = 0;
    for (final word in words) {
      final to = from + word.text.length;
      if (elapsed < word.startMs + word.durationMs) {
        return (
          from: from,
          to: to,
          fraction: ((elapsed - word.startMs) / word.durationMs).clamp(
            0.0,
            1.0,
          ),
        );
      }
      from = to;
    }
    return (from: from, to: from, fraction: 1.0);
  }
}

class MusicLyrics {
  const MusicLyrics(this.lines);
  final List<MusicLyricLine> lines;
  bool get timed => lines.isNotEmpty && lines.first.at != null;

  /// The line sung at [position], -1 before the first.
  int indexAt(Duration position) {
    if (!timed) return -1;
    var index = -1;
    for (final (i, line) in lines.indexed) {
      if (line.at! > position) break;
      index = i;
    }
    return index;
  }
}

/// [text] as lines: LRC time tags give each line its start (several tags
/// repeat a line), shifted by [shift]; text without tags is kept untimed.
/// Blank lines and metadata tags are dropped.
MusicLyrics parseLyrics(
  String text, {
  Duration shift = Duration.zero,
  Map<int, List<MusicWord>> wordTimings = const {},
}) {
  final offsetTag = RegExp(r'\[offset:([+-]?\d+)\]', caseSensitive: false);
  final offset = Duration(
    milliseconds: int.tryParse(offsetTag.firstMatch(text)?[1] ?? '') ?? 0,
  );
  final tag = RegExp(r'\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]');
  final timed = <MusicLyricLine>[];
  final plain = <MusicLyricLine>[];
  for (final raw in text.replaceAll(offsetTag, '').split(RegExp(r'\r?\n'))) {
    final matches = tag.allMatches(raw).toList();
    final words = raw.replaceAll(tag, '').trim();
    if (matches.isEmpty) {
      if (words.isNotEmpty && !RegExp(r'^\[[a-z]+:').hasMatch(words)) {
        plain.add(MusicLyricLine(null, words));
      }
      continue;
    }
    if (words.isEmpty) continue;
    for (final match in matches) {
      final at = Duration(
        milliseconds:
            (int.parse(match.group(1)!) * 60000 +
                    double.parse(match.group(2)!.replaceAll(':', '.')) * 1000)
                .round(),
      );
      final adjusted = at + offset;
      timed.add(
        MusicLyricLine(
          (adjusted.isNegative ? Duration.zero : adjusted) + shift,
          words,
        ),
      );
    }
  }
  if (timed.isEmpty) return MusicLyrics(List.unmodifiable(plain));
  // Equal timestamps keep the LRC order used by the server.
  final order = {for (final (i, line) in timed.indexed) line: i};
  timed.sort(
    (a, b) =>
        a.at == b.at ? order[a]!.compareTo(order[b]!) : a.at!.compareTo(b.at!),
  );
  for (final (i, line) in timed.indexed) {
    final words = wordTimings[i];
    if (words != null && words.map((w) => w.text).join() == line.text) {
      timed[i] = MusicLyricLine(line.at, line.text, words);
    }
  }
  return MusicLyrics(List.unmodifiable(timed));
}

enum MusicPlayMode { list, shuffle, one }

enum MusicListEnd {
  loop('从头继续'),
  stop('停止');

  const MusicListEnd(this.label);
  final String label;
}

enum MusicSourcePreference {
  lyrics('歌词同步优先'),
  studio('精修优先'),
  live('直播原声优先');

  const MusicSourcePreference(this.label);
  final String label;
}
