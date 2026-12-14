import '../../rules/application/feed_visibility.dart';
import '../../rules/presentation/rule_filter_scope.dart';
import '../../rules/application/rules_controller.dart';
import '../../rules/application/rules_providers.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/domain/content_identity.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../../shared/widgets/resume_when_visible.dart';
import '../../../shared/widgets/sliver_content_masonry.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../calendar/domain/calendar_agenda.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../calendar/presentation/calendar_event_widgets.dart';
import '../../content/application/content_providers.dart';
import '../../content/presentation/video_card.dart';
import '../../content/domain/fanart_repository.dart';
import '../../content/presentation/fanart_card.dart';
import '../../content/presentation/fanart_detail_page.dart';
import '../../content/presentation/random_fanart_page.dart';
import '../../preferences/application/preferences_controller.dart';
import '../../preferences/domain/app_preferences.dart';
import '../../updates/presentation/updates_bell_button.dart';
import '../application/today_providers.dart';
import 'on_this_day_section.dart';
import 'today_hero.dart';
import '../../handoff/presentation/continue_browsing.dart';
import '../../operations/application/operations_controller.dart';
import '../../operations/presentation/operation_widgets.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../music/application/music_browse.dart';
import '../../music/application/music_providers.dart';
import '../../music/data/asfm_api.dart';
import '../../music/presentation/music_browse_views.dart';
import '../../music/domain/music_track.dart';
import '../../music/presentation/music_widgets.dart';

