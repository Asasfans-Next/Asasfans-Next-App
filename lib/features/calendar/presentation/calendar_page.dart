import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../../shared/widgets/query_summary.dart';
import '../../../shared/widgets/resume_when_visible.dart';
import '../../music/application/music_providers.dart';
import '../../music/presentation/music_widgets.dart';
import '../application/calendar_follow_selection.dart';
import '../application/calendar_providers.dart';
import '../domain/calendar_agenda.dart';
import '../domain/calendar_event.dart';
import '../domain/event_classifier.dart';
import 'calendar_event_widgets.dart';
import 'calendar_pager.dart';

export '../domain/calendar_agenda.dart' show CalendarFilter;

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage>
    with ResumeWhenVisible {
  CalendarFilter _filter = CalendarFilter.all;

  /// Whether the type and member choices are open (compact layout only).
  bool _filtersOpen = false;
  Set<String> _members = {};
  bool _week = false;
  bool _following = false;
  bool _monthExpanded = false;
  bool _refreshing = false;

  /// Whether the dates have been touched: from then on the months either
  /// side are read ahead, so a turn lands on days already drawn.
  bool _handled = false;

  // The repository's TTL, ETag/304 and single-flight decide whether this
  // touches the network; a hidden calendar need not ask at all.
  @override
  void onVisibleResume() => ref.invalidate(monthEventsProvider);

  void _select(DateTime day) {
    ref.read(selectedCalendarDayProvider.notifier).state = day;
    ref.read(visibleMonthProvider.notifier).state = DateTime.utc(
      day.year,
      day.month,
    );
  }

  /// Another month keeps the day asked for, so the 31st is back after a
  /// shorter month. A selection that followed today stays on its day, or
  /// the month being read would move with midnight.
  void _turn(DateTime month) {
    final picked = ref.read(selectedCalendarDayProvider.notifier);
    picked.state ??= ref.read(localDateProvider);
    ref.read(visibleMonthProvider.notifier).state = month;
  }

  void _today() {
    final day = ref.read(localDateProvider);
    ref.read(selectedCalendarDayProvider.notifier).state = null;
    ref.read(visibleMonthProvider.notifier).state = DateTime.utc(
      day.year,
      day.month,
    );
  }

  Future<void> _refresh(DateTime month) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.read(refreshCalendarProvider)(month);
    } on ApiFailure catch (failure) {
      if (mounted) {
        showAppToast(context, failure.message);
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(visibleMonthProvider);
    final today = ref.watch(localDateProvider);
    final now = ref.watch(currentTimeProvider)();
    final selected = CalendarTime.selectDayInMonth(
      month,
      ref.watch(selectedCalendarDayProvider) ?? today,
    );
    final snapshot = ref.watch(monthEventsProvider(month));
    if (_handled) {
      for (final delta in const [-1, 1]) {
        ref.listen(
          monthEventsProvider(DateTime.utc(month.year, month.month + delta)),
          (_, _) {},
        );
      }
    }
    ref.listen(localDateProvider, (previous, next) {
      if (previous != null &&
          ref.read(selectedCalendarDayProvider) == null &&
          month.year == previous.year &&
          month.month == previous.month) {
        ref.read(visibleMonthProvider.notifier).state = DateTime.utc(
          next.year,
          next.month,
        );
      }
    });
    final follows = ref.watch(calendarFollowSelectionProvider).valueOrNull;
    final source = ref.watch(appEnvironmentProvider).calendarUrl;
    bool isFollowed(CalendarEvent event) =>
        follows?.contains(event, source) ?? false;
    bool shows(CalendarEvent event) =>
        CalendarAgenda.visible(event, filter: _filter, members: _members) &&
        (!_following || isFollowed(event));

    final filtered =
        _following || _filter != CalendarFilter.all || _members.isNotEmpty;
    void reset() => setState(() {
      _filter = CalendarFilter.all;
      _members = {};
      _following = false;
    });
    void toggleMember(String value) => setState(
      () => _members = _members.contains(value)
          ? ({..._members}..remove(value))
          : {..._members, value},
    );
    void setFollowing(bool value) => setState(() => _following = value);
    void setFilter(CalendarFilter value) => setState(() => _filter = value);

    // The days live in one card: the month's name and its turns over the
    // grid, or over this week's strip.
    Widget dates({required bool collapsible}) {
      final expanded = !collapsible || _monthExpanded;
      return Listener(
        onPointerDown: (_) {
          if (!_handled) setState(() => _handled = true);
        },
        child: AppCard(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              _MonthHeader(
                month: month,
                expanded: _monthExpanded,
                collapsible: collapsible,
                onToggle: () =>
                    setState(() => _monthExpanded = !_monthExpanded),
                onChange: (delta) =>
                    _turn(DateTime.utc(month.year, month.month + delta)),
              ),
              AnimatedSize(
                duration: appMotion(context, AppTokens.controlMotion),
                curve: AppCurves.standard,
                alignment: Alignment.topCenter,
                child: expanded
                    ? _MonthPager(
                        month: month,
                        selected: selected,
                        today: today,
                        shows: shows,
                        onSelect: _select,
                        onTurn: _turn,
                      )
                    : _WeekPager(
                        selected: selected,
                        today: today,
                        shows: shows,
                        onSelect: _select,
                      ),
              ),
            ],
          ),
        ),
      );
    }

    Widget agenda({required bool scrollable}) => _Agenda(
      key: ValueKey('calendar-agenda-$scrollable'),
      day: selected,
      today: today,
      now: now,
      week: _week,
      onWeek: (value) => setState(() => _week = value),
      snapshot: snapshot,
      shows: shows,
      scrollable: scrollable,
      onReset: filtered ? reset : null,
      onRetry: () => _refresh(month),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppTokens.expanded;
        final gutter = AppTokens.gutter(constraints.maxWidth);
        return Scaffold(
          // The shell's backdrop shows through the main pages.
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: AppPageBar.root(
            // Beside the agenda the heading keeps its place in the sidebar.
            title: wide ? const SizedBox.shrink() : const Text('日历'),
            actions: [
              AppButton.withIcon(
                tooltip: '回到今天',
                onPressed: selected == today ? null : _today,
                icon: const Icon(AppIcons.jumpToday),
                label: const Text('今天'),
              ),
              AppButton.icon(
                tooltip: '刷新',
                onPressed: _refreshing ? null : () => _refresh(month),
                icon: _refreshing
                    ? const AppLoading.inline(size: 20)
                    : const Icon(AppIcons.refresh),
              ),
            ],
          ),
          body: Builder(
            builder: (context) {
              final insets = pageInsets(context);
              final titleTop = pageInsets(
                context,
                top: -AppPageBar.rowExtent,
              ).top;
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: (constraints.maxWidth * .32).clamp(324, 372),
                      child: ListView(
                        key: const ValueKey('calendar-sidebar'),
                        padding: EdgeInsets.fromLTRB(
                          gutter,
                          titleTop,
                          gutter / 2,
                          insets.bottom,
                        ),
                        children: [
                          const RootHeading(title: '日历', inBar: true),
                          const SizedBox(height: 8),
                          dates(collapsible: false),
                          const SizedBox(height: AppTokens.itemGap),
                          _MonthOverview(
                            following: _following,
                            isFollowed: isFollowed,
                            onFollowing: setFollowing,
                            events: switch (snapshot.valueOrNull) {
                              null => null,
                              final data => [
                                for (final event in data.events)
                                  if (_startsIn(month, event)) event,
                              ],
                            },
                            filter: _filter,
                            members: _members,
                            onFilter: setFilter,
                            onMember: toggleMember,
                            onReset: filtered ? reset : null,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        // A reading column: an event's time, title and kind
                        // stay together however wide the window.
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppTokens.readingWidth,
                          ),
                          child: agenda(scrollable: true),
                        ),
                      ),
                    ),
                  ],
                );
              }
              return ListView(
                key: const ValueKey('calendar-compact'),
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  titleTop,
                  gutter,
                  insets.bottom,
                ),
                children: [
                  const RootHeading(
                    title: '日历',
                    inBar: true,
                    fadeOutOnScroll: true,
                  ),
                  const SizedBox(height: 8),
                  dates(collapsible: true),
                  const SizedBox(height: AppTokens.itemGap),
                  // One row of controls under the dates: day or week, and
                  // the less used type and member choices folded behind
                  // 筛选. Large text wraps the button under the switch
                  // rather than squeezing either.
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: _DayOrWeek(
                          week: _week,
                          onWeek: (value) => setState(() => _week = value),
                        ),
                      ),
                      AppButton.withIcon(
                        tooltip: _filtersOpen ? '收起筛选' : '按类型或成员筛选',
                        tonal: true,
                        selected: _filtersOpen || filtered,
                        onPressed: () =>
                            setState(() => _filtersOpen = !_filtersOpen),
                        icon: const Icon(AppIcons.filter),
                        label: Text(
                          filtered
                              ? '筛选 ${(_following ? 1 : 0) + (_filter != CalendarFilter.all ? 1 : 0) + _members.length}'
                              : '筛选',
                          style: const TextStyle(
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: appMotion(context, AppTokens.controlMotion),
                    curve: AppCurves.standard,
                    alignment: Alignment.topCenter,
                    child: _filtersOpen
                        ? Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: _CalendarFilters(
                              following: _following,
                              onFollowing: setFollowing,
                              filter: _filter,
                              members: _members,
                              onFilter: setFilter,
                              onMember: toggleMember,
                              onReset: filtered ? reset : null,
                            ),
                          )
                        : QuerySummary(
                            padding: const EdgeInsets.only(top: 4),
                            clearTooltip: '清除日历筛选',
                            onClear: reset,
                            applied: [
                              if (_following)
                                (
                                  label: '只看关注',
                                  remove: () => setFollowing(false),
                                ),
                              if (_filter != CalendarFilter.all)
                                (
                                  label: _filter.label,
                                  remove: () => setFilter(CalendarFilter.all),
                                ),
                              for (final name in _members)
                                (label: name, remove: () => toggleMember(name)),
                            ],
                          ),
                  ),
                  const SizedBox(height: 20),
                  agenda(scrollable: false),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// Going ahead, and starting in [month] itself rather than its margins.
  static bool _startsIn(DateTime month, CalendarEvent event) {
    final start = CalendarTime.dayOf(event.start, allDay: event.allDay);
    return !event.isCancelled &&
        start.year == month.year &&
        start.month == month.month;
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.onChange,
    required this.onToggle,
    required this.expanded,
    required this.collapsible,
  });
  final DateTime month;
  final ValueChanged<int> onChange;
  final VoidCallback onToggle;
  final bool expanded;
  final bool collapsible;
  @override
  Widget build(BuildContext context) => Padding(
    // Clear of the card's rounded corners, not tucked into them.
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        AppButton.icon(
          tooltip: '上个月',
          icon: const Icon(AppIcons.previous),
          onPressed: () => onChange(-1),
        ),
        Expanded(
          child: Text(
            '${month.year}年${month.month}月',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontFamily: AppTheme.titleFamily),
          ),
        ),
        AppButton.icon(
          tooltip: '下个月',
          icon: const Icon(AppIcons.next),
          onPressed: () => onChange(1),
        ),
        if (collapsible)
          AppButton.icon(
            tooltip: expanded ? '收起月历' : '展开月历',
            onPressed: onToggle,
            icon: Icon(expanded ? AppIcons.collapse : AppIcons.monthView),
          ),
      ],
    ),
  );
}

