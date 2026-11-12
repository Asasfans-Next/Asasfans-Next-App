import 'calendar_event.dart';

/// Classifies events for display only.
///
/// The bot drops non-livestreams at the source. The app keeps every event and
/// applies these rules at presentation time, so birthdays and anniversaries
/// stay in the model and remain visible under "all".
abstract final class EventClassifier {
  static const liveKeywords = {
    '直播',
    '开播',
    'live',
    '突击',
    '2d',
    '节目',
    '综艺',
    '线下',
    '歌会',
    '歌杂',
    '杂谈',
    '电台',
    '联动',
    '游戏',
    '演唱会',
    'birthday live',
    'sing',
  };

  static const nonLiveKeywords = {'投稿', '翻唱发布', '周边', '纪念', '生日', '周年', '首发'};

  /// Members offered as calendar filters. Dropping an entry only stops
  /// classifying and filtering by that name; it never hides an event, and the
  /// event keeps its own title, description and categories unchanged.
  static const memberAliases = <String, List<String>>{
    '贝拉': ['贝拉', 'bella'],
    '嘉然': ['嘉然', 'diana'],
    '乃琳': ['乃琳', 'eileen'],
    '心宜': ['心宜', 'fiona'],
    '思诺': ['思诺', 'gladys'],
    'A-SOUL': ['a-soul', 'asoul', '一个魂'],
  };

  /// A scheduled programme entry, not a report of a live channel's real state.
  /// A cancelled one is no broadcast: no reminder, no live mark.
  static EventKind classify(CalendarEvent event) =>
      event.isCancelled ? EventKind.other : kindOf(event);

  /// What the entry is by its own words, cancelled or not, so a filter
  /// keeps a cancelled broadcast among the broadcasts.
  static EventKind kindOf(CalendarEvent event) {
    if (event.allDay) return EventKind.other;
    if (event.sourceUrl?.host.toLowerCase().contains('live.bilibili.com') ??
        false) {
      return EventKind.live;
    }
    final text = [
      event.title,
      event.location,
      ...event.categories,
    ].join(' ').toLowerCase();
    if (liveKeywords.any(text.contains)) return EventKind.live;
    if (nonLiveKeywords.any(text.contains)) return EventKind.other;
    // An unlabelled timed entry on this calendar is a broadcast by default.
    return EventKind.live;
  }

  /// Members named anywhere in the event text, in a stable order.
  static List<String> members(CalendarEvent event) {
    final text = [
      event.title,
      event.location,
      event.description,
      ...event.categories,
      ...event.members,
    ].join(' ').toLowerCase();
    return List.unmodifiable(
      memberAliases.entries
          .where((entry) => entry.value.any(text.contains))
          .map((entry) => entry.key),
    );
  }
}

/// A Bilibili search for the recording of a stream that has ended: its
/// members' names among long videos put up from its start to five days on,
/// or to [now]. A phone's app search takes the keyword alone, so the month
/// (Beijing time, as uploads name it) goes into it instead.
Uri calendarReplayLink(
  CalendarEvent event,
  List<String> members, {
  required bool mobile,
  required DateTime now,
}) {
  final start = event.start.toUtc();
  var keyword = '直播录像 ${members.join(' ')}';
  if (mobile) {
    final beijing = start.add(const Duration(hours: 8));
    keyword += ' ${beijing.year}.${beijing.month}';
    return Uri.https('search.bilibili.com', '/all', {'keyword': keyword});
  }
  final end = start.add(const Duration(days: 5));
  final until = end.isBefore(now.toUtc()) ? end : now.toUtc();
  return Uri.https('search.bilibili.com', '/all', {
    'keyword': keyword,
    'pubtime_begin_s': '${start.millisecondsSinceEpoch ~/ 1000}',
    'pubtime_end_s': '${until.millisecondsSinceEpoch ~/ 1000}',
    'duration': '4',
  });
}