class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({super.key});
  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage> with ResumeWhenVisible {
  bool _refreshing = false;
  late DateTime _lastRefresh;

  /// The rules the opening picture was last chosen under; a re-read of the
  /// rules keeps the picture rather than dropping it for a moment.
  RulesState? _rules;

  /// The first drawn picture the rules let through, to open the page with,
  /// and whether one may still arrive: its place is held meanwhile, so the
  /// page does not jump when it does.
  (FanartItem?, bool) _opening() {
    final rules = ref.watch(rulesControllerProvider);
    if (rules.ready) _rules = rules;
    final works = ref.watch(todayFanartProvider);
    final items = works.valueOrNull;
    final policy = _rules;
    if (items == null) return (null, works.isLoading);
    if (policy == null) return (null, rules.loading);
    final item = projectFeed(items, RuleSubjects.fanart, policy).items
        .where(
          (item) =>
              item.contentType == FanartContentType.image &&
              item.images.isNotEmpty,
        )
        .firstOrNull;
    return (item, false);
  }

  @override
  void initState() {
    super.initState();
    _lastRefresh = ref.read(currentTimeProvider)();
  }

  @override
  void onVisibleResume() {
    if (ref.read(currentTimeProvider)().difference(_lastRefresh) >=
        const Duration(minutes: 5)) {
      unawaited(_refresh(false));
    }
  }

  Future<void> _refresh(bool forceCalendar) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    _lastRefresh = ref.read(currentTimeProvider)();
    try {
      await Future.wait([
        ref.read(refreshTodayProvider)(forceCalendar),
        ref.read(operationsProvider.notifier).refresh(),
      ]);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _retryStale() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    _lastRefresh = ref.read(currentTimeProvider)();
    try {
      await ref.read(retryFailedTodayProvider)();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  /// Opens the calendar on [picked], or on today (with no selection of its
  /// own, so it keeps following the date) when nothing else was picked.
  void _calendar([DateTime? picked]) {
    final DateTime day = picked ?? ref.read(localDateProvider);
    ref.read(visibleMonthProvider.notifier).state = DateTime.utc(
      day.year,
      day.month,
    );
    ref.read(selectedCalendarDayProvider.notifier).state = picked;
    context.go('/calendar');
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(preferencesControllerProvider);
    if (preferences.loading && !preferences.ready) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: AppLoading(),
      );
    }
    final settings = preferences.values;
    final showFanart = settings.shows(HomeSection.fanart);
    final showClips = settings.shows(HomeSection.clips);
    final calendar = settings.shows(HomeSection.calendar);
    final history = settings.shows(HomeSection.history);
    final music = settings.shows(HomeSection.music);
    final day = ref.watch(localDateProvider);
    final dateTitle =
        '${day.month}月${day.day}日 星期${'一二三四五六日'[day.weekday - 1]}';
    final (opening, awaited) = showFanart ? _opening() : (null, false);
    final pictured = opening != null || awaited;
    // Beside a sidebar the picture is a banner; without one it runs edge to
    // edge and the schedule rises over it.
    final banner = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
    final summary = _TodaySummary(day: day, calendar: calendar);
    final heading = RootHeading(
      title: dateTitle,
      subtitle: summary,
      actions: const [],
      fadeOutOnScroll: true,
    );
    final hero = TodayHero(
      item: opening,
      title: dateTitle,
      subtitle: summary,
      banner: banner,
      onOpen: opening == null ? null : () => openFanart(context, ref, opening),
    );
    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar.root(
        title: Text(dateTitle),
        // The small title waits for the date on the picture to pass under it.
        scrollTitleThreshold: !pictured
            ? 36
            : banner
            ? 200
            : TodayHero.extent(context) - 96,
        actions: [
          AppButton.icon(
            tooltip: '搜索',
            onPressed: () => context.push('/search'),
            icon: const Icon(AppIcons.search),
          ),
          const UpdatesBellButton(),
          AppButton.icon(
            tooltip: '刷新今日',
            onPressed: _refreshing ? null : () => _refresh(true),
            icon: _refreshing
                ? const AppLoading.inline(size: 20)
                : const Icon(AppIcons.refresh),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final insets = pageInsets(context);
          return RefreshIndicator(
            onRefresh: () => _refresh(true),
            edgeOffset: MediaQuery.paddingOf(context).top,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // The page starts where every page starts, and stops growing
                // at a readable width instead of centring itself.
                final width = math.min(
                  constraints.maxWidth,
                  AppTokens.pageWidth,
                );
                final gutter = AppTokens.gutter(constraints.maxWidth);
                final edge = EdgeInsets.fromLTRB(
                  gutter,
                  0,
                  math.max(gutter, constraints.maxWidth - width + gutter),
                  0,
                );
                const gap = EdgeInsets.only(top: AppTokens.sectionGap - 8);
                Widget box(Widget child, {bool spaced = true}) =>
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: edge + (spaced ? gap : EdgeInsets.zero),
                        child: child,
                      ),
                    );
                Widget columns(List<Widget> children) => SliverLayoutBuilder(
                  builder: (context, sliver) {
                    // Express the visible vertical interval in row coordinates.
                    final bottom =
                        sliver.scrollOffset +
                        sliver.remainingPaintExtent -
                        gap.top;
                    return box(
                      AppEntrance(
                        order: 1,
                        child: _TodayRow(
                          visible: (
                            top:
                                bottom -
                                sliver.viewportMainAxisExtent +
                                insets.top,
                            bottom: bottom - insets.bottom,
                          ),
                          children: children,
                        ),
                      ),
                    );
                  },
                );
                final mainSections = [
                  for (final section in settings.homeOrder)
                    if (section != HomeSection.calendar &&
                        section != HomeSection.music &&
                        settings.shows(section))
                      section,
                ];
                final twoColumn =
                    MediaQuery.sizeOf(context).width >= AppTokens.large &&
                    constraints.maxWidth >= 860 &&
                    mainSections.isNotEmpty &&
                    (calendar || music);
                final raised = pictured && !banner;
                final staleBanner = Padding(
                  padding: EdgeInsets.fromLTRB(
                    math.max(0, edge.left - 16),
                    0,
                    math.max(0, edge.right - 16),
                    0,
                  ),
                  child: _TodayStaleBanner(
                    settings: settings,
                    onRetry: () => unawaited(_retryStale()),
                  ),
                );
                // On narrower windows, schedule sits as a compact reading
                // card above the full-width sections.
                final topSummary = AppEntrance(
                  order: 1,
                  child: _TopSummary(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (calendar)
                          _ScheduleSection(
                            day: day,
                            onCalendar: _calendar,
                            raised: raised,
                          ),
                        const ContinueBrowsingRow(),
                      ],
                    ),
                  ),
                );
                return CustomScrollView(
                  key: const PageStorageKey('today-scroll'),
                  physics: const _SettleAtEndsPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    if (!pictured) ...[
                      SliverToBoxAdapter(child: SizedBox(height: insets.top)),
                      box(AppEntrance(child: heading), spaced: false),
                    ] else if (banner)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: edge + const EdgeInsets.only(top: 12),
                          child: SizedBox(
                            height: TodayHero.bannerExtent(
                              constraints.maxWidth - edge.horizontal,
                            ),
                            child: hero,
                          ),
                        ),
                      )
                    else
                      // The picture, and over its lower edge whatever the page
                      // starts with: a notice if there is one, else the
                      // schedule.
                      SliverToBoxAdapter(
                        child: Stack(
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: TodayHero.extent(context),
                              child: hero,
                            ),
                            Padding(
                              padding: EdgeInsets.only(
                                top:
                                    TodayHero.extent(context) -
                                    TodayHero.overlap,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: edge,
                                    child: const AnnouncementCards(),
                                  ),
                                  staleBanner,
                                  Padding(padding: edge, child: topSummary),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (!pictured || banner) ...[
                      box(const AnnouncementCards(), spaced: false),
                      SliverToBoxAdapter(child: staleBanner),
                    ],
                    if (twoColumn)
                      columns([
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (index, section)
                                  in mainSections.indexed) ...[
                                if (index > 0)
                                  const SizedBox(
                                    height: AppTokens.sectionGap - 8,
                                  ),
                                switch (section) {
                                  HomeSection.history => const OnThisDaySection(
                                    inset: EdgeInsets.zero,
                                    showStaleNotice: false,
                                  ),
                                  HomeSection.clips => const _ClipsSection(),
                                  HomeSection.fanart => _WorksSection(
                                    opening: opening?.identity,
                                  ),
                                  HomeSection.calendar ||
                                  HomeSection.music => const SizedBox.shrink(),
                                },
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 372,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (calendar) ...[
                                _ScheduleSection(
                                  day: day,
                                  onCalendar: _calendar,
                                ),
                                const ContinueBrowsingRow(),
                              ],
                              if (music) ...[
                                if (calendar)
                                  const SizedBox(
                                    height: AppTokens.sectionGap - 8,
                                  ),
                                const _MusicSection(),
                                if (!calendar) const ContinueBrowsingRow(),
                              ],
                            ],
                          ),
                        ),
                      ])
                    else ...[
                      if (!raised) box(topSummary, spaced: calendar),
                      // The rest in the order chosen in settings.
                      for (final section in settings.homeOrder)
                        if (settings.shows(section))
                          switch (section) {
                            HomeSection.history => SliverPadding(
                              padding: gap,
                              sliver: SliverToBoxAdapter(
                                child: OnThisDaySection(
                                  inset: edge,
                                  showStaleNotice: false,
                                ),
                              ),
                            ),
                            HomeSection.music => box(const _MusicSection()),
                            HomeSection.clips => box(const _ClipsSection()),
                            HomeSection.fanart => box(
                              _WorksSection(opening: opening?.identity),
                            ),
                            HomeSection.calendar => const SliverToBoxAdapter(),
                          },
                      // Every module hidden is a choice, not a failure: say so
                      // and point at the setting that undoes it.
                      if (!calendar &&
                          !history &&
                          !music &&
                          !showClips &&
                          !showFanart)
                        box(const _AllHidden()),
                    ],
                    SliverToBoxAdapter(child: SizedBox(height: insets.bottom)),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _TodayRow extends Row {
  const _TodayRow({required this.visible, required super.children})
    : super(crossAxisAlignment: CrossAxisAlignment.start);

  final ({double top, double bottom}) visible;

  @override
  _RenderTodayRow createRenderObject(BuildContext context) =>
      _RenderTodayRow(visible, getEffectiveTextDirection(context));

  @override
  void updateRenderObject(BuildContext context, _RenderTodayRow renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject.visible = visible;
  }
}