/// The type and member choices of the compact layout, as one card.
class _CalendarFilters extends StatelessWidget {
  const _CalendarFilters({
    required this.filter,
    required this.following,
    required this.onFollowing,
    required this.members,
    required this.onFilter,
    required this.onMember,
    required this.onReset,
  });
  final bool following;
  final ValueChanged<bool> onFollowing;
  final CalendarFilter filter;
  final Set<String> members;
  final ValueChanged<CalendarFilter> onFilter;
  final ValueChanged<String> onMember;

  /// Null while nothing is narrowed.
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSegments<CalendarFilter>(
          values: CalendarFilter.values,
          labelOf: (value) => value.label,
          selected: filter,
          onChanged: onFilter,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in EventClassifier.memberAliases.keys)
              AppChoice(
                avatar: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: MemberDots(members: [name], size: 9),
                ),
                label: Text(name),
                selected: members.contains(name),
                onSelected: (_) => onMember(name),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppChoice(
              avatar: Icon(following ? AppIcons.followOn : AppIcons.follow),
              label: const Text('只看关注'),
              selected: following,
              onSelected: onFollowing,
            ),
            if (onReset != null)
              AppButton(onPressed: onReset, child: const Text('重置筛选')),
          ],
        ),
      ],
    ),
  );
}

