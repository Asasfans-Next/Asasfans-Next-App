import 'package:asasfans_next/app/asasfans_app.dart';
import 'package:asasfans_next/features/music/application/personal_playlists.dart';
import 'package:asasfans_next/features/music/domain/personal_playlist.dart';
import 'package:asasfans_next/features/account/domain/main_account.dart';
import 'package:asasfans_next/app/router/app_router.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_browse_views.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feedback_fixture.dart';
import '../helpers/today_fixture.dart';

class _Queue extends MusicAudioHandler {
  _Queue() : super(MusicStreamRepository(Dio()));
  MusicTrack? _failed;
  @override
  MusicTrack? get current => _failed ?? super.current;

  void fail(MusicTrack track) {
    _failed = track;
    failure = '音频加载失败，请重试或切换下一首';
    notifyListeners();
  }

  List<MusicTrack> requested = [];
  @override
  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool shuffle = false,
    bool fromReplay = false,
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async {
    requested = values;
  }
}

const _session = '2026-11-28:BV1na1gzcEj4';
const _work = '作品:海芋恋';
const _catalog = '典藏:精选';

Map<String, Object?> _song(String id, String? date, {bool graduated = false}) =>
    {
      'id': id,
      'workId': _work,
      'date': date,
      'title': '海芋恋',
      'members': ['嘉然'],
      'versionType': 'live_replay',
      'hasAudio': true,
      'hasGraduatedMember': graduated,
    };

/// The queries the last [_api] was asked songs by.
var _asked = <Map<String, String>>[];

