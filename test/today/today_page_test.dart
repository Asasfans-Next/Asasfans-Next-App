import '../helpers/library_fixture.dart';
import 'dart:async';

import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/core/domain/content_identity.dart';
import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/core/time/local_date_provider.dart';
import 'package:asasfans_next/features/calendar/application/calendar_providers.dart';
import 'package:asasfans_next/features/calendar/domain/calendar_event.dart';
import 'package:asasfans_next/features/calendar/presentation/calendar_page.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/content/domain/community_video_repository.dart';
import 'package:asasfans_next/features/content/domain/dynamic_repository.dart';
import 'package:asasfans_next/features/content/domain/fanart_repository.dart';
import 'package:asasfans_next/features/content/presentation/video_card.dart';
import 'package:asasfans_next/features/content/presentation/fanart_card.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/today/application/today_providers.dart';
import 'package:asasfans_next/features/today/presentation/today_page.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:asasfans_next/shared/widgets/feed_scroll_view.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/page_heading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../helpers/preferences_fixture.dart';
import '../helpers/today_fixture.dart';

final _fanart = _work(1);
FanartItem _work(int id) => FanartItem(
  identity: ContentIdentity(source: ContentSource.doubanTopic, value: '$id'),
  text: '最新二创正文',
  authorName: '作者',
  authorUid: '1',
  images: [],
  kind: FanartKind.fanart,
  contentType: FanartContentType.text,
  category: FanartCategory.normal,
  characterTags: [],
);
const _videoWork = FanartItem(
  identity: ContentIdentity(source: ContentSource.doubanTopic, value: '2'),
  text: '一段手书视频',
  authorName: '画手',
  authorUid: '2',
  images: [],
  kind: FanartKind.fanart,
  contentType: FanartContentType.video,
  category: FanartCategory.normal,
  characterTags: [],
);
const _clip = CommunityVideo(
  identity: ContentIdentity(
    source: ContentSource.bilibiliVideo,
    value: 'BV1xx411c7mD',
  ),
  title: '最新切片标题',
  creatorName: '切片作者',
  creatorId: '2',
);

class _Calendar implements CalendarRepository {
  List<CalendarEvent> items = [];
  ApiFailure? failure;
  final forced = <bool>[];
  @override
  Future<CalendarSnapshot> events({
    required DateTime from,
    required DateTime until,
    bool forceRefresh = false,
  }) async {
    forced.add(forceRefresh);
    if (failure != null) throw failure!;
    return CalendarSnapshot(
      events: items,
      fetchedAt: DateTime(2026, 9, 21, 12).toUtc(),
    );
  }
}

CalendarEvent _event(
  String title,
  int day, {
  EventStatus status = EventStatus.confirmed,
}) => CalendarEvent(
  uid: title,
  title: title,
  start: DateTime(2026, 9, day, 20).toUtc(),
  end: DateTime(2026, 9, day, 22).toUtc(),
  allDay: false,
  status: status,
);

Widget _host(
  _Calendar calendar, {
  DateTime Function()? clock,
  Future<List<FanartItem>> Function()? fanartLoader,
  Future<List<CommunityVideo>> Function()? clipsLoader,
  Future<List<DynamicPost>> Function()? historyLoader,
  Future<List<FmSession>> Function()? musicLoader,
  double scale = 1,
  AppPreferences preferences = const AppPreferences(),
}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const TodayPage()),
      GoRoute(path: '/calendar', builder: (_, _) => const CalendarPage()),
      GoRoute(
        path: '/search',
        builder: (_, _) => const Scaffold(body: Text('搜索页')),
      ),
    ],
  );
  addTearDown(router.dispose);
  return ProviderScope(
    overrides: [
      ...offlineLibrary(),
      offlinePreferences(preferences),
      currentTimeProvider.overrideWithValue(
        clock ?? () => DateTime(2026, 9, 21, 12).toUtc(),
      ),
      calendarRepositoryProvider.overrideWithValue(calendar),
      todayFanartProvider.overrideWith(
        (ref) async => fanartLoader == null ? [_fanart] : await fanartLoader(),
      ),
      todayClipsProvider.overrideWith(
        (ref) async => clipsLoader == null ? [_clip] : await clipsLoader(),
      ),
      onThisDayProvider.overrideWith(
        (ref) async => historyLoader == null ? [] : await historyLoader(),
      ),
      asfmApiProvider.overrideWithValue(FixtureRadio(load: musicLoader)),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
    ),
  );
}

