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
    this.graduated = false,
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

  /// A member who has since left sang in it.
  final bool graduated;

  bool get hasMoreMembers =>
      graduated || members.any(const {'向晚', '珈乐'}.contains);
  bool get isLive => status.toLowerCase().contains('live');
  String get singers => members.join('、');
  String get dateLabel => switch (date) {
    final date? =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}',
    null => '',
  };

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
  r'|bili:BV[0-9A-Za-z]{10}'
  r'|(?:sweep|audio):BV[0-9A-Za-z]{10}:p[1-9][0-9]*:(?:0|[1-9][0-9]*)'
  r'|vtb:A[0-9]{6})$',
);

/// Whether [id] is one of the radio's five performance id forms.
bool isMusicId(String id) => id.length <= 64 && _musicIds.hasMatch(id);

/// One day's 歌回, songs in catalogue order. A group stream has songs sung
/// by different sets of members, so the day, not the singers, is the unit.
class MusicSession {
  const MusicSession(this.date, this.tracks);
  final DateTime date;
  final List<MusicTrack> tracks;

  /// Everyone who sang that day, in the order they first appear.
  List<String> get members => [
    ...{for (final track in tracks) ...track.members},
  ];
}

/// [tracks] grouped by day, newest day first or, with [oldest], oldest
/// first; within a day the catalogue's own order is kept.
List<MusicSession> musicSessions(
  Iterable<MusicTrack> tracks, {
  bool oldest = false,
}) {
  final days = <DateTime, List<MusicTrack>>{};
  for (final track in tracks) {
    if (track.date case final date?) {
      days.putIfAbsent(date, () => []).add(track);
    }
  }
  final sessions =
      [
        for (final MapEntry(:key, :value) in days.entries)
          MusicSession(key, value),
      ]..sort(
        (a, b) => oldest ? a.date.compareTo(b.date) : b.date.compareTo(a.date),
      );
  return sessions;
}

/// The 歌回 of a stream that began at [start]: songs the catalogue dates to
/// that Beijing calendar day and that one of [members] sang. 'A-SOUL' is
/// the whole group, so a group stream takes every song of the day. Songs
/// with members who have left stay out unless [moreMembers] is on.
List<MusicTrack> musicOfStream(
  Iterable<MusicTrack> tracks, {
  required DateTime start,
  required List<String> members,
  bool moreMembers = false,
}) {
  final day = start.toUtc().add(const Duration(hours: 8));
  final group = members.contains('A-SOUL');
  return [
    for (final track in tracks)
      if (track.date case final date?
          when date.year == day.year &&
              date.month == day.month &&
              date.day == day.day &&
              (moreMembers || !track.hasMoreMembers) &&
              (group || track.members.any(members.contains)))
        track,
  ];
}

/// The device-local day a catalogue day falls on, as a UTC-carried date.
/// The catalogue gives each song its Beijing day without a time; streams
/// are mostly in the Beijing evening, so 20:00 that day stands for when it
/// was sung. [offset] replaces the device's own zone, for tests.
DateTime musicLocalDay(DateTime date, {Duration? offset}) {
  final evening = DateTime.utc(date.year, date.month, date.day, 12);
  final local = offset == null ? evening.toLocal() : evening.add(offset);
  return DateTime.utc(local.year, local.month, local.day);
}

/// The sessions sung on [today]'s month and day in an earlier year, both
/// read as days on the device ([offset] stands in for its zone in tests).
List<MusicSession> musicEarlierYears(
  Iterable<MusicSession> sessions,
  DateTime today, {
  Duration? offset,
}) => [
  for (final session in sessions)
    if (musicLocalDay(session.date, offset: offset) case final day
        when day.year < today.year &&
            day.month == today.month &&
            day.day == today.day)
      session,
];

/// What a list of 歌回 adds up to: how many songs were sung, on how many
/// days, and how many of them each singer was in, most first.
class MusicTally {
  const MusicTally({
    required this.performances,
    required this.days,
    required this.members,
  });
  final int performances;
  final int days;
  final List<(String, int)> members;
}

MusicTally musicTally(Iterable<MusicTrack> tracks) {
  final days = <DateTime>{};
  final counts = <String, int>{};
  var performances = 0;
  for (final track in tracks) {
    performances++;
    if (track.date case final date?) {
      days.add(DateTime(date.year, date.month, date.day));
    }
    for (final member in track.members) {
      counts[member] = (counts[member] ?? 0) + 1;
    }
  }
  return MusicTally(
    performances: performances,
    days: days.length,
    members: [for (final entry in counts.entries) (entry.key, entry.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2)),
  );
}

/// Two 歌回 are the same song when their titles match, ignoring case and
/// spaces.
String musicTitleKey(String title) =>
    title.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// One song across every day it was sung: its versions newest first.
class MusicTitle {
  const MusicTitle(this.versions);
  final List<MusicTrack> versions;
  String get title => versions.first.title;
  MusicTrack get latest => versions.first;

  /// Everyone who sang it, in the order they first appear.
  List<String> get members => [
    ...{for (final track in versions) ...track.members},
  ];
}

/// [tracks] merged by title, the most often sung first; a tie goes to the
/// one sung most recently.
List<MusicTitle> musicTitles(Iterable<MusicTrack> tracks) {
  final byTitle = <String, List<MusicTrack>>{};
  for (final track in tracks) {
    byTitle.putIfAbsent(musicTitleKey(track.title), () => []).add(track);
  }
  return [
    for (final versions in byTitle.values)
      MusicTitle(versions..sort((a, b) => _newer(a.date, b.date))),
  ]..sort((a, b) {
    final count = b.versions.length.compareTo(a.versions.length);
    return count != 0 ? count : _newer(a.latest.date, b.latest.date);
  });
}

/// Newest first, undated last.
int _newer(DateTime? a, DateTime? b) => switch ((a, b)) {
  (final a?, final b?) => b.compareTo(a),
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
};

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

/// A day's songs as plain text to pass on: the date and count, then one
/// numbered line per song with who sang it.
String musicDayText(List<MusicTrack> day) {
  final date = day.first.date;
  return [
    if (date != null)
      '${date.year}年${date.month}月${date.day}日 歌回 · ${day.length} 首'
    else
      '歌回 · ${day.length} 首',
    for (final (index, song) in day.indexed)
      '${index + 1}. ${song.title} · ${song.members.join('、')}',
  ].join('\n');
}

/// Where a song is played from. The radio may offer several for one
/// performance; the player tries them in this order unless one is chosen.
enum MusicSourceKind {
  studio('精修版'),
  netease('网易云'),
  bilibili('B 站'),
  replay('录播');

  const MusicSourceKind(this.label);
  final String label;
}

/// One line of lyrics; [at] is where it starts in the audio being played,
/// null for lyrics without times.
class MusicLyricLine {
  const MusicLyricLine(this.at, this.text);
  final Duration? at;
  final String text;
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
MusicLyrics parseLyrics(String text, {Duration shift = Duration.zero}) {
  final tag = RegExp(r'\[(\d{1,3}):(\d{1,2}(?:\.\d{1,3})?)\]');
  final timed = <MusicLyricLine>[];
  final plain = <MusicLyricLine>[];
  for (final raw in text.split(RegExp(r'\r?\n'))) {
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
                    double.parse(match.group(2)!) * 1000)
                .round(),
      );
      timed.add(MusicLyricLine(at + shift, words));
    }
  }
  if (timed.isEmpty) return MusicLyrics(List.unmodifiable(plain));
  timed.sort((a, b) => a.at!.compareTo(b.at!));
  return MusicLyrics(List.unmodifiable(timed));
}