AsfmApi _api() {
  _asked = [];
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final query = options.uri.queryParameters;
          if (options.uri.pathSegments.first == 'songs') _asked.add(query);
          final data = switch (options.uri.pathSegments) {
            ['works'] when options.uri.queryParameters['cursor'] == 'next' => {
              'items': [
                {'id': 'last', 'canonicalTitle': '最后一首'},
              ],
              'total': 31,
            },
            ['works'] => {
              'items': [
                for (var i = 1; i <= 30; i++)
                  {'id': '$i', 'canonicalTitle': '作品 $i'},
              ],
              'total': 31,
              'nextCursor': 'next',
            },
            ['works', _work] => {
              'id': _work,
              'canonicalTitle': '海芋恋',
              'originalArtist': '萧敬腾',
              'performanceCount': 4,
              'performances': [
                _song('1', null),
                _song('2', '2024-10-10'),
                _song('3', '2026-06-23'),
                _song('4', '2022-01-01', graduated: true),
              ],
            },
            ['sessions', _session] => {
              'id': _session,
              'date': '2026-11-28',
              'title': '心之轨迹',
              'replaySources': [
                {
                  'bvid': 'BV1na1gzcEj4',
                  'tier': 'official',
                  'title': '生日会完整版',
                  'uploaderName': '心宜',
                },
                {
                  'bvid': 'BV1na1gzcEj5',
                  'tier': 'fan_archive',
                  'title': '生日会录屏',
                },
              ],
            },
            ['members', '嘉然'] => {
              'name': '嘉然',
              'englishName': 'Diana',
              'byYear': [
                {'year': 2026, 'count': 158},
              ],
            },
            ['members', '乃琳'] => {
              'name': '乃琳',
              'topWorks': [
                {
                  'id': 'a',
                  'canonicalTitle': '有优选版本',
                  'memberLatestPerformanceId': '11',
                  'memberPreferredPerformanceId': '10',
                },
                {
                  'id': 'b',
                  'canonicalTitle': '只有最近版本',
                  'memberLatestPerformanceId': '12',
                },
                {
                  'id': 'c',
                  'canonicalTitle': '同一场',
                  'memberLatestPerformanceId': '10',
                },
              ],
            },
            ['songs'] when query['q'] != null => {
              'items': <Object?>[],
              'total': 0,
            },
            ['songs'] when query['cursor'] == 'next' => {
              'items': [_song('qq:9', '2026-01-31')],
              'total': 31,
            },
            ['songs'] => {
              'items': [
                for (var i = 1; i <= 30; i++) _song('$i', '2026-06-23'),
              ],
              'total': 31,
              'nextCursor': 'next',
            },
            ['songs', 'queue'] => {
              'ids': ['1', '2'],
            },
            ['songs', 'lookup'] => {
              'performances': {
                for (final id in options.uri.queryParametersAll['ids']!)
                  id: _song(id, null),
              },
              'removed': const <String, Object?>{},
            },
            ['playlists', _catalog] => {'id': _catalog, 'title': '六年经典必听'},
            _ => null,
          };
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              data: data,
              statusCode: 200,
            ),
          );
        },
      ),
    );
  return AsfmApi(dio, root: Uri.parse('https://fixture.invalid/'));
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  String path, {
  List<Override> overrides = const [],
}) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...offlineTodayOverrides(),
        asfmApiProvider.overrideWithValue(_api()),
        musicAudioHandlerProvider.overrideWith((_) => _Queue()),
        ...overrides,
      ],
      child: const AsasfansApp(),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AsasfansApp)),
  );
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('分享页按曲序播放并保留下架项，退出账号清空编辑页', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const user = MainSession('demo', MainUser('user', '测试'));
    final session = StateProvider<MainSession?>((ref) => null);
    const share = (id: 'preview', shared: true);
    const owner = (id: 'mine', shared: false);
    const song = MusicTrack(
      id: '123',
      date: null,
      title: '演唱版本',
      members: ['贝拉'],
      duration: Duration(minutes: 3),
      status: 'live',
    );
    const data = (
      list: PersonalPlaylist('mine', '晚场', 1, false, ['missing', '123']),
      songs: <PlaylistSong>[
        (id: 'missing', title: '已下架', track: null, date: null, order: null),
        (id: '123', title: '演唱版本', track: song, date: null, order: null),
      ],
      offline: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineTodayOverrides(),
          asfmApiProvider.overrideWithValue(_api()),
          musicAudioHandlerProvider.overrideWith((_) => _Queue()),
          playlistSessionProvider.overrideWith((ref) => ref.watch(session)),
          playlistDetailProvider(share).overrideWith((_) async => data),
          playlistDetailProvider(owner).overrideWith((_) async => data),
        ],
        child: const AsasfansApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(AsasfansApp)),
    );
    final router = c.read(appRouterProvider);
    router.go('/music/share', extra: 'preview');
    await tester.pumpAndSettle();
    expect(find.text('另存为我的歌单'), findsOneWidget);
    expect(find.text('已下架'), findsOneWidget);
    await tester.tap(find.text('播放全部'));
    expect(
      (c.read(musicAudioHandlerProvider) as _Queue).requested.single.id,
      '123',
    );
    c.read(session.notifier).state = user;
    router.go('/music/personal/mine');
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('删除歌单'), findsOneWidget);
    c.read(session.notifier).state = null;
    await tester.pumpAndSettle();
    expect(find.text('删除歌单'), findsNothing);
    expect(find.text('登录后查看我的歌单'), findsOneWidget);
  });
  testWidgets('歌单按演唱日期显示和播放，编辑仍用保存的顺序，保存后保留排序', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const owner = (id: 'mine', shared: false);
    PlaylistSong song(String id, DateTime date) => (
      id: id,
      title: '歌$id',
      track: MusicTrack(
        id: id,
        date: date,
        title: '歌$id',
        members: const ['贝拉'],
        duration: const Duration(minutes: 3),
        status: 'live',
      ),
      date: date,
      order: null,
    );
    final songs = [
      song('2', DateTime(2026, 3, 4)),
      song('3', DateTime(2026, 6, 1)),
      song('1', DateTime(2025, 1, 1)),
    ];
    var revision = 1;
    final queue = _Queue();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineTodayOverrides(),
          asfmApiProvider.overrideWithValue(_api()),
          musicAudioHandlerProvider.overrideWith((_) => queue),
          playlistSessionProvider.overrideWithValue(
            const MainSession('demo', MainUser('user', '测试')),
          ),
          playlistDetailProvider(owner).overrideWith(
            (_) async => (
              list: PersonalPlaylist('mine', '晚场', revision, false, [
                for (final song in songs) song.id,
              ]),
              songs: songs,
              offline: false,
            ),
          ),
        ],
        child: const AsasfansApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(AsasfansApp)),
    );
    final router = c.read(appRouterProvider)..go('/music/personal/mine');
    await tester.pumpAndSettle();
    Future<List<String>> played() async {
      await tester.tap(find.text('播放全部'));
      return [for (final track in queue.requested) track.id];
    }

    List<String> shown() {
      final rows = [
        for (final song in songs)
          (tester.getTopLeft(find.text(song.title)).dy, song.id),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      return [for (final (_, id) in rows) id];
    }

    expect(find.byTooltip('切换为由晚到早'), findsNothing);
    expect(await played(), ['2', '3', '1']);
    await tester.tap(find.text('演唱日期'));
    await tester.pumpAndSettle();
    expect(shown(), ['1', '2', '3']);
    expect(await played(), ['1', '2', '3']);
    await tester.tap(find.byTooltip('切换为由晚到早'));
    await tester.pumpAndSettle();
    expect(shown(), ['3', '2', '1']);
    expect(await played(), ['3', '2', '1']);

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(shown(), ['2', '3', '1']);
    expect(find.text('演唱日期'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(shown(), ['3', '2', '1']);

    // A save comes back as a new revision.
    revision++;
    c.invalidate(playlistDetailProvider(owner));
    await tester.pumpAndSettle();
    expect(shown(), ['3', '2', '1']);

    router.go('/music');
    await tester.pumpAndSettle();
    router.go('/music/personal/mine');
    await tester.pumpAndSettle();
    expect(shown(), ['2', '3', '1']);
  });

  testWidgets('works append the next page as the list reaches its end', (
    tester,
  ) async {
    const query = (
      language: null,
      genre: null,
      originalOnly: false,
      studioOnly: false,
      q: '',
      members: '',
      sort: 'count',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [asfmApiProvider.overrideWithValue(_api())],
        child: const MaterialApp(
          home: Scaffold(
            body: CustomScrollView(slivers: [MusicWorksSliver(query: query)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final page = ProviderScope.containerOf(
      tester.element(find.byType(MusicWorksSliver)),
    ).read(musicWorkListProvider(query));
    expect(page.items, hasLength(30));
    await tester.scrollUntilVisible(find.text('最后一首'), 400);
    await tester.pumpAndSettle();
    expect(page.items, hasLength(31));
    expect(page.done, isTrue);
  });

  testWidgets('work queues all versions by year with undated songs last', (
    tester,
  ) async {
    final container = await _open(tester, musicWorkPath(_work));
    expect(find.text('原唱 萧敬腾（待确认）'), findsOneWidget);
    expect(find.text('版本谱系'), findsOneWidget);
    final queue = container.read(musicAudioHandlerProvider) as _Queue;
    await tester.tap(find.text('播放全部'));
    expect(queue.requested.map((song) => song.id), ['3', '2', '4', '1']);
  });

  testWidgets('a member\'s top works play the preferred version, or the latest '
      'without one', (tester) async {
    final container = await _open(tester, musicMemberPath('乃琳'));
    final queue = container.read(musicAudioHandlerProvider) as _Queue;
    await tester.tap(find.text('播放热门曲目'));
    expect(queue.requested.map((song) => song.id), ['10', '12']);
  });

  testWidgets('a member\'s 全部演唱 reads on to the end, plays the whole of it '
      'and is searched by title', (tester) async {
    final container = await _open(tester, musicMemberPath('乃琳'));
    final queue = container.read(musicAudioHandlerProvider) as _Queue;
    await tester.tap(find.text('全部演唱'));
    await tester.pumpAndSettle();
    const sung = {
      'members': '乃琳',
      'scope': 'title',
      'performancesOnly': 'true',
      'sort': 'newest',
    };
    expect(_asked.last, {...sung, 'limit': '50'});
    await tester.tap(find.text('播放全部'));
    await tester.pumpAndSettle();
    expect(_asked, contains(equals(sung)));
    expect(queue.requested.map((song) => song.id), ['1', '2']);
    // The last page is one release, dated by when it came out.
    await tester.scrollUntilVisible(
      find.textContaining('发行于 2026.01.31'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.scrollUntilVisible(
      find.byType(TextField),
      -400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField), '海芋');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(_asked.last, {...sung, 'q': '海芋', 'limit': '50'});
    expect(find.text('没有找到匹配的演唱'), findsOneWidget);
    await tester.tap(find.text('清除搜索'));
    await tester.pumpAndSettle();
    expect(find.text('海芋恋'), findsWidgets);
  });

  testWidgets('session id with colon offers its replays without a timeline', (
    tester,
  ) async {
    await _open(tester, musicSessionPath(_session));
    expect(find.text('心之轨迹'), findsOneWidget);
    expect(find.text('本场还没有收录曲目'), findsOneWidget);
    expect(find.text('回放时间轴'), findsOneWidget);
    expect(find.text('看录播'), findsOneWidget);
    expect(find.text('录播来源'), findsOneWidget);
  });

  testWidgets('every section has 反馈 beside its title, and pages with songs '
      'take a missing version with where it was asked', (tester) async {
    final server = FeedbackServer();
    final container = await _open(
      tester,
      musicSectionPath(MusicSection.radio),
      overrides: [server.provided],
    );
    final router = container.read(appRouterProvider);
    for (final section in MusicSection.values) {
      router.go(musicSectionPath(section));
      await tester.pumpAndSettle();
      expect(find.byTooltip('反馈'), findsOneWidget, reason: section.label);
    }
    // Nothing in the player: it opens on 缺少版本.
    await tester.tap(find.byTooltip('反馈'));
    await tester.pumpAndSettle();
    expect(find.text('BV 号或 B 站链接'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    for (final (path, context) in [
      (musicWorkPath(_work), {'workId': _work, 'title': '海芋恋'}),
      (
        musicSessionPath(_session),
        {'sessionId': _session, 'date': '2026-11-28'},
      ),
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('补充缺少的版本'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('补充缺少的版本'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '歌名、日期、谁唱的'),
        '少了一首',
      );
      await tester.pump();
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(server.sent['kind'], 'missing');
      for (final entry in context.entries) {
        expect(server.context[entry.key], entry.value);
      }
    }
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('a song that stops for good offers 反馈 from any page', (
    tester,
  ) async {
    final container = await _open(tester, '/today');
    (container.read(musicAudioHandlerProvider) as _Queue).fail(
      MusicTrack(
        id: '1',
        date: DateTime(2026, 3, 4),
        title: '夜的第七章',
        members: const ['思诺'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('反馈'));
    await tester.pumpAndSettle();
    expect(find.text('电台反馈'), findsOneWidget);
    expect(find.text('播放不了'), findsOneWidget);
  });

  testWidgets('member route decodes the name', (tester) async {
    await _open(tester, musicMemberPath('嘉然'));
    expect(find.text('嘉然'), findsOneWidget);
    expect(find.text('158'), findsOneWidget);
  });

  testWidgets('catalog route decodes the playlist id', (tester) async {
    await _open(tester, musicCatalogPath(_catalog));
    expect(find.text('六年经典必听'), findsOneWidget);
  });
}