void _size(WidgetTester tester, Size value) {
  tester.view
    ..physicalSize = value
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('wide Today keeps the schedule visible while scrolling', (
    tester,
  ) async {
    _size(tester, const Size(1440, 900));
    await tester.pumpWidget(
      ProviderScope(
        overrides: offlineTodayOverrides(
          events: [_event('今日歌会', 21)],
          clips: [_clip],
          fanart: List.generate(8, _work),
        ),
        child: const MaterialApp(home: TodayPage()),
      ),
    );
    await tester.pumpAndSettle();
    final schedule = find.text('今日安排');
    final position = Scrollable.of(tester.element(schedule)).position;
    position.jumpTo(position.maxScrollExtent - 50);
    await tester.pumpAndSettle();
    final pinned = tester.getRect(schedule);
    expect(pinned.top, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getRect(schedule), pinned);
    expect(find.text('今日歌会').hitTestable(), findsOneWidget);
    expect(find.text('最近的场次').hitTestable(), findsOneWidget);

    // With less headroom the whole column follows its lower edge.
    tester.view.physicalSize = const Size(1440, 260);
    await tester.pumpAndSettle();
    final side = find
        .ancestor(
          of: schedule,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 372,
          ),
        )
        .first;
    position.jumpTo(position.maxScrollExtent - 50);
    await tester.pumpAndSettle();
    final bottom = tester.getRect(side).bottom;
    expect(
      bottom,
      closeTo(260 - pageInsets(tester.element(schedule)).bottom, 0.01),
    );
    position.jumpTo(position.maxScrollExtent + 30);
    await tester.pump();
    expect(tester.getRect(side).bottom, closeTo(bottom - 30, 0.01));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'large (>= 1200): places schedule and latest music in a right column beside main sections',
    (tester) async {
      _size(tester, const Size(1280, 1100));
      final calendar = _Calendar()
        ..items = [_event('今日歌会', 21), _event('今日杂谈', 21)];
      await tester.pumpWidget(
        _host(
          calendar,
          fanartLoader: () async => [_fanart, _videoWork],
          musicLoader: () async => [
            fixtureSession('latest', [
              MusicTrack(
                id: '1001',
                date: DateTime(2026, 9, 21),
                title: '小幸运歌回',
                members: const ['嘉然'],
                duration: const Duration(minutes: 4),
                status: '完整',
              ),
            ]),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('小幸运歌回'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('Asasfans Next'), findsNothing);
      expect(find.text('最近更新'), findsNothing);

      final history = tester.getRect(find.text('历史上的今天'));
      final clip = tester.getRect(find.byType(VideoCard));
      final works = tester.getRect(find.text('随机二创'));
      final scheduleHeading = tester.getRect(
        find.widgetWithText(SectionHeading, '日历'),
      );
      final musicHeading = tester.getRect(
        find.widgetWithText(SectionHeading, '最近的场次'),
      );
      final tiles = [
        for (final e in find.byType(FanartCard).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];

      // Left column flows top-to-bottom starting at the page gutter (24px).
      expect(history.left, closeTo(24, 1));
      expect(tiles.first.left, closeTo(24, 1));
      expect(tiles, hasLength(2));
      expect(tiles[0].top, tiles[1].top);
      expect(tiles[0].height, closeTo(tiles[1].height, 1));
      expect(history.top, lessThan(clip.top));
      expect(clip.bottom, lessThan(works.top));

      // Right column (372px wide) sits beside the left column with schedule above music.
      expect(scheduleHeading.width, closeTo(372, 1));
      expect(scheduleHeading.left, greaterThan(tiles.last.right + 20));
      expect(musicHeading.left, closeTo(scheduleHeading.left, 1));
      expect(scheduleHeading.bottom, lessThan(musicHeading.top));
      expect(tester.getRect(find.text('今日安排')).top, closeTo(history.top, 1));

      // Events stay one per line, not side by side.
      expect(
        tester.getTopLeft(find.text('今日歌会')).dx,
        tester.getTopLeft(find.text('今日杂谈')).dx,
      );
      expect(
        tester.getTopLeft(find.text('今日歌会')).dy,
        isNot(tester.getTopLeft(find.text('今日杂谈')).dy),
      );
    },
  );

  testWidgets(
    'below 1200: schedule stays above works and nothing reserves a side column',
    (tester) async {
      _size(tester, const Size(960, 1000));
      await tester.pumpWidget(
        _host(
          _Calendar()..items = [_event('今日歌会', 21)],
          fanartLoader: () async => [_fanart, _videoWork],
        ),
      );
      await tester.pumpAndSettle();
      final schedule = tester.getRect(find.text('今日安排'));
      final event = tester.getRect(find.text('今日歌会'));
      final history = tester.getRect(find.text('历史上的今天'));
      final works = tester.getRect(find.text('随机二创'));
      expect(schedule.bottom, lessThan(history.top));
      expect(history.top - event.bottom, lessThan(120));
      expect(schedule.bottom, lessThan(works.top));
      expect(
        tester.getRect(find.widgetWithText(SectionHeading, '日历')).right,
        lessThanOrEqualTo(24 + AppTokens.readingWidth + 1),
      );
      expect(
        tester
            .getRect(
              find.ancestor(
                of: find.text('一直刷'),
                matching: find.byWidgetPredicate((w) => w is FilledButton),
              ),
            )
            .right,
        greaterThan(960 - 24 - 1),
      );
      expect(
        tester.getRect(find.byType(FanartCard).first).left,
        closeTo(24, 1),
      );
    },
  );

  testWidgets('a phone puts history before clips and random works last', (
    tester,
  ) async {
    _size(tester, const Size(390, 2400));
    final calendar = _Calendar()..items = [_event('今日歌会', 21)];
    await tester.pumpWidget(_host(calendar));
    await tester.pumpAndSettle();
    final schedule = tester.getTopLeft(find.text('今日安排')).dy;
    final fanart = tester.getTopLeft(find.text('随机二创')).dy;
    final clips = tester.getTopLeft(find.text('最新切片')).dy;
    final history = tester.getTopLeft(find.text('历史上的今天')).dy;
    expect(schedule, lessThan(history));
    expect(history, lessThan(clips));
    expect(clips, lessThan(fanart));
  });

  testWidgets('the sections follow the order chosen in settings', (
    tester,
  ) async {
    _size(tester, const Size(390, 2400));
    final calendar = _Calendar()..items = [_event('今日歌会', 21)];
    await tester.pumpWidget(
      _host(
        calendar,
        preferences: const AppPreferences().withHomeOrder(const [
          HomeSection.fanart,
          HomeSection.clips,
          HomeSection.history,
          HomeSection.music,
        ]),
      ),
    );
    await tester.pumpAndSettle();
    final schedule = tester.getTopLeft(find.text('今日安排')).dy;
    final fanart = tester.getTopLeft(find.text('随机二创')).dy;
    final clips = tester.getTopLeft(find.text('最新切片')).dy;
    final history = tester.getTopLeft(find.text('历史上的今天')).dy;
    expect(schedule, lessThan(fanart));
    expect(fanart, lessThan(clips));
    expect(clips, lessThan(history));
  });

  testWidgets(
    'empty today falls forward to the first non-cancelled event within seven days',
    (tester) async {
      _size(tester, const Size(1000, 900));
      final calendar = _Calendar()
        ..items = [
          _event('已取消安排', 22, status: EventStatus.cancelled),
          _event('下次歌会', 23),
          _event('更晚安排', 24),
        ];
      await tester.pumpWidget(_host(calendar));
      await tester.pumpAndSettle();
      expect(find.text('接下来'), findsOneWidget);
      expect(find.text('下次歌会'), findsOneWidget);
      expect(find.text('9月23日'), findsOneWidget);
      expect(find.text('已取消安排'), findsNothing);
      expect(find.text('更晚安排'), findsNothing);
    },
  );

  testWidgets(
    'summary limits today to two events and exposes the remaining count',
    (tester) async {
      _size(tester, const Size(1000, 900));
      final calendar = _Calendar()
        ..items = [_event('a', 21), _event('b', 21), _event('c', 21)];
      await tester.pumpWidget(_host(calendar));
      await tester.pumpAndSettle();
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('c'), findsNothing);
      expect(find.text('还有 1 项安排'), findsOneWidget);
    },
  );

  testWidgets(
    'calendar retry invalidates the owning month, not just the dependent future',
    (tester) async {
      _size(tester, const Size(1280, 1100));
      final calendar = _Calendar()
        ..failure = const ApiFailure(ApiFailureKind.offline);
      await tester.pumpWidget(_host(calendar));
      await tester.pumpAndSettle();
      // The followed lives read the months up to 30 days ahead as well.
      final first = calendar.forced.length;
      expect(calendar.forced, everyElement(isFalse));
      expect(find.text('网络连接失败'), findsOneWidget);
      expect(find.text('最新二创正文'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      calendar
        ..failure = null
        ..items = [_event('重试后安排', 21)];
      await tester.tap(find.widgetWithText(AppButton, '重试'));
      await tester.pumpAndSettle();
      expect(calendar.forced.length, greaterThan(first));
      expect(calendar.forced, everyElement(isFalse));
      expect(find.text('重试后安排'), findsOneWidget);
      expect(find.text('网络连接失败'), findsNothing);
    },
  );

  testWidgets(
    'failed fanart stays local and retry leaves clips and schedule intact',
    (tester) async {
      _size(tester, const Size(1280, 1100));
      var calls = 0;
      await tester.pumpWidget(
        _host(
          _Calendar()..items = [_event('今日歌会', 21)],
          fanartLoader: () async {
            if (++calls == 1) throw const ApiFailure(ApiFailureKind.offline);
            return [_fanart];
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('网络连接失败'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, '重试'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('最新二创正文'), findsOneWidget);
    },
  );

  testWidgets(
    'refresh waits for modules and disables duplicate manual refresh',
    (tester) async {
      _size(tester, const Size(1280, 1100));
      var calls = 0;
      final pending = Completer<List<FanartItem>>();
      final calendar = _Calendar();
      await tester.pumpWidget(
        _host(
          calendar,
          fanartLoader: () =>
              ++calls == 1 ? Future.value([_fanart]) : pending.future,
        ),
      );
      await tester.pumpAndSettle();
      final refreshButton = find.byWidgetPredicate(
        (w) => w is AppGlassButton && w.tooltip == '刷新今日',
      );
      await tester.tap(find.byTooltip('刷新今日'));
      await tester.pump();
      expect(tester.widget<AppGlassButton>(refreshButton).onPressed, isNull);
      expect(calls, 2);
      expect(calendar.forced.where((forced) => forced), hasLength(1));
      pending.complete([_fanart]);
      await tester.pumpAndSettle();
      expect(tester.widget<AppGlassButton>(refreshButton).onPressed, isNotNull);
    },
  );

  testWidgets(
    'Local rollover replaces the schedule date and monthly dependency',
    (tester) async {
      _size(tester, const Size(1280, 1100));
      var now = DateTime(2026, 9, 30, 23, 59, 59);
      final calendar = _Calendar()
        ..items = [_event('九月安排', 30), _event('十月安排', 31)];
      await tester.pumpWidget(_host(calendar, clock: () => now));
      await tester.pumpAndSettle();
      expect(find.text('9月30日'), findsOneWidget);
      expect(find.text('星期三'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TodayPage)),
      );
      now = now.add(const Duration(seconds: 2));
      container.read(localDateProvider.notifier).resync();
      await tester.pumpAndSettle();
      expect(find.text('10月1日'), findsOneWidget);
      expect(find.text('星期四'), findsOneWidget);
      expect(find.text('十月安排'), findsOneWidget);
      expect(find.text('九月安排'), findsNothing);
      expect(calendar.forced, [false, false]);
    },
  );

  testWidgets('home calendar shortcut resets an old selection to today', (
    tester,
  ) async {
    _size(tester, const Size(1000, 900));
    await tester.pumpWidget(_host(_Calendar()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayPage)),
    );
    container.read(visibleMonthProvider.notifier).state = DateTime.utc(
      2026,
      10,
    );
    container.read(selectedCalendarDayProvider.notifier).state = DateTime.utc(
      2026,
      10,
      10,
    );
    await tester.tap(find.widgetWithText(TextButton, '日历'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarPage), findsOneWidget);
    expect(container.read(visibleMonthProvider), DateTime.utc(2026, 9));
    expect(container.read(selectedCalendarDayProvider), isNull);
  });

  testWidgets('phone shelves remain vertically ordered and fit large text', (
    tester,
  ) async {
    _size(tester, const Size(320, 568));
    await tester.pumpWidget(_host(_Calendar(), scale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byType(VideoCard),
      160,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('today-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(VideoCard), findsOneWidget);
  });

  testWidgets('a fling settles at the end; pulling past it springs back', (
    tester,
  ) async {
    _size(tester, const Size(800, 600));
    await tester.pumpWidget(_host(_Calendar()));
    await tester.pumpAndSettle();
    final page = find.byType(TodayPage);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: page, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.maxScrollExtent, greaterThan(100));
    // Slows into the end and rests there: not past it by a pixel, and
    // never back.
    await tester.fling(page, const Offset(0, -60), 4000);
    var last = position.pixels;
    for (var frame = 0; frame < 90; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(position.pixels, lessThan(position.maxScrollExtent + 1));
      expect(position.pixels, greaterThan(last - 1));
      last = position.pixels;
    }
    expect(position.pixels, closeTo(position.maxScrollExtent, 1));
    final pull = await tester.startGesture(
      tester.getTopLeft(page) + const Offset(200, 400),
    );
    await pull.moveBy(const Offset(0, -20));
    await pull.moveBy(const Offset(0, -200));
    await tester.pump();
    expect(position.pixels, greaterThan(position.maxScrollExtent));
    await pull.up();
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);

    position.jumpTo(0);
    await tester.pump();
    final top = await tester.startGesture(
      tester.getTopLeft(page) + const Offset(200, 200),
    );
    // Past the slop first: the gesture may start on a tappable day.
    await top.moveBy(const Offset(0, 20));
    await top.moveBy(const Offset(0, 30));
    await tester.pump();
    expect(position.pixels, lessThan(0));
    await top.up();
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'root app bar reveals compact title on scroll and keeps actions reachable',
    (tester) async {
      _size(tester, const Size(390, 700));
      final calendar = _Calendar()
        ..items = [_event('今日歌会', 21), _event('今日杂谈', 21)];
      await tester.pumpWidget(_host(calendar));
      await tester.pumpAndSettle();

      expect(find.byType(AppPageBar), findsOneWidget);
      expect(find.byTooltip('搜索'), findsOneWidget);
      expect(find.byTooltip('应用内更新'), findsOneWidget);
      expect(find.byTooltip('刷新今日'), findsOneWidget);

      Opacity barTitleOpacity() => tester.widget<Opacity>(
        find
            .ancestor(
              of: find.text('9月21日 星期一'),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(barTitleOpacity().opacity, 0.0);

      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const PageStorageKey('today-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      scroll.position.jumpTo(120);
      await tester.pump();
      expect(barTitleOpacity().opacity, 1.0);

      // Floating actions stay pinned and tappable at any scroll offset.
      expect(find.byTooltip('搜索').hitTestable(), findsOneWidget);
      expect(find.byTooltip('应用内更新').hitTestable(), findsOneWidget);
      expect(find.byTooltip('刷新今日').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('搜索'));
      await tester.pumpAndSettle();
      expect(find.text('搜索页'), findsOneWidget);
    },
  );

  testWidgets('initial loading renders shaped skeletons for each section', (
    tester,
  ) async {
    _size(tester, const Size(390, 2400));
    final scheduleCompleter = Completer<CalendarSnapshot>();
    final fanartCompleter = Completer<List<FanartItem>>();
    final clipsCompleter = Completer<List<CommunityVideo>>();
    final historyCompleter = Completer<List<DynamicPost>>();
    final musicCompleter = Completer<List<FmSession>>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          offlinePreferences(const AppPreferences()),
          currentTimeProvider.overrideWithValue(
            () => DateTime(2026, 9, 21, 12).toUtc(),
          ),
          calendarRepositoryProvider.overrideWithValue(_Calendar()),
          todayScheduleProvider.overrideWith((ref) => scheduleCompleter.future),
          todayWeekProvider.overrideWith((ref) async => const []),
          followedLivesProvider.overrideWith((ref) async => const []),
          todayFanartProvider.overrideWith((ref) => fanartCompleter.future),
          todayClipsProvider.overrideWith((ref) => clipsCompleter.future),
          onThisDayProvider.overrideWith((ref) => historyCompleter.future),
          asfmApiProvider.overrideWithValue(
            FixtureRadio(load: () => musicCompleter.future),
          ),
        ],
        child: const MaterialApp(home: TodayPage()),
      ),
    );
    await tester.pump();

    final variants = [
      for (final loading in tester.widgetList<AppLoading>(
        find.byType(AppLoading),
      ))
        loading.variant,
    ];
    expect(variants, contains(AppLoadingVariant.list));
    expect(variants, contains(AppLoadingVariant.cards));
    expect(variants, contains(AppLoadingVariant.masonry));
    expect(variants, isNot(contains(AppLoadingVariant.spinner)));
  });

  testWidgets(
    'pull-to-refresh failure keeps loaded schedule, music, fanart, clips and history visible with retry banner',
    (tester) async {
      _size(tester, const Size(1280, 1400));
      var offline = false;
      var round = 1;
      final calendar = _Calendar()..items = [_event('今日歌会', 21)];
      MusicTrack song(String id, String title) => MusicTrack(
        id: id,
        date: DateTime(2026, 9, 21),
        title: title,
        members: const ['嘉然'],
        duration: const Duration(minutes: 4),
        status: '完整',
      );
      DynamicPost historyPost(String text) => DynamicPost(
        identity: ContentIdentity(
          source: ContentSource.bilibiliDynamic,
          value: 'hist-$round',
        ),
        member: const DynamicMember(id: 'uid:1', name: '嘉然今天吃什么'),
        type: DynamicType.text,
        text: text,
        images: const [],
        publishedAt: DateTime.utc(2023, 9, 21, 10),
      );

      await tester.pumpWidget(
        _host(
          calendar,
          fanartLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [
              FanartItem(
                identity: ContentIdentity(
                  source: ContentSource.doubanTopic,
                  value: 'fanart-$round',
                ),
                text: round == 1 ? '最新二创正文' : '刷新后二创正文',
                authorName: '作者',
                authorUid: '1',
                images: const [],
                kind: FanartKind.fanart,
                contentType: FanartContentType.text,
                category: FanartCategory.normal,
                characterTags: const [],
              ),
            ];
          },
          clipsLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [
              CommunityVideo(
                identity: ContentIdentity(
                  source: ContentSource.bilibiliVideo,
                  value: 'BV1xx$round',
                ),
                title: round == 1 ? '最新切片标题' : '刷新后切片标题',
                creatorName: '切片作者',
                creatorId: '2',
              ),
            ];
          },
          historyLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [historyPost(round == 1 ? '往年今日正文' : '刷新后往年正文')];
          },
          musicLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [
              fixtureSession('latest', [
                song('100$round', round == 1 ? '小幸运歌回' : '刷新后新歌'),
              ]),
            ];
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('往年今日正文'), findsOneWidget);
      expect(find.text('小幸运歌回'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('最新二创正文'), findsOneWidget);
      expect(find.byType(FeedStaleNotice), findsNothing);

      // Simulate going offline and pulling down to refresh past RefreshIndicator threshold.
      offline = true;
      calendar.failure = const ApiFailure(ApiFailureKind.offline);
      await tester.drag(
        find.byKey(const PageStorageKey('today-scroll')),
        const Offset(0, 520),
      );
      await tester.pumpAndSettle();

      // All previously rendered sections remain on screen.
      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('往年今日正文'), findsOneWidget);
      expect(find.text('小幸运歌回'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('最新二创正文'), findsOneWidget);
      expect(find.byType(AppError), findsNothing);
      expect(find.byType(FeedStaleNotice), findsOneWidget);
      expect(find.textContaining('刷新失败'), findsOneWidget);
      expect(find.textContaining('网络连接失败'), findsOneWidget);

      // Network recovers and user taps retry on the banner.
      offline = false;
      round = 2;
      calendar
        ..failure = null
        ..items = [_event('刷新后歌会', 21)];
      await tester.tap(
        find.descendant(
          of: find.byType(FeedStaleNotice),
          matching: find.widgetWithText(AppButton, '重试'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FeedStaleNotice), findsNothing);
      expect(find.text('刷新后歌会'), findsOneWidget);
      expect(find.text('刷新后往年正文'), findsOneWidget);
      expect(find.text('刷新后新歌'), findsOneWidget);
      expect(find.text('刷新后切片标题'), findsOneWidget);
      expect(find.text('刷新后二创正文'), findsOneWidget);
    },
  );

  testWidgets(
    'foreground resume auto-refresh failure preserves schedule and sections',
    (tester) async {
      _size(tester, const Size(1280, 1400));
      var now = DateTime(2026, 9, 21, 12).toUtc();
      var offline = false;
      final calendar = _Calendar()..items = [_event('今日歌会', 21)];
      await tester.pumpWidget(
        _host(
          calendar,
          clock: () => now,
          fanartLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [_fanart];
          },
          clipsLoader: () async {
            if (offline) throw const ApiFailure(ApiFailureKind.offline);
            return [_clip];
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('最新二创正文'), findsOneWidget);

      offline = true;
      calendar.failure = const ApiFailure(ApiFailureKind.offline);
      now = now.add(const Duration(minutes: 6));
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();

      expect(find.text('今日歌会'), findsOneWidget);
      expect(find.text('最新切片标题'), findsOneWidget);
      expect(find.text('最新二创正文'), findsOneWidget);
      expect(find.byType(AppError), findsNothing);
      expect(find.byType(FeedStaleNotice), findsOneWidget);
    },
  );
}
