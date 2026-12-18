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

import '../helpers/today_fixture.dart';

class _Queue extends MusicAudioHandler {
  _Queue() : super(MusicStreamRepository(Dio()));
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

AsfmApi _api() {
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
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

Future<ProviderContainer> _open(WidgetTester tester, String path) async {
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
        (id: 'missing', title: '已下架', track: null),
        (id: '123', title: '演唱版本', track: song),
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