class _RenderTodayRow extends RenderFlex {
  _RenderTodayRow(this._visible, TextDirection? direction)
    : super(
        textDirection: direction,
        crossAxisAlignment: CrossAxisAlignment.start,
      );

  ({double top, double bottom}) _visible;

  set visible(({double top, double bottom}) value) {
    if (_visible == value) return;
    _visible = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    final side = lastChild!;
    final data = side.parentData! as FlexParentData;
    // A tall column scrolls until its bottom fits. Both anchors stop at the row end.
    final height = side.size.height;
    final anchor = math.min(_visible.top, _visible.bottom - height);
    data.offset = Offset(
      data.offset.dx,
      anchor.clamp(0.0, size.height - height),
    );
  }
}

/// Today's two ends. A fling that would run on past either one eases
/// into it and rests there, rather than hitting it at speed or bouncing
/// off. Pulling on past an end is the platform's own: a rubber band on
/// Apple's systems that springs back when let go, and at the top the pull
/// that refreshes. Letting go mid-stretch springs back from where it is,
/// without flying further out first.
class _SettleAtEndsPhysics extends ScrollPhysics {
  const _SettleAtEndsPhysics({super.parent});

  @override
  _SettleAtEndsPhysics applyTo(ScrollPhysics? ancestor) =>
      _SettleAtEndsPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final outward =
        (position.pixels > position.maxScrollExtent && velocity > 0) ||
        (position.pixels < position.minScrollExtent && velocity < 0);
    if (outward) return super.createBallisticSimulation(position, 0);
    final natural = super.createBallisticSimulation(position, velocity);
    if (natural == null || position.outOfRange || velocity == 0) {
      return natural;
    }
    final edge = velocity > 0
        ? position.maxScrollExtent
        : position.minScrollExtent;
    final tolerance = toleranceFor(position);
    final rest = natural.x(60);
    final reaches = velocity > 0
        ? rest >= edge - tolerance.distance
        : rest <= edge + tolerance.distance;
    if (!reaches || (edge - position.pixels).abs() <= tolerance.distance) {
      return natural;
    }
    // Slowing all the way from here, arriving at the edge as it stops.
    return FrictionSimulation.through(
      position.pixels,
      edge,
      velocity,
      velocity.sign * tolerance.velocity,
    );
  }
}