/// The month at a glance beside its grid: how many events it holds, of
/// which kind, and how many each member has, as a bar in her colour. The
/// kinds and the rows are the filters too: a tap narrows the dates and the
/// agenda to them, and tapping again lets go.
class _MonthOverview extends StatelessWidget {
  const _MonthOverview({
    required this.following,
    required this.isFollowed,
    required this.onFollowing,
    required this.events,
    required this.filter,
    required this.members,
    required this.onFilter,
    required this.onMember,
    required this.onReset,
  });

  final bool following;
  final bool Function(CalendarEvent) isFollowed;
  final ValueChanged<bool> onFollowing;

  /// The month's events that are going ahead, whatever the filters; null
  /// until the month is read, when there is nothing to count.
  final List<CalendarEvent>? events;
  final CalendarFilter filter;
  final Set<String> members;
  final ValueChanged<CalendarFilter> onFilter;
  final ValueChanged<String> onMember;

  /// Null while nothing is narrowed.
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ofKind = [
      for (final event in events ?? const <CalendarEvent>[])
        if (CalendarAgenda.visible(event, filter: filter) &&
            (!following || isFollowed(event)))
          event,
    ];
    final shown = ofKind
        .where((event) => CalendarAgenda.visible(event, members: members))
        .length;
    final counts = {
      for (final name in EventClassifier.memberAliases.keys)
        name: ofKind
            .where((event) => EventClassifier.members(event).contains(name))
            .length,
    };
    final most = counts.values.fold(1, math.max);
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  TextSpan(
                    children: events == null
                        ? const [TextSpan(text: '本月安排')]
                        : [
                            const TextSpan(text: '本月 '),
                            TextSpan(
                              text: '$shown',
                              style: TextStyle(
                                color: colors.primary,
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                            TextSpan(text: onReset != null ? ' 场符合筛选' : ' 场安排'),
                          ],
                  ),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                AppSegments<CalendarFilter>(
                  values: CalendarFilter.values,
                  labelOf: (value) => value.label,
                  selected: filter,
                  onChanged: onFilter,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppChoice(
                      selected: following,
                      onSelected: onFollowing,
                      avatar: Icon(
                        following ? AppIcons.followOn : AppIcons.follow,
                      ),
                      label: const Text('只看关注'),
                    ),
                    if (onReset != null)
                      AppButton(onPressed: onReset, child: const Text('重置')),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          // Their words start where the rest of the card's do; the wash of
          // a chosen one runs 8 past them.
          for (final MapEntry(key: name, value: count) in counts.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: _MemberShare(
                name: name,
                count: events == null ? null : count,
                share: count / most,
                selected: members.contains(name),
                onTap: () => onMember(name),
              ),
            ),
        ],
      ),
    );
  }
}

