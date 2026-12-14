import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/calendar_follow_selection.dart';
import '../application/calendar_reminders.dart';
import '../domain/calendar_agenda.dart';
import '../domain/calendar_event.dart';
import '../domain/event_classifier.dart';
import '../../library/presentation/calendar_follow_button.dart';
import '../../music/application/music_browse.dart';
import '../../music/application/music_providers.dart';
import '../../music/data/asfm_api.dart';
import '../../music/presentation/music_browse_views.dart';
import '../../music/domain/music_track.dart';
import '../../music/presentation/music_widgets.dart';

Future<void> showCalendarEvent(
  BuildContext context,
  CalendarEvent event, {
  Uri? source,
}) => showAppSheet<void>(
  context,
  // Half height first, for when and what; the rest is a pull away. A wide
  // window centres one panel, so it opens at the height it keeps.
  detents: MediaQuery.sizeOf(context).width >= AppTokens.expanded
      ? const [.80]
      : const [.60, .92],
  maxWidth: 680,
  builder: (_) => CalendarEventDetail(event: event, source: source),
);

const _cast = ['嘉然', '乃琳', '贝拉', '心宜', '思诺'];

/// Who appears, for the colour strip: the group mark stands for everyone.
List<String> calendarEventCast(CalendarEvent event) {
  final members = EventClassifier.members(event);
  return members.contains('A-SOUL') ? _cast : members;
}

/// A solo event wears its member's support colour; a shared or group event
/// wears the group colour, dimmed so it does not glare.
Color calendarEventColor(CalendarEvent event) {
  final members = EventClassifier.members(event);
  return members.length == 1 && members.single != 'A-SOUL'
      ? AppTheme.memberColors[members.single]!
      : Color.lerp(AppTheme.memberColors['A-SOUL'], Colors.black, .18)!;
}

final _tag = RegExp(r'【([^】]*)】');
final _colon = RegExp('[:：]');

/// An event title split for display.
/// 【突击】嘉然突击：【突击】一起看… → 突击 / 嘉然突击 / 【突击】一起看…
({String headline, String subtitle, String label, bool live})
calendarEventParts(CalendarEvent event) {
  final title = event.title.trim();
  final split = title.indexOf(_colon);
  final head = (split < 0 ? title : title.substring(0, split))
      .replaceAll(_tag, '')
      .trim();
  final rest = split < 0 ? '' : title.substring(split + 1).trim();
  final live = EventClassifier.classify(event) == EventKind.live;
  return (
    headline: head.isNotEmpty
        ? head
        : rest.isNotEmpty
        ? rest
        : '未命名安排',
    subtitle: head.isNotEmpty ? rest : '',
    label:
        _tag.firstMatch(title)?.group(1)?.split('/').first.trim() ??
        (live ? '直播' : '日程'),
    live: live,
  );
}

/// Where an event stands against [now], by its schedule alone: still to
/// come (and how soon), under way, or over. A schedule, not a report of a
/// live room; cancelled and all-day events have no such state.
String? calendarEventTiming(CalendarEvent event, DateTime now) {
  if (event.isCancelled || event.allDay) return null;
  if (!now.isBefore(event.end) && event.end.isAfter(event.start)) {
    return '已结束';
  }
  if (!now.isBefore(event.start)) {
    return event.end.isAfter(event.start) ? '进行中' : '已结束';
  }
  final left = event.start.difference(now);
  if (left.inMinutes < 1) return '即将开始';
  if (left.inMinutes < 60) return '还有 ${left.inMinutes} 分钟';
  if (left.inHours < 24) {
    final minutes = left.inMinutes % 60;
    return minutes == 0
        ? '还有 ${left.inHours} 小时'
        : '还有 ${left.inHours} 小时 $minutes 分';
  }
  return '${left.inDays} 天后';
}

/// One agenda line: time, who (a bar in their colours), what, and its kind
/// in words. [highlight] lifts the line onto a wash of its member's colour
/// with how soon it starts, for the next thing on a day; given [now], a
/// line that is over steps back.
class CalendarAgendaRow extends ConsumerWidget {
  const CalendarAgendaRow({
    required this.event,
    this.showDay = false,
    this.today,
    this.now,
    this.highlight = false,
    this.keyword,
    super.key,
  });
  final CalendarEvent event;

