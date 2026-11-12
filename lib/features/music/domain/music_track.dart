import 'dart:math' as math;

class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.date,
    required this.title,
    required this.members,
    required this.duration,
    required this.status,
  });
  final String id;
  final DateTime date;
  final String title;
  final List<String> members;
  final Duration duration;
  final String status;
  bool get hasMoreMembers => members.any(const {'向晚', '珈乐'}.contains);
  bool get isLive => status.toLowerCase().contains('live');
  String get singers => members.join('、');
  String get dateLabel =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}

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
    days.putIfAbsent(track.date, () => []).add(track);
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
      if (track.date.year == day.year &&
          track.date.month == day.month &&
          track.date.day == day.day &&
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
    days.add(DateTime(track.date.year, track.date.month, track.date.day));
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
      MusicTitle(versions..sort((a, b) => b.date.compareTo(a.date))),
  ]..sort((a, b) {
    final count = b.versions.length.compareTo(a.versions.length);
    return count != 0 ? count : b.latest.date.compareTo(a.latest.date);
  });
}

String musicDuration(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

/// 60% is the unattenuated reference; the upper range gives extra gain.
double musicVolume(double gain, {double volume = .6}) =>
    volume / .6 * math.pow(10, gain / 20).toDouble();

/// The studio's search vocabulary changes when the group expands.
String musicSearchMembers(MusicTrack track) {
  final expanded = track.date.isAfter(DateTime(2023, 10, 15));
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
  var keyword = '${replay ? '直播录像' : track.title} ${musicSearchMembers(track)}';
  if (mobile) keyword += ' ${track.date.year}.${track.date.month}';
  final query = <String, String>{'keyword': keyword};
  if (!mobile) {
    // Calendar dates are from the studio's Beijing-time catalogue.
    final start = DateTime.utc(
      track.date.year,
      track.date.month,
      track.date.day,
    ).subtract(const Duration(hours: 8));
    final end = start.add(const Duration(days: 5));
    final current = (now ?? DateTime.now()).toUtc();
    query['pubtime_begin_s'] = '${start.millisecondsSinceEpoch ~/ 1000}';
    query['pubtime_end_s'] =
        '${(end.isBefore(current) ? end : current).millisecondsSinceEpoch ~/ 1000}';
    if (replay) query['duration'] = '4';
  }
  return Uri.https('search.bilibili.com', '/all', query);
}

/// A day's songs as plain text to pass on: the date and count, then one
/// numbered line per song with who sang it.
String musicDayText(List<MusicTrack> day) {
  final date = day.first.date;
  return [
    '${date.year}年${date.month}月${date.day}日 歌回 · ${day.length} 首',
    for (final (index, song) in day.indexed)
      '${index + 1}. ${song.title} · ${song.members.join('、')}',
  ].join('\n');
}