/// One member's line in the month: her colour, her name, her count as a
/// bar, and whether the agenda is narrowed to her.
class _MemberShare extends StatelessWidget {
  const _MemberShare({
    required this.name,
    required this.count,
    required this.share,
    required this.selected,
    required this.onTap,
  });
  final String name;

  /// Null until the month is read.
  final int? count;
  final double share;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = MemberTone.of(name, theme.brightness);
    final motion = appMotion(context, AppTokens.controlMotion);
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? name : '$name，本月 $count 场',
      onTap: onTap,
      excludeSemantics: true,
      child: AppPressable(
        onTap: onTap,
        radius: AppTokens.smallRadius,
        pressScale: 0.985,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? tone.wash : null,
            shape: AppShape.small,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(40, AppTokens.touchTarget(context)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  MemberDots(members: [name], size: 9),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 64,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: selected ? FontWeight.w700 : null,
                        color: selected ? tone.text : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: AppShape.clip(
                      AppTokens.pillRadius,
                      SizedBox(
                        height: 6,
                        child: ColoredBox(
                          color: theme.colorScheme.surfaceContainerHigh,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: AnimatedFractionallySizedBox(
                              duration: motion,
                              curve: AppCurves.standard,
                              widthFactor: share,
                              heightFactor: 1,
                              child: ColoredBox(color: tone.color),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    child: Text(
                      count == null ? '' : '$count',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFeatures: AppTheme.tabular,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayOrWeek extends StatelessWidget {
  const _DayOrWeek({required this.week, required this.onWeek});
  final bool week;
  final ValueChanged<bool> onWeek;
  @override
  Widget build(BuildContext context) => AppSegments<bool>(
    values: const [false, true],
    labelOf: (value) => value ? '周议程' : '当天',
    selected: week,
    onChanged: onWeek,
  );
}

/// The month's days, turned sideways a month at a time.
class _MonthPager extends StatelessWidget {
  const _MonthPager({
    required this.month,
    required this.selected,
    required this.today,
    required this.shows,
    required this.onSelect,
    required this.onTurn,
  });
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final bool Function(CalendarEvent) shows;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onTurn;

  static DateTime _monthAt(int page) => DateTime.utc(page ~/ 12, page % 12 + 1);

  @override
  Widget build(BuildContext context) {
    final row = CalendarDayCell.heightFor(context);
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: _Weekdays(),
        ),
        const SizedBox(height: 6),
        CalendarPager(
          page: month.year * 12 + month.month - 1,
          onPage: (page) => onTurn(_monthAt(page)),
          heightOf: (page) => _MonthDays.weeksIn(_monthAt(page)) * row,
          builder: (page) => _MonthDays(
            month: _monthAt(page),
            selected: selected,
            today: today,
            shows: shows,
            onSelect: onSelect,
          ),
        ),
      ],
    );
  }
}

class _MonthDays extends ConsumerWidget {
  const _MonthDays({
    required this.month,
    required this.selected,
    required this.today,
    required this.shows,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final bool Function(CalendarEvent) shows;
  final ValueChanged<DateTime> onSelect;

  static int _leading(DateTime month) =>
      DateTime.utc(month.year, month.month).weekday - 1;

  static int _days(DateTime month) =>
      DateTime.utc(month.year, month.month + 1, 0).day;

  static int weeksIn(DateTime month) =>
      ((_leading(month) + _days(month)) / 7).ceil();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events =
        ref.watch(monthEventsProvider(month)).valueOrNull?.events ??
        const <CalendarEvent>[];
    final byDay = CalendarAgenda.group(
      events.where(shows),
      from: month,
      until: DateTime.utc(month.year, month.month + 1),
    );
    // On its way in, a month shows the day it will open on.
    final chosen = CalendarTime.selectDayInMonth(month, selected);
    final leading = _leading(month);
    final days = _days(month);
    Widget cell(int number) {
      if (number < 1 || number > days) return const SizedBox.shrink();
      final day = DateTime.utc(month.year, month.month, number);
      return CalendarDayCell(
        day: day,
        events: byDay[day] ?? const [],
        isSelected: day == chosen,
        isToday: day == today,
        onTap: () => onSelect(day),
      );
    }

    final row = CalendarDayCell.heightFor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          for (var week = 0; week < weeksIn(month); week++)
            SizedBox(
              height: row,
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(child: cell(week * 7 + i - leading + 1)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The selected day's week, turned sideways a week at a time; the same
/// weekday is selected in the next one.
class _WeekPager extends StatelessWidget {
  const _WeekPager({
    required this.selected,
    required this.today,
    required this.shows,
    required this.onSelect,
  });
  final DateTime selected;
  final DateTime today;
  final bool Function(CalendarEvent) shows;
  final ValueChanged<DateTime> onSelect;

  static final _firstMonday = DateTime.utc(2001);

  @override
  Widget build(BuildContext context) {
    final page =
        CalendarAgenda.weekStart(selected).difference(_firstMonday).inDays ~/ 7;
    DateTime dayOn(int other) =>
        selected.add(Duration(days: (other - page) * 7));
    return CalendarPager(
      page: page,
      onPage: (page) => onSelect(dayOn(page)),
      heightOf: (_) => CalendarDayCell.heightFor(context, weekday: true),
      builder: (page) => _WeekDays(
        selected: dayOn(page),
        today: today,
        shows: shows,
        onSelect: onSelect,
      ),
    );
  }
}

class _WeekDays extends ConsumerWidget {
  const _WeekDays({
    required this.selected,
    required this.today,
    required this.shows,
    required this.onSelect,
  });
  final DateTime selected;
  final DateTime today;
  final bool Function(CalendarEvent) shows;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A month is read with a week either side, so its own weeks are whole.
    final events = ref
        .watch(monthEventsProvider(DateTime.utc(selected.year, selected.month)))
        .valueOrNull
        ?.events;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: CalendarWeekStrip(
        selected: selected,
        today: today,
        events: [...?events?.where(shows)],
        onSelect: onSelect,
      ),
    );
  }
}

class _Weekdays extends StatelessWidget {
  const _Weekdays();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
        Expanded(
          child: Center(
            child: Text(label, style: Theme.of(context).textTheme.labelSmall),
          ),
        ),
    ],
  );
}

class _Agenda extends StatelessWidget {
  const _Agenda({
    required this.day,
    required this.today,
    required this.now,
    required this.week,
    required this.onWeek,
    required this.snapshot,
    required this.shows,
    required this.onReset,
    required this.onRetry,
    required this.scrollable,
    super.key,
  });
  final DateTime day;
  final DateTime today;

  /// The present moment: today's lines say whether they are over, and the
  /// next one is lifted.
  final DateTime now;
  final bool week;
  final ValueChanged<bool> onWeek;
  final AsyncValue<CalendarSnapshot> snapshot;
  final bool Function(CalendarEvent) shows;

  /// Null while nothing is narrowed.
  final VoidCallback? onReset;
  final VoidCallback onRetry;

  /// Beside the month the agenda scrolls by itself and leads with the
  /// day/week switch; under it, it is part of the page, whose control row
  /// has the switch.
  final bool scrollable;

  CalendarEvent? nextToday(List<CalendarEvent> events) => events
      .where(
        (event) =>
            !event.isCancelled && calendarEventTiming(event, now) != '已结束',
      )
      .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final from = week ? CalendarAgenda.weekStart(day) : day;
    final until = from.add(Duration(days: week ? 7 : 1));
    final data = snapshot.valueOrNull;
    final events = [...?data?.events.where(shows)];
    final going = CalendarAgenda.group(
      events.where((event) => !event.isCancelled),
      from: from,
      until: until,
    ).values.expand((list) => list).toSet().length;
    final phase = data != null
        ? #data
        : snapshot.hasError && !snapshot.isLoading
        ? #error
        : #loading;
    final error = snapshot.error;
    final failure = error is ApiFailure ? error : null;
    final children = <Widget>[
      if (scrollable) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: _DayOrWeek(week: week, onWeek: onWeek),
          ),
        ),
        const SizedBox(height: 16),
      ],
      _heading(context, from, until, going: data == null ? null : going),
      const SizedBox(height: 8),
      AppFadeSwitcher(
        phase: (phase, week, from),
        child: switch (phase) {
          #data => _content(context, data!, events, from, until),
          #error => AppCard(
            padding: EdgeInsets.zero,
            child: AppError(
              message: failure?.message ?? '日历加载失败',
              failure: failure,
              onRetry: onRetry,
            ),
          ),
          _ => const AppLoading.list(itemCount: 3),
        },
      ),
    ];
    if (!scrollable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    final insets = pageInsets(context);
    final gutter = AppTokens.gutter(MediaQuery.sizeOf(context).width);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        gutter / 2,
        insets.top,
        gutter,
        insets.bottom,
      ),
      primary: false,
      children: children,
    );
  }

