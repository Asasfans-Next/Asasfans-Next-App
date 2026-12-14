import '../helpers/library_fixture.dart';
import '../helpers/today_fixture.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/app/providers.dart';
import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/core/platform/external_link_service.dart';
import 'package:asasfans_next/core/time/local_date_provider.dart';
import 'package:asasfans_next/features/calendar/application/calendar_providers.dart';
import 'package:asasfans_next/features/calendar/domain/calendar_event.dart';
import 'package:asasfans_next/features/calendar/presentation/calendar_event_widgets.dart';
import 'package:asasfans_next/features/calendar/presentation/calendar_page.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

CalendarEvent _event({
  required String uid,
  required DateTime start,
  DateTime? end,
  String title = '直播',
  bool allDay = false,
  EventStatus status = EventStatus.confirmed,
}) => CalendarEvent(
  uid: uid,
  title: title,
  start: start,
  end: end ?? start.add(const Duration(hours: 2)),
  allDay: allDay,
  status: status,
);

class _StubRepository implements CalendarRepository {
  _StubRepository({
    this.events_ = const [],
    this.failure,
    this.fromCache = false,
    this.expiresAt,
  });

  List<CalendarEvent> events_;
  final ApiFailure? failure;
  final bool fromCache;
  final DateTime? expiresAt;
  int calls = 0;
  final forced = <bool>[];

  @override
  Future<CalendarSnapshot> events({
    required DateTime from,
    required DateTime until,
    bool forceRefresh = false,
  }) async {
    calls++;
    forced.add(forceRefresh);
    if (failure != null) throw failure!;
    return CalendarSnapshot(
      events: events_,
      fetchedAt: DateTime(2026, 9, 21, 12).toUtc(),
      fromCache: fromCache,
      isStale: fromCache,
      expiresAt: expiresAt,
    );
  }
}