/// The top of Today holds a few lines, at a width a line can be read at.
class _TopSummary extends StatelessWidget {
  const _TopSummary({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppTokens.readingWidth),
      child: child,
    ),
  );
}

/// The line under Today's date: a greeting for the hour, and how much the
/// day holds once the schedule is known.
class _TodaySummary extends ConsumerWidget {
  const _TodaySummary({required this.day, required this.calendar});
  final DateTime day;
  final bool calendar;

  static String greeting(DateTime now) {
    final hour = now.toLocal().hour;
    return switch (hour) {
      < 5 => '夜深了',
      < 11 => '早上好',
      < 13 => '中午好',
      < 18 => '下午好',
      < 23 => '晚上好',
      _ => '夜深了',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hello = greeting(ref.watch(currentTimeProvider)());
    final events = calendar
        ? ref.watch(todayScheduleProvider).valueOrNull?.events
        : null;
    if (events == null) return Text('$hello，来枝江看看');
    final count = CalendarAgenda.onDay(
      events.where((event) => !event.isCancelled),
      day,
    ).length;
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: '$hello，',
        children: [
          if (count == 0)
            const TextSpan(text: '今天没有安排')
          else ...[
            const TextSpan(text: '今天有 '),
            TextSpan(
              text: '$count',
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTheme.tabular,
              ),
            ),
            const TextSpan(text: ' 项安排'),
          ],
        ],
      ),
    );
  }
}

/// Today's schedule as one card: this week as a strip of days, a dot per
/// event in its member's colour, and the chosen day's events beneath. The
/// chosen day is today until another is tapped; today's next event is
/// lifted with how soon it starts, and an empty today falls forward to the
/// first live event within a week. At most two lines, then a count.
class _ScheduleSection extends ConsumerStatefulWidget {
  const _ScheduleSection({
    required this.day,
    required this.onCalendar,
    this.raised = false,
  });
  final DateTime day;
  final void Function([DateTime? picked]) onCalendar;

  /// Resting on the opening picture: the card carries its own heading and
  /// a deeper shadow, and nothing is drawn above it.
  final bool raised;

  @override
  ConsumerState<_ScheduleSection> createState() => _ScheduleSectionState();
}