  /// Which day (or week), and how full it is once that is known.
  Widget _heading(
    BuildContext context,
    DateTime from,
    DateTime until, {
    required int? going,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    week
                        ? '${CalendarAgenda.date(from)} — ${CalendarAgenda.date(until.subtract(const Duration(days: 1)))}'
                        : CalendarAgenda.date(day),
                    style: theme.textTheme.titleLarge?.copyWith(
                      // The title face has no dash for a week's range.
                      fontFamily: week ? null : AppTheme.titleFamily,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ),
              ),
              if (!week) ...[
                const SizedBox(width: 10),
                _DayTag(day: day, today: today),
              ],
            ],
          ),
        ),
        if (going case final going? when going > 0)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              '$going 场',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: AppTheme.tabular,
              ),
            ),
          ),
      ],
    );
  }

  Widget _content(
    BuildContext context,
    CalendarSnapshot data,
    List<CalendarEvent> events,
    DateTime from,
    DateTime until,
  ) {
    final theme = Theme.of(context);
    Widget subheading(String text, {bool current = false}) => Text(
      text,
      style: theme.textTheme.titleMedium?.copyWith(
        color: current ? theme.colorScheme.primary : null,
        fontFeatures: AppTheme.tabular,
      ),
    );
    final grouped = CalendarAgenda.group(events, from: from, until: until);
    final filled = grouped.entries.where((entry) => entry.value.isNotEmpty);
    // A single day also says what comes next, from what is already loaded,
    // so the next event is never a hunt.
    final later = week
        ? const <CalendarEvent>[]
        : ([
            for (final event in events)
              if (!event.isCancelled &&
                  !CalendarTime.dayOf(
                    event.start,
                    allDay: event.allDay,
                  ).isBefore(until))
                event,
          ]..sort((a, b) => a.start.compareTo(b.start)));
    final failure = snapshot.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (snapshot.hasError)
          FeedStaleNotice(
            failure: failure is ApiFailure ? failure : null,
            onRetry: onRetry,
          ),
        if (data.isStale) CalendarStaleBanner(fetchedAt: data.fetchedAt),
        if (data.offlineCacheUnavailable) const CalendarCacheFailureBanner(),
        if (data.followSyncUnavailable) const CalendarFollowSyncBanner(),
        if (filled.isEmpty)
          AppCard(
            padding: EdgeInsets.zero,
            child: AppEmpty(
              // The heading above has said which day it is.
              compact: true,
              icon: AppIcons.calendarFollows,
              title:
                  '${week ? '这一周' : ''}${onReset != null ? '没有符合条件的安排' : '没有安排'}',
              actionLabel: '清除筛选',
              onAction: onReset,
            ),
          ),
        for (final (index, entry) in filled.indexed) ...[
          if (week && index > 0) const SizedBox(height: 20),
          CalendarAgendaCard(
            header: week
                ? subheading(
                    CalendarAgenda.date(entry.key),
                    current: entry.key == today,
                  )
                : null,
            rows: [
              for (final event in entry.value)
                CalendarAgendaRow(
                  event: event,
                  now: now,
                  // Today's next event is the one lifted.
                  highlight:
                      entry.key == today && event == nextToday(entry.value),
                ),
            ],
          ),
        ],
        // A day that has been also offers what was sung on it.
        if (!week && !day.isAfter(today))
          _DaySongs(day: day, header: subheading('这天的场次')),
        if (later.isNotEmpty) ...[
          const SizedBox(height: 20),
          CalendarAgendaCard(
            header: subheading('之后'),
            rows: [
              for (final event in later.take(3))
                CalendarAgendaRow(event: event, showDay: true, now: now),
            ],
          ),
        ],
      ],
    );
  }
}

