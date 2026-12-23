import 'dart:async';

import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/features/feedback/domain/feedback_report.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_feedback.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_feedback_panel.dart';
import 'package:asasfans_next/features/music/presentation/music_player_surfaces.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/feedback_fixture.dart';
import '../helpers/library_fixture.dart';
import '../helpers/preferences_fixture.dart';

final _track = MusicTrack(
  id: '123',
  date: DateTime(2026, 3, 4),
  title: '夜的第七章',
  members: const ['思诺', '心宜'],
  duration: const Duration(seconds: 230),
  status: 'Live',
);

FmPerformance _performance({bool hasAudio = true}) => FmPerformance(
  id: '456',
  workId: 'w_7',
  sessionId: null,
  title: '夜的第七章',
  canonicalTitle: '夜的第七章',
  chineseTitle: null,
  originalArtist: null,
  language: '国语',
  genre: '流行',
  isOriginal: false,
  date: DateTime(2026, 3, 4),
  members: const ['思诺'],
  graduated: false,
  duration: const Duration(seconds: 230),
  status: 'Live',
  versionType: 'live_clip',
  studio: false,
  neteaseId: null,
  studioNeteaseId: null,
  biliBvid: 'BV175PPzPEkj',
  biliPage: 1,
  biliStart: Duration.zero,
  biliEnd: null,
  videoBvid: null,
  neteaseStart: Duration.zero,
  neteaseEnd: null,
  replayBvid: null,
  replayTitle: null,
  cover: null,
  frame: null,
  hasAudio: hasAudio,
  hasLyrics: false,
  audioHealth: 4,
  trackOrder: null,
  versions: 1,
  anchors: const [],
);

class _Api extends AsfmApi {
  _Api() : super(Dio());
  final asked = <String>[];
  FmVideoMatches Function() matches = () =>
      throw const ApiFailure(ApiFailureKind.notFound);

  @override
  Future<FmVideoMatches> byBvid(String bvid) async {
    asked.add(bvid);
    return matches();
  }

  /// The saved song goes by a newer id now.
  @override
  Future<FmLookup> lookup(Iterable<String> ids) async =>
      FmLookup({for (final id in ids) id: _performance()}, const {});
}