class _ScheduleSectionState extends ConsumerState<_ScheduleSection> {
  /// Another day of the week, once tapped; null is today.
  DateTime? _picked;
  late DateTime _now = ref.read(currentTimeProvider)();
  Timer? _tick;

  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @override
  void initState() {
    super.initState();
    // How soon the next event starts is told to the minute; a hidden tab
    // does not redraw for it.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !TickerMode.valuesOf(context).enabled) return;
      setState(() => _now = ref.read(currentTimeProvider)());
    });
  }

  @override
  void didUpdateWidget(_ScheduleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day != widget.day) _picked = null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    ref.listen(todayScheduleProvider, (_, next) {
      if (!next.isLoading &&
          next.hasValue &&
          !next.hasError &&
          !next.requireValue.isStale) {
        ref.read(todayScheduleRefreshErrorProvider.notifier).state = null;
      }
    });
    final schedule = ref.watch(todayScheduleProvider);
    final week = ref.watch(todayWeekProvider).valueOrNull;
    final now = ref.watch(currentTimeProvider)();
    if (now.isAfter(_now)) _now = now;
    // Today's month and the week together, each event once.
    final seen = <String>{};
    final pool = [
      for (final event in [...?schedule.valueOrNull?.events, ...?week])
        if (seen.add(event.identity)) event,
    ];
    final nextFollowed = ref
        .watch(followedLivesProvider)
        .valueOrNull
        ?.where((event) => event.start.isAfter(_now))
        .firstOrNull;
    final selected = _picked ?? day;
    final isToday = selected == day;
    var next = false;
    var entries = CalendarAgenda.onDay(pool, selected);
    if (isToday && entries.isEmpty) {
      for (var offset = 1; offset <= 7; offset++) {
        entries = CalendarAgenda.onDay(
          pool.where((event) => !event.isCancelled),
          day.add(Duration(days: offset)),
        );
        if (entries.isNotEmpty) {
          entries = entries.take(1).toList();
          next = true;
          break;
        }
      }
    }
    // Today's lines start at the next event; earlier ones are over.
    final lift = isToday
        ? entries.indexWhere(
            (event) =>
                !event.isCancelled && calendarEventTiming(event, _now) != '已结束',
          )
        : -1;
    final first = lift >= 0
        ? lift
        : isToday
        ? (entries.length - 2).clamp(0, entries.length)
        : 0;
    final shown = entries.skip(first).take(2).toList();
    final hidden = entries.length - shown.length;
    final title = next
        ? '接下来'
        : isToday
        ? '今日安排'
        : '${_weekdays[selected.weekday - 1]}安排';
    final initialLoading = !schedule.hasValue && schedule.isLoading;
    final heading = SectionHeading(
      title: title,
      action: '日历',
      onAction: () => widget.onCalendar(_picked),
    );
    final followed = [
      if (nextFollowed != null) ...[
        const SectionHeading(title: '关注的下一场'),
        const SizedBox(height: 4),
        AppCard(
          padding: const EdgeInsets.all(6),
          child: CalendarAgendaRow(
            event: nextFollowed,
            showDay: true,
            today: day,
            now: _now,
            highlight: true,
          ),
        ),
      ],
    ];
    final strip = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalendarWeekStrip(
          selected: selected,
          today: day,
          events: pool,
          onSelect: (value) =>
              setState(() => _picked = value == day ? null : value),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 10, 8, 6),
          child: Divider(height: 1),
        ),
        AppFadeSwitcher(
          phase: (_sectionPhase(schedule), selected),
          child: schedule.hasValue
              ? _buildScheduleContent(
                  schedule.requireValue,
                  entries: entries,
                  shown: shown,
                  hidden: hidden,
                  first: first,
                  lift: lift,
                  isToday: isToday,
                  next: next,
                  day: day,
                )
              : AppError(
                  compact: true,
                  message: schedule.error is ApiFailure
                      ? (schedule.error as ApiFailure).message
                      : '内容加载失败',
                  failure: schedule.error is ApiFailure
                      ? schedule.error as ApiFailure
                      : null,
                  onRetry: () => ref.invalidate(
                    monthEventsProvider(DateTime.utc(day.year, day.month)),
                  ),
                ),
        ),
      ],
    );
    if (widget.raised) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              shape: AppShape.card,
              shadows: AppTokens.raisedShadow(Theme.of(context).brightness),
            ),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: heading,
                  ),
                  AppFadeSwitcher(
                    phase: initialLoading,
                    child: initialLoading
                        ? const AppLoading.list(itemCount: 2)
                        : strip,
                  ),
                ],
              ),
            ),
          ),
          if (followed.isNotEmpty) const SizedBox(height: 16),
          ...followed,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...followed,
        if (followed.isNotEmpty) const SizedBox(height: 16),
        heading,
        const SizedBox(height: 4),
        AppFadeSwitcher(
          phase: initialLoading,
          child: initialLoading
              ? const AppLoading.list(itemCount: 2)
              : AppCard(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                  child: strip,
                ),
        ),
      ],
    );
  }

  Widget _buildScheduleContent(
    CalendarSnapshot snapshot, {
    required List<CalendarEvent> entries,
    required List<CalendarEvent> shown,
    required int hidden,
    required int first,
    required int lift,
    required bool isToday,
    required bool next,
    required DateTime day,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (snapshot.isStale) CalendarStaleBanner(fetchedAt: snapshot.fetchedAt),
      if (snapshot.offlineCacheUnavailable) const CalendarCacheFailureBanner(),
      if (snapshot.followSyncUnavailable) const CalendarFollowSyncBanner(),
      if (entries.isEmpty)
        _EmptySection(isToday ? '接下来一周没有安排' : '这一天没有安排')
      else ...[
        for (final event in shown)
          CalendarAgendaRow(
            event: event,
            showDay: next,
            today: day,
            now: _now,
            highlight: isToday && event == entries[first] && lift >= 0,
          ),
        if (hidden > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              onPressed: () => widget.onCalendar(_picked),
              child: Text('还有 $hidden 项安排'),
            ),
          ),
      ],
    ],
  );
}