/// The sessions the radio dates to [day], as one line with a button
/// that plays them; nothing when there are none or the list is not read.
class _DaySongs extends ConsumerWidget {
  const _DaySongs({required this.day, required this.header});
  final DateTime day;
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Beijing 20:00 is UTC noon. In UTC+12 and east the previous
    // Beijing evening belongs to this local day.
    final previous = day.subtract(const Duration(days: 1));
    final beijingDay =
        CalendarTime.dayOf(previous.add(const Duration(hours: 12))) == day
        ? previous
        : day;
    final (:sessions, :songs) = calendarMusic(ref, beijingDay);
    if (songs.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final members = {for (final song in songs) ...song.members}.toList();
    final handler = ref.read(musicAudioHandlerProvider);
    final button = AppButton.withIcon(
      tonal: true,
      onPressed: () => handler.playTracks(songs),
      icon: const Icon(AppIcons.play),
      label: const Text('播放全部'),
    );
    // Large text moves the button to a line of its own.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    return AppSection(
      margin: const EdgeInsets.only(top: 20),
      header: header,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  MusicCover(members: members, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${songs.length} 首',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          members.join('、'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!stacked) ...[const SizedBox(width: 8), button],
                ],
              ),
              if (stacked) ...[const SizedBox(height: 8), button],
            ],
          ),
        ),
        for (final session in sessions) CalendarSessionRow(session),
      ],
    );
  }
}

/// Beside a day's heading: 今天, 明天 or the day of the week.
class _DayTag extends StatelessWidget {
  const _DayTag({required this.day, required this.today});
  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gap = day.difference(today).inDays;
    final label = switch (gap) {
      0 => '今天',
      1 => '明天',
      -1 => '昨天',
      _ => '周${'一二三四五六日'[day.weekday - 1]}',
    };
    return Text(
      label,
      style: theme.textTheme.labelLarge?.copyWith(
        color: gap == 0
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