  /// What a search found this by, marked in the headline.
  final String? keyword;

  /// Show which day, for an event that is not on the list's own day.
  final bool showDay;

  /// The local day the list is anchored to, for 今天/明天 labels.
  final DateTime? today;

  /// The present moment, when the line should say where it stands.
  final DateTime? now;
  final bool highlight;

  static const _inset = 10.0;
  static const _barWidth = 4.0;
  static const _barGap = 12.0;

  /// The time column: as wide as its widest words at this text size, so the
  /// rows of a list line up and a time never breaks across lines when the
  /// type is large.
  static double _timeWidth(BuildContext context, {required bool showDay}) {
    final text = Theme.of(context).textTheme;
    double measure(String words, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: words, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return math.max(
      54.0,
      math.max(
            measure('00:00', _timeStyle(text)),
            showDay ? measure('00月00日', _dayStyle(text)) : 0.0,
          ) +
          8,
    );
  }

  static TextStyle? _timeStyle(TextTheme text) => text.titleMedium?.copyWith(
    fontWeight: FontWeight.w700,
    fontFeatures: AppTheme.tabular,
  );

  static TextStyle? _dayStyle(TextTheme text) =>
      text.bodySmall?.copyWith(fontFeatures: AppTheme.tabular);

  /// Whether the time stands beside the words: at very large text it goes
  /// above them instead of squeezing them out. The star's 48 and the row's
  /// own padding are not theirs to use.
  static bool _beside(double timeWidth, double rowWidth) =>
      timeWidth <= (rowWidth - _inset * 2 - 48) * .4;

  /// Where the words of a row [width] wide start, for a hairline above it.
  static double wordsStart(
    BuildContext context, {
    required double width,
    required bool showDay,
  }) {
    final time = _timeWidth(context, showDay: showDay);
    return _inset + (_beside(time, width) ? time : 0) + _barWidth + _barGap;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followed = ref.watch(isCalendarSelectedProvider(event));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:headline, :subtitle, :label, :live) = calendarEventParts(event);
    final cast = calendarEventCast(event);
    final startDay = CalendarTime.dayOf(event.start, allDay: event.allDay);
    final gap = today == null ? null : startDay.difference(today!).inDays;
    final day = switch (gap) {
      0 => '今天',
      1 => '明天',
      _ => '${startDay.month}月${startDay.day}日',
    };
    final state = event.isCancelled
        ? '已取消'
        : event.status == EventStatus.tentative
        ? '待定'
        : label;
    final muted = event.isCancelled;
    final timing = now == null ? null : calendarEventTiming(event, now!);
    final over = now != null && event.hasEnded(now!);
    // The kind is said in the member's own colour; the group's is warm.
    final tone = MemberTone.of(
      cast.length == 1 ? cast.single : 'A-SOUL',
      theme.brightness,
    );
    final stateStyle = theme.textTheme.labelMedium?.copyWith(
      color: muted
          ? colors.error
          : over
          ? colors.onSurfaceVariant
          : tone.text,
    );
    final lifted = highlight && !muted && !over;
    final timeWidth = _timeWidth(context, showDay: showDay);
    final time = Text(
      event.allDay ? '全天' : CalendarAgenda.time(event.start),
      maxLines: 1,
      style: _timeStyle(
        theme.textTheme,
      )?.copyWith(color: muted || over ? colors.onSurfaceVariant : null),
    );
    final dayLabel = Text(day, maxLines: 1, style: _dayStyle(theme.textTheme));
    // Who appears: one segment per member.
    final bar = MemberBar(
      members: muted || over ? const [] : cast,
      fallback: muted || over
          ? colors.outlineVariant
          : calendarEventColor(event),
      thickness: _barWidth,
      length: 38,
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lifted && timing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              timing == '进行中' ? '进行中' : '下一场 · $timing',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontFeatures: AppTheme.tabular,
              ),
            ),
          ),
        Text.rich(
          keywordMarks(headline, keyword, TextStyle(color: colors.primary)),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(
            height: 1.35,
            fontWeight: FontWeight.w600,
            decoration: muted ? TextDecoration.lineThrough : null,
            color: muted || over ? colors.onSurfaceVariant : null,
          ),
        ),
        // What kind of event, beside what it is about: the state never
        // sits apart at the far end of the line.
        Text.rich(
          TextSpan(
            children: [
              if (state.isNotEmpty) TextSpan(text: state, style: stateStyle),
              // A followed member's or a starred event, in words; the star
              // at the end of the line is this one event's own.
              if (followed && !muted && !over)
                TextSpan(
                  text: state.isEmpty ? '已关注' : ' · 已关注',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (subtitle.isNotEmpty)
                TextSpan(
                  text: state.isEmpty ? subtitle : ' · $subtitle',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    Widget line(double rowWidth) => _beside(timeWidth, rowWidth)
        ? Row(
            children: [
              SizedBox(
                width: timeWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [time, if (showDay) dayLabel],
                ),
              ),
              bar,
              const SizedBox(width: _barGap),
              Expanded(child: words),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [time, if (showDay) dayLabel],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  bar,
                  const SizedBox(width: _barGap),
                  Expanded(child: words),
                ],
              ),
            ],
          );
    return Semantics(
      button: true,
      child: Opacity(
        opacity: over ? .55 : 1,
        child: AppPressable(
          onTap: () => showCalendarEvent(context, event),
          radius: AppTokens.controlRadius,
          pressScale: 0.985,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: lifted ? tone.wash : null,
              // Inside a card's padding, so the corners follow the card's.
              shape: AppShape.control,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: _inset,
                  vertical: lifted ? 10 : 7,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    children: [
                      Expanded(child: line(constraints.maxWidth + _inset * 2)),
                      CalendarFollowButton(event: event, iconOnly: true),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Agenda rows as one grouped card: quiet lines rather than a stack of
/// coloured banners, with a hairline between them from where their words
/// start.
class CalendarAgendaCard extends StatelessWidget {
  const CalendarAgendaCard({required this.rows, this.header, super.key});
  final List<CalendarAgendaRow> rows;

  /// As [AppSection.header].
  final Object? header;

  static const _inset = 6.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AppSection(
      header: header,
      dividerIndent:
          _inset +
          CalendarAgendaRow.wordsStart(
            context,
            width: constraints.maxWidth - _inset * 2,
            showDay: rows.any((row) => row.showDay),
          ),
      children: [
        for (final row in rows)
          Padding(
            // The highlight and the press sit inside the card's edge.
            padding: const EdgeInsets.symmetric(
              horizontal: _inset,
              vertical: 4,
            ),
            child: row,
          ),
      ],
    ),
  );
}

/// One day in a strip or a month. Its states add up rather than compete:
/// the selected day is filled, today is ringed (filled or not), and a day
/// with events has a dot for each in its member's colour, grey once over.
/// A followed event marks the corner with a star. With [weekday], the day's
/// name sits above, for a strip with no header.
class CalendarDayCell extends ConsumerWidget {
  const CalendarDayCell({
    required this.day,
    required this.events,
    required this.isSelected,
    required this.isToday,
    required this.onTap,
    this.weekday,
    super.key,
  });
  final DateTime day;
  final List<CalendarEvent> events;
  final bool isSelected;
  final bool isToday;
  final VoidCallback onTap;
  final String? weekday;

  static double _circle(TextScaler scaler) =>
      (scaler.scale(14) * 1.35 + 14).clamp(32, double.infinity);

  /// The cell's height at the current text size, with or without its name.
  static double heightFor(BuildContext context, {bool weekday = false}) {
    final scaler = MediaQuery.textScalerOf(context);
    return _circle(scaler) +
        15 +
        (weekday ? (scaler.scale(11) * 1.3).ceilToDouble() + 4 : 0);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selection = ref.watch(calendarFollowSelectionProvider).valueOrNull;
    final source = ref.watch(appEnvironmentProvider).calendarUrl;
    final now = ref.watch(currentTimeProvider)();
    bool followed(CalendarEvent event) =>
        !event.hasEnded(now) && (selection?.contains(event, source) ?? false);
    final hasFollow = events.any(followed);
    final count = events.length;
    final duration = appMotion(context, AppTokens.controlMotion);
    final number = theme.textTheme.bodyMedium?.copyWith(
      height: 1.35,
      fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
      fontFeatures: AppTheme.tabular,
      color: isSelected
          ? colors.onPrimaryContainer
          : isToday
          ? colors.primary
          : colors.onSurface,
    );
    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${day.year} 年 ${CalendarAgenda.date(day)}${isToday ? '，今天' : ''}，$count 项安排${hasFollow ? '，有关注场次' : ''}',
      onTap: onTap,
      excludeSemantics: true,
      child: AppPressable(
        onTap: onTap,
        radius: AppTokens.controlRadius,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (weekday != null) ...[
              Text(
                weekday!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isToday ? colors.primary : null,
                ),
              ),
              const SizedBox(height: 4),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final circle = _circle(
                  MediaQuery.textScalerOf(context),
                ).clamp(0.0, constraints.maxWidth - 2).toDouble();
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      curve: AppCurves.standard,
                      width: circle,
                      height: circle,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? colors.primaryContainer
                            : Colors.transparent,
                        border: Border.all(
                          color: isToday
                              ? colors.primary.withValues(alpha: .7)
                              : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${day.day}', maxLines: 1, style: number),
                      ),
                    ),
                    if (hasFollow)
                      Positioned(
                        right: -3,
                        top: -2,
                        child: Icon(
                          AppIcons.followOn,
                          size: 12,
                          color: colors.primary,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 5,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // One dot per event in its member's colour.
                  for (final event in events.take(3))
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: event.isCancelled || event.hasEnded(now)
                            ? colors.outlineVariant
                            : calendarEventColor(event),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The week holding [selected], Monday first, as seven day cells. With
/// [weekdays] each cell carries its day's name.
class CalendarWeekStrip extends StatelessWidget {
  const CalendarWeekStrip({
    required this.selected,
    required this.today,
    required this.events,
    required this.onSelect,
    this.weekdays = true,
    super.key,
  });
  final DateTime selected;
  final DateTime today;
  final List<CalendarEvent> events;
  final ValueChanged<DateTime> onSelect;
  final bool weekdays;

  static const names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final monday = CalendarAgenda.weekStart(selected);
    return SizedBox(
      height: CalendarDayCell.heightFor(context, weekday: weekdays),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: CalendarDayCell(
                day: monday.add(Duration(days: i)),
                weekday: weekdays ? names[i] : null,
                events: CalendarAgenda.onDay(
                  events,
                  monday.add(Duration(days: i)),
                ),
                isSelected: selected == monday.add(Duration(days: i)),
                isToday: today == monday.add(Duration(days: i)),
                onTap: () => onSelect(monday.add(Duration(days: i))),
              ),
            ),
        ],
      ),
    );
  }
}

/// When this event will be announced, for a followed live that has not
/// started; null for anything that never gets a reminder.
String? _reminderText(WidgetRef ref, CalendarEvent event) {
  if (event.isCancelled ||
      event.allDay ||
      EventClassifier.classify(event) != EventKind.live ||
      !event.start.isAfter(ref.watch(currentTimeProvider)()) ||
      !ref.watch(isCalendarSelectedProvider(event))) {
    return null;
  }
  final state = ref.watch(calendarReminderControllerProvider);
  if (!state.preferences.enabled) return '开播提醒已关闭';
  if (!state.permission) return '通知未开启';
  if (!state.exactPermission) return '精确定时权限未开启';
  return state.preferences.timing;
}

class CalendarEventDetail extends ConsumerStatefulWidget {
  const CalendarEventDetail({required this.event, this.source, super.key});
  final CalendarEvent event;
  final Uri? source;
  @override
  ConsumerState<CalendarEventDetail> createState() =>
      _CalendarEventDetailState();
}

class _CalendarEventDetailState extends ConsumerState<CalendarEventDetail> {
  bool _opening = false;
  bool _openFailed = false;
  bool _copied = false;
  Timer? _copiedReset;

  @override
  void dispose() {
    _copiedReset?.cancel();
    super.dispose();
  }

  /// The title, when and the original page, as text to pass on.
  Future<void> _copy() async {
    final event = widget.event;
    await Clipboard.setData(
      ClipboardData(
        text: [
          event.title.isEmpty ? '未命名安排' : event.title,
          CalendarAgenda.range(event),
          if (event.sourceUrl case final url?) '$url',
        ].join('\n'),
      ),
    );
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedReset?.cancel();
    _copiedReset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _open(Uri? url) async {
    if (_opening || url == null) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    final opened = await ref.read(externalLinkServiceProvider).open(url);
    if (mounted) {
      setState(() {
        _opening = false;
        _openFailed = !opened;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final members = EventClassifier.members(event);
    final now = ref.watch(currentTimeProvider)();
    final timing = calendarEventTiming(event, now);
    final reminder = _reminderText(ref, event);
    // A stream that is over may have its recording up.
    final replay =
        EventClassifier.classify(event) == EventKind.live &&
            !event.isCancelled &&
            members.isNotEmpty &&
            now.isAfter(event.end)
        ? calendarReplayLink(
            event,
            members,
            mobile:
                defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS,
            now: now,
          )
        : null;
    final lines = [
      _line(
        icon: AppIcons.scheduleTime,
        label: event.allDay ? '日期' : '时间',
        value: CalendarAgenda.range(event),
      ),
      _line(
        icon: event.isCancelled
            ? AppIcons.scheduleCancelled
            : AppIcons.calendarFollows,
        label: '状态',
        value: switch (event.status) {
          EventStatus.confirmed => '已确认',
          EventStatus.tentative => '待定',
          EventStatus.cancelled => '已取消',
        },
        color: event.isCancelled ? colors.error : null,
      ),
      if (reminder != null)
        _line(icon: AppIcons.reminder, label: '提醒', value: reminder),
      if (event.location.isNotEmpty)
        _line(icon: AppIcons.location, label: '地点', value: event.location),
      if (event.categories.isNotEmpty)
        _line(
          icon: AppIcons.category,
          label: '分类',
          value: event.categories.join(' · '),
        ),
    ];
    final actions = [
      // Over, there is nothing left to star; its recording takes the place.
      if (!event.hasEnded(now))
        CalendarFollowButton(event: event, source: widget.source),
      if (replay != null)
        AppButton.withIcon(
          tonal: true,
          icon: const Icon(AppIcons.recordings),
          label: const Text('搜录播'),
          onPressed: _opening ? null : () => _open(replay),
        ),
      if (event.sourceUrl case final source?)
        AppButton.withIcon(
          primary: true,
          icon: const Icon(AppIcons.externalLink),
          label: const Text('打开原站'),
          onPressed: _opening ? null : () => _open(source),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanelHeader(
          title: '日程详情',
          closeLabel: '关闭日程',
          actions: [
            AppButton.icon(
              tooltip: _copied ? '已复制' : '复制日程',
              onPressed: _copy,
              icon: Icon(_copied ? AppIcons.check : AppIcons.copy),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: SelectableText(
                    event.title.isEmpty ? '未命名安排' : event.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      decoration: event.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
                // Who, in their colours, and where it stands by the clock.
                if (members.isNotEmpty || timing != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final member in members) MemberTag(member: member),
                        if (timing != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              timing,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: event.hasEnded(now)
                                    ? colors.onSurfaceVariant
                                    : colors.primary,
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                for (final (index, line) in lines.indexed) ...[
                  if (index > 0)
                    Divider(indent: line.textStartIndent, endIndent: 20),
                  line,
                ],
                // A stream that has begun may already be in the song
                // catalogue; a future one never is, so it does not load it.
                if (EventClassifier.classify(event) == EventKind.live &&
                    !now.isBefore(event.start))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _StreamSongs(event: event, members: members),
                  ),
                if (event.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(height: 32),
                        Text('简介', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 8),
                        SelectableText(
                          event.description,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (actions.isNotEmpty) ...[
          const Divider(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_openFailed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          '无法打开链接',
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ),
                  // Side by side while they fit; one over the other in a
                  // narrow window or with large text.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stacked =
                          constraints.maxWidth <
                          MediaQuery.textScalerOf(
                            context,
                          ).scale(140.0 * actions.length);
                      return Flex(
                        direction: stacked ? Axis.vertical : Axis.horizontal,
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: stacked
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        spacing: stacked ? 8 : 12,
                        children: [
                          for (final action in actions)
                            stacked ? action : Expanded(child: action),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  AppRow _line({
    required IconData icon,
    required String label,
    required String value,
    Color? color,
  }) {
    final text = Theme.of(context).textTheme;
    return AppRow(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      leading: Icon(icon, size: 20),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelSmall),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: text.bodyMedium?.copyWith(
              color: color,
              fontFeatures: AppTheme.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sessions in radio order, with the visible queue shared by both views.
({List<FmSession> sessions, List<MusicTrack> songs}) calendarMusic(
  WidgetRef ref,
  DateTime beijingDay, {
  List<String>? members,
}) {
  final date = beijingDay.toIso8601String().substring(0, 10);
  final day = ref.watch(musicDaySessionsProvider(date)).valueOrNull;
  final more = ref.watch(musicMoreMembersProvider);
  final sessions = <FmSession>[];
  final songs = <MusicTrack>[];
  for (final session in day ?? const <FmSession>[]) {
    if (members != null &&
        !members.contains('A-SOUL') &&
        !session.members.any(members.contains)) {
      continue;
    }
    final visible = musicVisible(
      session.performances.map((item) => item.track),
      more: more,
    );
    if (visible.isEmpty) continue;
    sessions.add(session);
    songs.addAll(visible);
  }
  return (sessions: sessions, songs: songs);
}

class CalendarSessionRow extends StatelessWidget {
  const CalendarSessionRow(this.session, {this.inSheet = false, super.key});
  final FmSession session;
  final bool inSheet;

  @override
  Widget build(BuildContext context) => AppRow(
    title: Text(
      session.title.isEmpty ? '查看场次' : session.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    showChevron: true,
    onTap: () {
      final router = GoRouter.of(context);
      if (inSheet) Navigator.of(context).pop();
      router.push(musicSessionPath(session.id));
    },
  );
}

class _StreamSongs extends ConsumerWidget {
  const _StreamSongs({required this.event, required this.members});
  final CalendarEvent event;
  final List<String> members;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (members.isEmpty) return const SizedBox.shrink();
    final (:sessions, :songs) = calendarMusic(
      ref,
      event.start.toUtc().add(const Duration(hours: 8)),
      members: members,
    );
    if (songs.isEmpty) return const SizedBox.shrink();
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    void play(int start) => unawaited(
      ref.read(musicAudioHandlerProvider).playTracks(songs, start: start),
    );
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: '这场的歌回',
                  children: [
                    TextSpan(
                      text: '  ${songs.length} 首',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                  ],
                ),
                style: theme.textTheme.titleSmall,
              ),
            ),
            AppButton.withIcon(
              tonal: true,
              onPressed: () => play(0),
              icon: const Icon(AppIcons.play),
              label: const Text('播放这场'),
            ),
          ],
        ),
        for (final session in sessions)
          CalendarSessionRow(session, inSheet: true),
        musicSongGroup([
          for (final (index, song) in songs.indexed)
            MusicSongTile(
              track: song,
              selected: song.id == currentId,
              onPlay: () => play(index),
            ),
        ]),
      ],
    );
  }
}

class CalendarStaleBanner extends StatelessWidget {
  const CalendarStaleBanner({required this.fetchedAt, super.key});
  final DateTime fetchedAt;
  @override
  Widget build(BuildContext context) {
    final local = fetchedAt.toLocal();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        '缓存内容 · 上次同步 ${local.month}-${local.day} ${CalendarAgenda.time(fetchedAt)}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.outline,
          fontFeatures: AppTheme.tabular,
        ),
      ),
    );
  }
}

class CalendarCacheFailureBanner extends StatelessWidget {
  const CalendarCacheFailureBanner({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text(
      '离线缓存未保存',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );
}

class CalendarFollowSyncBanner extends StatelessWidget {
  const CalendarFollowSyncBanner({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Text(
      '关注日程同步失败',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );
}