/// A random handful of works, two rows of one tile shape, so the rows line
/// up whatever each work is. 换一批 draws again; the current works stay
/// until the next ones arrive.
class _WorksSection extends ConsumerWidget {
  const _WorksSection({this.opening});

  /// The work already shown as the page's opening picture, left out here.
  final ContentIdentity? opening;

  Future<void> _redraw(BuildContext context, WidgetRef ref) async {
    final toast = captureAppToast(context);
    final hadData = ref.read(todayFanartProvider).hasValue;
    try {
      ref.invalidate(todayFanartProvider);
      await ref.read(todayFanartProvider.future);
    } catch (_) {
      if (hadData) {
        toast('刷新失败，已保留上次内容');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(todayFanartProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: '随机二创',
          trailing: [
            AppButton.icon(
              tooltip: '换一批',
              onPressed: items.isLoading
                  ? null
                  : () => unawaited(_redraw(context, ref)),
              icon: const Icon(AppIcons.refresh, size: 20),
            ),
            const SizedBox(width: 4),
            // The same draw, without end: the lead way in.
            const RandomFanartButton(label: '一直刷'),
          ],
        ),
        const SizedBox(height: 4),
        AppFadeSwitcher(
          phase: (_sectionPhase(items), items.valueOrNull),
          child: items.hasValue
              ? RuleFilterScope(
                  items: items.requireValue,
                  subjectOf: RuleSubjects.fanart,
                  builder: (visible) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RuleStatusBar(visibility: visible),
                      if (visible.items.isEmpty)
                        const _EmptySection('暂时没有内容')
                      else
                        _WorksGrid(
                          items: [
                            for (final item in visible.items)
                              if (item.identity != opening) item,
                          ],
                        ),
                    ],
                  ),
                )
              : items.isLoading
              ? const AppLoading.masonry(itemCount: 4)
              : _SectionErrorCard(
                  error: items.error!,
                  onRetry: () => ref.invalidate(todayFanartProvider),
                ),
        ),
      ],
    );
  }
}

/// Two rows of equal tiles, as many columns as the width holds.
class _WorksGrid extends ConsumerWidget {
  const _WorksGrid({required this.items});
  final List<FanartItem> items;
  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final gap = SliverContentMasonry.spacingFor(width);
      final columns = SliverContentMasonry.columnsFor(
        width,
        MediaQuery.textScalerOf(context),
        // One of the drawn works may be the page's opening picture.
        maxColumns: (todayFanartCount - 1) ~/ 2,
      );
      final tile = (width - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap + 4,
        children: [
          for (final item in items.take(columns * 2))
            SizedBox(
              width: tile,
              child: FanartCard(
                key: ValueKey(item.identity),
                item: item,
                uniform: true,
                onTap: () => openFanart(context, ref, item),
              ),
            ),
        ],
      );
    },
  );
}