class _Handler extends MusicAudioHandler {
  _Handler() : super(MusicStreamRepository(Dio()));
  final heard = <String>[];
  @override
  MusicTrack? get current => _track;
  @override
  Duration position = const Duration(milliseconds: 61240);
  @override
  String? get sourceKey => 'netease';
  @override
  Duration? get playerDuration => const Duration(milliseconds: 228960);
  @override
  Future<void> playPerformance(
    MusicTrack track, {
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async => heard.add(track.id);
}

typedef _Fixture = ({FeedbackServer server, _Api api, _Handler handler});

Future<_Fixture> _open(
  WidgetTester tester, {
  void Function(BuildContext context)? open,
  String from = '/',
  Widget? body,
}) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FeedbackServer();
  final api = _Api();
  final handler = _Handler();
  Widget page() => Scaffold(
    body: Center(
      child:
          body ??
          Builder(
            builder: (context) => TextButton(
              onPressed: () => open!(context),
              child: const Text('打开'),
            ),
          ),
    ),
  );
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page()),
      GoRoute(path: '/music/player', builder: (_, _) => page()),
      GoRoute(
        path: '/music/works/:id',
        builder: (_, state) => Text('作品 ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/music/sessions/:id',
        builder: (_, state) => Text('场次 ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...offlineLibrary(),
        offlinePreferences(),
        server.provided,
        asfmApiProvider.overrideWithValue(api),
        musicAudioHandlerProvider.overrideWith((ref) => handler),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  if (from != '/') {
    unawaited(router.push(from));
    await tester.pumpAndSettle();
  }
  if (open != null) {
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }
  return (server: server, api: api, handler: handler);
}

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, label)).onPressed !=
    null;

final _videoField = find.widgetWithText(TextField, 'BV 号或 B 站链接');

void main() {
  test('a song that is not in the player says nothing of the playing', () {
    final context = musicFeedbackContext(
      MusicTrack(
        id: '9',
        date: null,
        title: '别的歌',
        members: const [],
        duration: Duration.zero,
        status: '',
      ),
      _Handler(),
    );
    expect(context, {'title': '别的歌'});
  });

  test('B 站 audio is named with its video and part', () {
    final api = AsfmApi(Dio());
    expect(
      MusicSource(
        MusicSourceKind.bilibili,
        uri: api.biliAudio('BV175PPzPEkj', 2),
      ).key,
      'bilibili:BV175PPzPEkj:p2',
    );
    expect(const MusicSource(MusicSourceKind.bilibili).key, 'bilibili');
    expect(const MusicSource(MusicSourceKind.studio).key, 'netease_studio');
  });

  testWidgets('a song asks for one problem, words for 其他, and reports the '
      'current id with how it was playing', (tester) async {
    final (:server, api: _, :handler) = await _open(
      tester,
      open: (context) => showMusicFeedback(context, track: _track),
    );
    // The song plays on while the panel is open.
    handler.position = const Duration(seconds: 90);
    expect(find.text('电台反馈'), findsOneWidget);
    expect(find.text('夜的第七章'), findsOneWidget);
    expect(find.text('思诺、心宜 · 2026.03.04'), findsOneWidget);
    expect(_enabled(tester, '发送'), isFalse);

    expect(find.text('补充说明（选填）'), findsOneWidget);
    await tester.tap(find.text('其他'));
    await tester.pumpAndSettle();
    expect(_enabled(tester, '发送'), isFalse);
    await tester.enterText(find.widgetWithText(TextField, '遇到的问题或建议'), '封面不对');
    await tester.pump();
    expect(_enabled(tester, '发送'), isTrue);

    server.gate = Completer();
    await tester.tap(find.text('发送'));
    await tester.pump();
    expect(_enabled(tester, '发送中'), isFalse);
    await tester.tap(find.text('发送中'));
    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(server.requests, hasLength(1));
    expect(server.sent['targetId'], '456');
    expect(server.sent['kind'], 'other');
    expect(server.sent['detail'], '封面不对');
    expect(
      {...server.context}
        ..remove('client')
        ..remove('version')
        ..remove('platform'),
      {
        'title': '夜的第七章',
        'date': '2026-03-04',
        'members': '思诺、心宜',
        'catalogSec': 230.0,
        'source': 'netease',
        'positionSec': 61.2,
        'durationSec': 229.0,
      },
    );
    expect(find.text('电台反馈'), findsNothing);
    expect(find.text('已收到反馈'), findsOneWidget);
  });

  testWidgets('a failure keeps the words, and says when it is too often', (
    tester,
  ) async {
    final (:server, api: _, handler: _) = await _open(
      tester,
      open: (context) => showMusicFeedback(context),
    );
    // Without a song there is nothing to report about one.
    expect(find.text('歌曲问题'), findsNothing);
    await tester.tap(find.text('其他问题'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, '遇到的问题或建议'),
      '希望能按日期排',
    );
    await tester.pump();
    server.status = 500;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('反馈失败，请稍后重试'), findsOneWidget);
    expect(find.text('希望能按日期排'), findsOneWidget);
    server.status = 429;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('反馈太频繁，请稍后再试'), findsOneWidget);
    expect(find.text('希望能按日期排'), findsOneWidget);
    server.status = 200;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(server.sent['targetId'], 'fm-general');
    expect(find.text('电台反馈'), findsNothing);
    expect(find.text('已收到反馈'), findsOneWidget);
  });

  testWidgets('a video the radio has can be heard, and one it cannot look up '
      'is sent all the same', (tester) async {
    void open(BuildContext context) => showMusicFeedback(
      context,
      page: const {'workId': 'w_1', 'title': '夜的第七章'},
      note: '夜的第七章',
    );
    final (:server, :api, :handler) = await _open(tester, open: open);
    expect(find.text('夜的第七章'), findsOneWidget);

    // The interface is not there yet: nothing is shown or held back.
    await tester.enterText(_videoField, '看 BV175PPzPEkj');
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.asked, isEmpty);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(api.asked, ['BV175PPzPEkj']);
    expect(find.text('这个视频已收录'), findsNothing);
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(server.sent['bvid'], 'BV175PPzPEkj');
    expect(server.sent['detail'], '夜的第七章');
    expect(server.context['workId'], 'w_1');

    api.matches = () => (performances: [_performance()], sessions: const []);
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(_videoField, 'BV175PPzPEkj');
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('这个视频已收录'), findsOneWidget);
    expect(find.text('夜的第七章 · 2026.03.04'), findsOneWidget);
    expect(_enabled(tester, '发送'), isTrue);
    await tester.tap(find.text('这个视频已收录'));
    await tester.pumpAndSettle();
    expect(handler.heard, ['456']);
    expect(find.text('电台反馈'), findsNothing);
  });

  testWidgets('a replay leads to its session, in place of the player', (
    tester,
  ) async {
    final (server: _, :api, handler: _) = await _open(
      tester,
      from: '/music/player',
      open: (context) => showMusicFeedback(context, track: _track),
    );
    api.matches = () => (
      performances: const [],
      sessions: [
        (
          id: '2026-01-11:BV1cb6oBwEb1',
          date: DateTime(2026, 1, 11),
          title: '【直播回放】新年歌会',
        ),
      ],
    );
    await tester.tap(find.text('缺少版本'));
    await tester.pumpAndSettle();
    await tester.enterText(_videoField, 'BV1cb6oBwEb1');
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await tester.tap(find.text('这是 2026.01.11 新年歌会 的录播'));
    await tester.pumpAndSettle();
    expect(find.text('场次 2026-01-11:BV1cb6oBwEb1'), findsOneWidget);
    expect(find.text('打开'), findsNothing);
  });

  testWidgets('a song that will not play offers 反馈 with 播放不了 picked', (
    tester,
  ) async {
    final handler = _Handler()..failure = MusicAudioHandler.noSource;
    final server = (await _open(
      tester,
      body: ProviderScope(
        overrides: [musicAudioHandlerProvider.overrideWith((ref) => handler)],
        child: MusicFailureLine(handler: handler),
      ),
    )).server;
    expect(find.text('重试'), findsNothing);
    await tester.tap(find.text('反馈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(server.sent['kind'], MusicIssue.playback.name);
    expect(server.sent['detail'], '');
  });
}