class _Links implements ExternalLinkService {
  final opened = <Uri>[];
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

Widget _app(CalendarRepository repository, {DateTime? month, _Links? links}) =>
    ProviderScope(
      overrides: [
        ...offlineLibrary(),
        asfmApiProvider.overrideWithValue(FixtureRadio()),
        if (links != null) externalLinkServiceProvider.overrideWithValue(links),
        currentTimeProvider.overrideWithValue(
          () => DateTime(2026, 9, 21, 12).toUtc(),
        ),
        calendarRepositoryProvider.overrideWithValue(repository),
        if (month != null) visibleMonthProvider.overrideWith((ref) => month),
      ],
      child: const MaterialApp(home: CalendarPage()),
    );

void main() {
  final september = DateTime.utc(2026, 9);

  setUp(() {
    // The month grid plus its agenda needs more height than the default
    // 800x600 test window.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1000, 1600);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
  });

  for (final member in ['嘉然', 'A-SOUL']) {
    testWidgets('matches $member by Beijing day and session cast', (
      tester,
    ) async {
      MusicTrack song(String id, String name) => MusicTrack(
        id: id,
        date: DateTime(2026, 9, 21),
        title: '歌曲$id',
        members: [name],
        duration: const Duration(minutes: 3),
        status: '完整',
      );
      final radio = FixtureRadio(
        load: () async => [
          fixtureSession('a', [
            song('1', '嘉然'),
            song('2', '心宜'),
            song('3', '向晚'),
          ]),
          fixtureSession('b', [song('4', '贝拉')]),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...offlineLibrary(),
            asfmApiProvider.overrideWithValue(radio),
            currentTimeProvider.overrideWithValue(
              () => DateTime.utc(2026, 9, 22),
            ),
            calendarRepositoryProvider.overrideWithValue(_StubRepository()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CalendarEventDetail(
                event: _event(
                  uid: '1',
                  title: '$member直播',
                  start: DateTime.utc(2026, 9, 20, 17),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(radio.dates, ['2026-09-21']);
      expect(find.text('场次 a'), findsOneWidget);
      expect(find.text('歌曲1'), findsOneWidget);
      expect(find.text('歌曲2'), findsOneWidget);
      expect(find.text('歌曲3'), findsNothing);
      expect(
        find.text('歌曲4'),
        member == 'A-SOUL' ? findsOneWidget : findsNothing,
      );
      ProviderScope.containerOf(
        tester.element(find.byType(CalendarEventDetail)),
        listen: false,
      ).read(musicMoreMembersProvider.notifier).state = true;
      await tester.pumpAndSettle();
      expect(find.text('歌曲3'), findsOneWidget);
    });
  }

  testWidgets('shows the visible month and its day grid', (tester) async {
    await tester.pumpWidget(_app(_StubRepository(), month: september));
    await tester.pumpAndSettle();

    expect(find.text('2026 年 9 月'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('selecting a day lists that day\'s events', (tester) async {
    final repository = _StubRepository(
      events_: [
        _event(
          uid: '1',
          start: DateTime(2026, 9, 21, 20).toUtc(),
          title: '嘉然杂谈',
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();

    expect(find.text('嘉然杂谈'), findsOneWidget);
    // Source instants are displayed in the device timezone.
    expect(find.text('20:00'), findsOneWidget);
  });

  testWidgets('an event detail copies its title, time and page', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final start = DateTime(2026, 9, 21, 20).toUtc();
    final repository = _StubRepository(
      events_: [
        CalendarEvent(
          uid: '1',
          title: '嘉然杂谈',
          start: start,
          end: start.add(const Duration(hours: 2)),
          allDay: false,
          sourceUrl: Uri.parse('https://live.bilibili.com/22637261'),
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();
    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('嘉然杂谈'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制日程'));
    await tester.pump();
    expect(
      copied,
      '嘉然杂谈\n2026 年 9 月 21 日 20:00 — 22:00\nhttps://live.bilibili.com/22637261',
    );
    expect(find.byTooltip('已复制'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byTooltip('复制日程'), findsOneWidget);
  });

  testWidgets('a stream that is over offers a search for its recording', (
    tester,
  ) async {
    final links = _Links();
    final start = DateTime(2026, 9, 20, 20).toUtc();
    final repository = _StubRepository(
      events_: [
        CalendarEvent(
          uid: '1',
          title: '嘉然杂谈',
          start: start,
          end: start.add(const Duration(hours: 2)),
          allDay: false,
          sourceUrl: Uri.parse('https://live.bilibili.com/22637261'),
        ),
        CalendarEvent(
          uid: '2',
          title: '嘉然歌会',
          start: DateTime(2026, 9, 22, 20).toUtc(),
          end: DateTime(2026, 9, 22, 22).toUtc(),
          allDay: false,
          sourceUrl: Uri.parse('https://live.bilibili.com/22637261'),
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september, links: links));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('嘉然杂谈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜录播'));
    await tester.pumpAndSettle();
    final beijing = start.add(const Duration(hours: 8));
    expect(links.opened.single.host, 'search.bilibili.com');
    expect(
      links.opened.single.queryParameters['keyword'],
      '直播录像 嘉然 ${beijing.year}.${beijing.month}',
    );
    // Room for both: side by side.
    expect(
      tester.getCenter(find.text('打开原站')).dy,
      closeTo(tester.getCenter(find.text('搜录播')).dy, 0.01),
    );

    // One still to come has nothing to search for yet.
    await tester.tap(find.byTooltip('关闭日程'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('22'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('嘉然歌会'));
    await tester.pumpAndSettle();
    expect(find.text('打开原站'), findsOneWidget);
    expect(find.text('搜录播'), findsNothing);
  });

  testWidgets('a narrow window with large text stacks the two ways out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1400);
    final start = DateTime(2026, 9, 20, 20).toUtc();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          asfmApiProvider.overrideWithValue(FixtureRadio()),
          currentTimeProvider.overrideWithValue(
            () => DateTime(2026, 9, 21, 12).toUtc(),
          ),
          calendarRepositoryProvider.overrideWithValue(_StubRepository()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: CalendarEventDetail(
              event: CalendarEvent(
                uid: '1',
                title: '嘉然杂谈',
                start: start,
                end: start.add(const Duration(hours: 2)),
                allDay: false,
                sourceUrl: Uri.parse('https://live.bilibili.com/22637261'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(find.text('打开原站')).dy,
      greaterThan(tester.getCenter(find.text('搜录播')).dy),
    );
  });

  testWidgets('an all-day event is kept and labelled, not filtered away', (
    tester,
  ) async {
    final repository = _StubRepository(
      events_: [
        _event(
          uid: 'bd',
          start: DateTime.utc(2026, 9, 22),
          end: DateTime.utc(2026, 9, 23),
          title: '嘉然生日',
          allDay: true,
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    await tester.tap(find.text('22'));
    await tester.pumpAndSettle();

    expect(find.text('嘉然生日'), findsOneWidget);
    expect(find.text('全天'), findsOneWidget);
  });

  testWidgets('an exclusive all-day end does not occupy the following day', (
    tester,
  ) async {
    final repository = _StubRepository(
      events_: [
        _event(
          uid: 'bd',
          start: DateTime.utc(2026, 9, 22),
          end: DateTime.utc(2026, 9, 23),
          title: '嘉然生日',
          allDay: true,
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    await tester.tap(find.text('23'));
    await tester.pumpAndSettle();

    expect(find.text('嘉然生日'), findsNothing);
    expect(find.textContaining('没有安排'), findsOneWidget);
  });

  testWidgets('the live filter hides non-broadcast entries', (tester) async {
    final repository = _StubRepository(
      events_: [
        _event(
          uid: '1',
          start: DateTime(2026, 9, 21, 20).toUtc(),
          title: '嘉然杂谈',
        ),
        _event(
          uid: '2',
          start: DateTime(2026, 9, 21, 21).toUtc(),
          title: '周边首发',
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();
    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();
    expect(find.text('周边首发'), findsOneWidget);

    // The kind switch in the month overview beside the grid.
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is AppSegments<CalendarFilter>),
        matching: find.text('直播'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('嘉然杂谈'), findsOneWidget);
    // The entry is hidden from this view but still in the model.
    expect(find.text('周边首发'), findsNothing);
  });

  testWidgets('a cancelled event is shown as cancelled, not deleted', (
    tester,
  ) async {
    final repository = _StubRepository(
      events_: [
        _event(
          uid: '1',
          start: DateTime(2026, 9, 21, 20).toUtc(),
          title: '取消的直播',
          status: EventStatus.cancelled,
        ),
      ],
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();

    expect(find.text('取消的直播'), findsOneWidget);
    expect(find.text('已取消'), findsOneWidget);
  });

  testWidgets('a stale calendar says so instead of implying it is current', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(_StubRepository(fromCache: true), month: september),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('缓存内容'), findsOneWidget);
    expect(find.textContaining('上次同步'), findsOneWidget);
  });

  testWidgets('a load failure offers a retry', (tester) async {
    final repository = _StubRepository(
      failure: const ApiFailure(ApiFailureKind.offline),
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    expect(find.text('网络连接失败'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '重试'));
    await tester.pumpAndSettle();

    expect(repository.calls, greaterThan(1));
  });

  // A real macOS window is far shorter than the generous test viewport above,
  // and the month grid used to push the agenda past the bottom edge.
  for (final size in const [
    Size(1600, 1400),
    Size(1000, 700),
    Size(390, 844),
    Size(320, 568),
  ]) {
    testWidgets('the calendar fits a ${size.width}x${size.height} window', (
      tester,
    ) async {
      final view = tester.view;
      view.physicalSize = size;
      view.devicePixelRatio = 1;
      addTearDown(view.reset);

      await tester.pumpWidget(
        _app(
          _StubRepository(
            events_: [
              _event(uid: '1', start: DateTime(2026, 9, 21, 20).toUtc()),
            ],
          ),
          month: september,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('moving to another month loads that month', (tester) async {
    final repository = _StubRepository();
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('下个月'));
    await tester.pumpAndSettle();

    expect(find.text('2026 年 10 月'), findsOneWidget);
    expect(find.textContaining('10 月'), findsWidgets);
    // The heading has no subtitle; changing the month leaves no old date.
    expect(find.textContaining('9 月'), findsNothing);
  });

  testWidgets('manual refresh actually forces source revalidation', (
    tester,
  ) async {
    final repository = _StubRepository();
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();
    expect(repository.forced, [false]);
    await tester.tap(find.byTooltip('刷新'));
    await tester.pumpAndSettle();
    expect(repository.forced, contains(true));
  });

  testWidgets(
    'manual refresh replaces a rescheduled event in the selected agenda',
    (tester) async {
      final repository = _StubRepository(
        events_: [
          _event(
            uid: 'stable',
            start: DateTime(2026, 9, 21, 20).toUtc(),
            title: '原安排',
          ),
        ],
      );
      await tester.pumpWidget(_app(repository, month: september));
      await tester.pumpAndSettle();
      await tester.tap(find.text('21'));
      await tester.pumpAndSettle();
      expect(find.text('20:00'), findsOneWidget);
      repository.events_ = [
        _event(
          uid: 'stable',
          start: DateTime(2026, 9, 21, 21).toUtc(),
          title: '改期安排',
        ),
      ];
      await tester.tap(find.byTooltip('刷新'));
      await tester.pumpAndSettle();
      expect(repository.forced.where((value) => value), hasLength(1));
      expect(find.text('原安排'), findsNothing);
      expect(find.text('改期安排'), findsOneWidget);
      expect(find.text('21:00'), findsOneWidget);
    },
  );

  testWidgets('an open month revalidates when its healthy snapshot expires', (
    tester,
  ) async {
    final repository = _StubRepository(
      expiresAt: DateTime(
        2026,
        9,
        21,
        12,
      ).toUtc().add(const Duration(seconds: 2)),
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();
    expect(repository.calls, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(repository.calls, 2);
    // Disposing the page cancels the provider's expiry timer.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    expect(repository.calls, 2);
  });

  testWidgets('stale snapshots do not enter an automatic revalidation loop', (
    tester,
  ) async {
    final repository = _StubRepository(
      fromCache: true,
      expiresAt: DateTime(2026, 9, 21, 12).toUtc(),
    );
    await tester.pumpWidget(_app(repository, month: september));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 5));
    expect(repository.calls, 1);
  });
}