/// The newest day in the song catalogue as one card: when, who, how many,
/// a button for the whole day and its first songs.
class _MusicSection extends ConsumerWidget {
  const _MusicSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(musicLatestSessionProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: '最新歌回',
          action: '音乐',
          onAction: () => context.go('/music'),
        ),
        AppFadeSwitcher(
          phase: _sectionPhase(latest),
          child: latest.hasValue
              ? latest.requireValue == null
                    ? const _EmptySection('暂时没有歌回')
                    : _MusicDay(session: latest.requireValue!)
              : latest.isLoading
              ? const AppLoading.list(itemCount: 3)
              : _SectionErrorCard(
                  error: latest.error!,
                  onRetry: () => ref.invalidate(musicLatestSessionProvider),
                ),
        ),
      ],
    );
  }
}

class _MusicDay extends ConsumerWidget {
  const _MusicDay({required this.session});
  final FmSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final more = ref.watch(musicMoreMembersProvider);
    final tracks = musicVisible(
      session.performances.map((item) => item.track),
      more: more,
    );
    if (tracks.isEmpty) return const _EmptySection('暂时没有歌回');
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    void play(int start) => unawaited(
      ref.read(musicAudioHandlerProvider).playTracks(tracks, start: start),
    );
    final date = session.date;
    final today = ref.watch(localDateProvider);
    final history = ref.watch(todayMusicHistoryProvider).valueOrNull;
    final anniversaries = <int, List<MusicTrack>>{};
    for (final track in musicVisible(
      (history?.items ?? const <FmPerformance>[]).map((item) => item.track),
      more: more,
    )) {
      if (track.date case final date? when date.year < today.year) {
        (anniversaries[date.year] ??= []).add(track);
      }
    }
    final years = anniversaries.keys.toList()..sort((a, b) => b.compareTo(a));
    // An older year names the year in place of the weekday.
    final day = date.year != today.year
        ? '${date.year}年${date.month}月${date.day}日'
        : '${date.month}月${date.day}日 星期${'一二三四五六日'[date.weekday - 1]}';
    final light = theme.brightness == Brightness.light;
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppShape.clip(
        AppTokens.cardRadius,
        LayoutBuilder(
          builder: (context, constraints) {
            // Two columns of songs once each can keep ~340 px, as the clips.
            final columns = constraints.maxWidth >= 700 ? 2 : 1;
            final shown = tracks.take(columns == 2 ? 4 : 3).toList();
            final image = constraints.maxWidth >= 300
                ? musicImageUrl(
                    frame: session.frame,
                    cover: session.replayCover,
                    pixels: 128 * MediaQuery.devicePixelRatioOf(context),
                  )
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The day itself on a dark band, in the dark theme's colours
                // whichever theme the page is in.
                Theme(
                  data: AppTheme.resolve(
                    Brightness.dark,
                    boldText: MediaQuery.boldTextOf(context),
                    highContrast: MediaQuery.highContrastOf(context),
                  ),
                  child: Builder(
                    builder: (context) {
                      final theme = Theme.of(context);
                      return ColoredBox(
                        color: light
                            ? AppTokens.pageDark
                            : AppTokens.controlDark,
                        child: AppPressable(
                          onTap: () =>
                              context.push(musicSessionPath(session.id)),
                          child: Row(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.fromSTEB(
                                    16,
                                    16,
                                    8,
                                    16,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        day,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: AppTheme.tabular,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${session.members.join('、')} · ${tracks.length} 首',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontFeatures: AppTheme.tabular,
                                            ),
                                      ),
                                      const SizedBox(height: 14),
                                      AppButton.withIcon(
                                        primary: true,
                                        onPressed: () => play(0),
                                        icon: const Icon(AppIcons.play),
                                        label: const Text('播放这天'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (image != null)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: AppShape.clip(
                                    AppTokens.smallRadius,
                                    Image(
                                      image: MediaImagePolicy.previewSource(
                                        image,
                                      ),
                                      width: 128,
                                      height: 72,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: EdgeInsets.only(
                    bottom: anniversaries.isEmpty ? 6 : 0,
                  ),
                  child: Wrap(
                    children: [
                      for (final (index, track) in shown.indexed)
                        SizedBox(
                          width: constraints.maxWidth / columns,
                          child: MusicSongTile(
                            track: track,
                            selected: track.id == currentId,
                            onPlay: () => play(index),
                            availableWidth: constraints.maxWidth / columns,
                          ),
                        ),
                    ],
                  ),
                ),
                if (anniversaries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '往年今天',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        for (final year in years)
                          AppChoice(
                            label: Text(
                              '$year · ${anniversaries[year]!.length} 首',
                              style: const TextStyle(
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                            avatar: const Icon(AppIcons.play, size: 18),
                            selected: false,
                            onSelected: (_) => unawaited(
                              ref
                                  .read(musicAudioHandlerProvider)
                                  .playTracks(anniversaries[year]!),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A few new clips by their covers.
class _ClipsSection extends ConsumerWidget {
  const _ClipsSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(todayClipsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: '最新切片',
          action: '查看切片',
          onAction: () => context.go('/content/clips'),
        ),
        AppFadeSwitcher(
          phase: _sectionPhase(items),
          child: items.hasValue
              ? RuleFilterScope(
                  items: items.requireValue,
                  subjectOf: RuleSubjects.video,
                  builder: (visible) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RuleStatusBar(visibility: visible),
                      if (visible.items.isEmpty)
                        const _EmptySection('暂时没有内容')
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            // Covers first: two across on a phone, one row
                            // of four once each keeps a readable title.
                            final columns = constraints.maxWidth >= 700 ? 4 : 2;
                            final gap = SliverContentMasonry.spacingFor(
                              constraints.maxWidth,
                            );
                            final tile =
                                (constraints.maxWidth - gap * (columns - 1)) /
                                columns;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final video in visible.items.take(4))
                                  SizedBox(
                                    width: tile,
                                    child: VideoCard(video: video),
                                  ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                )
              : items.isLoading
              ? const AppLoading.cards(itemCount: 2)
              : _SectionErrorCard(
                  error: items.error!,
                  onRetry: () => ref.invalidate(todayClipsProvider),
                ),
        ),
      ],
    );
  }
}

/// Keeps displayed content in the `#data` phase across refreshes and refresh
/// errors so a failed refresh never cross-fades away existing data.
Object _sectionPhase(AsyncValue<Object?> value) => value.hasValue
    ? #data
    : value.isLoading
    ? #loading
    : #error;

/// Page-level notice when any visible module failed to refresh while retaining
/// its previously displayed content. Hidden when only initial-load errors exist.
class _TodayStaleBanner extends ConsumerWidget {
  const _TodayStaleBanner({required this.settings, required this.onRetry});
  final AppPreferences settings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Object? staleError;
    void check<T>(AsyncValue<T> value) {
      if (staleError == null && value.hasValue && value.hasError) {
        staleError = value.error;
      }
    }

    if (settings.shows(HomeSection.calendar)) {
      final schedule = ref.watch(todayScheduleProvider);
      check(schedule);
      if (staleError == null && schedule.hasValue) {
        staleError = ref.watch(todayScheduleRefreshErrorProvider);
      }
    }
    if (settings.shows(HomeSection.history)) {
      check(ref.watch(onThisDayProvider));
    }
    if (settings.shows(HomeSection.music)) {
      check(ref.watch(musicLatestSessionProvider));
      check(ref.watch(todayMusicHistoryProvider));
    }
    if (settings.shows(HomeSection.clips)) {
      check(ref.watch(todayClipsProvider));
    }
    if (settings.shows(HomeSection.fanart)) {
      check(ref.watch(todayFanartProvider));
    }

    if (staleError == null) return const SizedBox.shrink();
    final failure = staleError is ApiFailure ? staleError as ApiFailure : null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FeedStaleNotice(failure: failure, onRetry: onRetry),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _AllHidden extends StatelessWidget {
  const _AllHidden();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _EmptySection('首页模块都已隐藏'),
      AppButton.withIcon(
        icon: const Icon(AppIcons.preferences),
        label: const Text('在“我的 · 设置”中显示模块'),
        onPressed: () => context.go('/mine/settings'),
      ),
    ],
  );
}

class _SectionErrorCard extends StatelessWidget {
  const _SectionErrorCard({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    child: AppError(
      compact: true,
      message: error is ApiFailure ? (error as ApiFailure).message : '内容加载失败',
      failure: error is ApiFailure ? error as ApiFailure : null,
      onRetry: onRetry,
    ),
  );
}
