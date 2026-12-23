import 'dart:async';

import 'package:asasfans_next/features/music/application/music_float_lyrics_window.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';
import 'package:audio_service/audio_service.dart' as audio;
import 'package:flutter/services.dart';

import 'package:asasfans_next/app/providers.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/core/platform/external_link_service.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_browse_views.dart';
import 'package:asasfans_next/features/music/presentation/music_player_page.dart';
import 'package:asasfans_next/features/music/presentation/music_float_lyrics.dart';
import 'package:asasfans_next/features/music/presentation/music_player_route.dart';
import 'package:asasfans_next/features/music/presentation/music_widgets.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/library_fixture.dart';
import '../helpers/preferences_fixture.dart';

final _sampleTrack = MusicTrack(
  id: 'sweep:BV1na1gzcEj4:p1:5051000',
  date: DateTime(2026, 11, 28),
  title: '裂缝中的阳光',
  members: const ['心宜'],
  duration: const Duration(minutes: 3, seconds: 17),
  status: '完整',
  workId: 'w_5a2d7f50da62',
  sessionId: '2026-11-28:BV1na1gzcEj4',
  versionType: 'live_replay',
);

final _samplePerformance = FmPerformance(
  id: _sampleTrack.id,
  workId: _sampleTrack.workId!,
  sessionId: _sampleTrack.sessionId,
  title: _sampleTrack.title,
  canonicalTitle: _sampleTrack.title,
  chineseTitle: _sampleTrack.title,
  originalArtist: '林俊杰',
  language: '国语',
  genre: '流行',
  isOriginal: false,
  date: _sampleTrack.date,
  members: _sampleTrack.members,
  graduated: false,
  duration: _sampleTrack.duration,
  status: _sampleTrack.status,
  versionType: _sampleTrack.versionType!,
  studio: false,
  neteaseId: null,
  studioNeteaseId: null,
  biliBvid: 'BV113eGeXEwT',
  biliPage: 1,
  biliStart: Duration.zero,
  biliEnd: null,
  videoBvid: 'BV113eGeXEwT',
  neteaseStart: Duration.zero,
  neteaseEnd: null,
  replayBvid: 'BV1na1gzcEj4',
  replayTitle: '生日会录播',
  cover: null,
  frame: null,
  hasAudio: true,
  hasLyrics: true,
  audioHealth: 15,
  trackOrder: 3,
  versions: 2,
  anchors: const [
    FmReplayAnchor(
      kind: 'official_replay',
      bvid: 'BV1na1gzcEj4',
      page: 1,
      seq: 0,
      sourceKind: null,
      sourceStart: Duration.zero,
      sourceEnd: Duration(seconds: 197),
      start: Duration(seconds: 5051),
      end: Duration(seconds: 5248),
      alternate: false,
    ),
  ],
);

final _sampleLyrics = MusicLyrics([
  for (var i = 0; i < 12; i++)
    MusicLyricLine(Duration(seconds: (i + 1) * 10), '第 ${i + 1} 句歌词内容'),
]);

class _FakeHandler extends MusicAudioHandler {
  _FakeHandler({
    MusicTrack? track,
    List<MusicSourceKind> sources = const [],
    MusicSourceKind? source,
    Duration initialPosition = Duration.zero,
  }) : _track = track ?? _sampleTrack,
       _sources = sources,
       _source = source,
       _pos = ValueNotifier(initialPosition),
       super(MusicStreamRepository(Dio()));

  final MusicTrack _track;
  final List<MusicSourceKind> _sources;
  MusicSourceKind? _source;
  final ValueNotifier<Duration> _pos;
  final seeks = <Duration>[];
  final chosenSources = <MusicSourceKind>[];

  void setPosition(Duration value) => _pos.value = value;

  @override
  MusicTrack? get current => _track;

  @override
  List<MusicTrack> get tracks => [_track];

  @override
  int get index => 0;

  @override
  Duration get duration => _track.duration;

  @override
  Duration get position => _pos.value;

  @override
  ValueListenable<Duration> get positionListenable => _pos;

  @override
  List<MusicSourceKind> get sources => _sources;

  @override
  MusicSourceKind? get source => _source;

  @override
  Future<void> useSource(MusicSourceKind kind) async {
    chosenSources.add(kind);
    _source = kind;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _pos.value = position;
  }

  var plays = 0;

  @override
  Future<void> play() async => plays++;

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }
}

class _Streams extends MusicStreamRepository {
  _Streams() : super(Dio());
  List<MusicSource> choices = const [];
  final asked = <String>[];

  /// The sources NetEase gives no address for.
  final gone = <String>{};

  @override
  Future<void> prefetch(Iterable<String> ids) async {}

  /// Holds back finding a song's sources.
  Completer<void>? lookup;

  @override
  Future<List<MusicSource>> sources(String id) async {
    await lookup?.future;
    return choices;
  }

  @override
  Future<MusicStream?> resolveSource(MusicSource source) async {
    final name = source.relayed ? '${source.key} relay' : source.key;
    asked.add(name);
    if (gone.contains(name)) return null;
    return MusicStream(
      Uri.parse('https://example.com/${source.key}.mp3'),
      0,
      DateTime(2100),
    );
  }
}

class _FakeLinks implements ExternalLinkService {
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

Widget _playerApp({
  required _FakeHandler handler,
  FutureOr<MusicLyrics?> Function(Ref ref)? lyrics,
  FmPerformance? current,
  ExternalLinkService? links,
  GoRouter? router,
  Widget? home,
}) {
  final scope = ProviderScope(
    key: UniqueKey(),
    overrides: [
      ...offlineLibrary(),
      offlinePreferences(),
      musicAudioHandlerProvider.overrideWith((ref) => handler),
      musicCurrentProvider(
        handler.current!.id,
      ).overrideWith((ref) async => current),
      musicLyricsProvider.overrideWith(
        (ref) async => lyrics == null ? _sampleLyrics : await lyrics(ref),
      ),
      if (links != null) externalLinkServiceProvider.overrideWithValue(links),
    ],
    child: router != null
        ? MaterialApp.router(theme: AppTheme.light, routerConfig: router)
        : MaterialApp(
            theme: AppTheme.light,
            home: home ?? const MusicPlayerPage(),
          ),
  );
  return scope;
}

void main() {
  testWidgets('原生悬浮窗在同一句内只更新填色，暂停回拖和换句保持同步', (tester) async {
    const channel = MethodChannel('asasfans.next/float_lyrics');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'available' || call.method == 'permitted'
          ? true
          : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final handler = _FakeHandler(
      initialPosition: const Duration(milliseconds: 1100),
    );
    handler.playbackState.add(
      audio.PlaybackState(processingState: audio.AudioProcessingState.ready),
    );
    final c = ProviderContainer(
      overrides: [
        offlinePreferences(
          const AppPreferences(
            musicFloatLyrics: MusicFloatLyricSettings(overApps: true),
          ),
        ),
        musicAudioHandlerProvider.overrideWith((_) => handler),
        musicLyricsProvider.overrideWith(
          (_) async => const MusicLyrics([
            MusicLyricLine(Duration(seconds: 1), '星光', [
              (text: '星', startMs: 0, durationMs: 400),
              (text: '光', startMs: 600, durationMs: 300),
            ]),
            MusicLyricLine(Duration(seconds: 2), '晚风'),
          ]),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(musicFloatWindowProvider, (_, _) {});
    await tester.pump();
    await tester.pump();
    expect(calls.last.method, 'show');
    expect((calls.last.arguments as Map)['line'], '星光');
    calls.clear();
    handler.setPosition(const Duration(milliseconds: 1750));
    await tester.pump();
    expect(calls.single.method, 'progress');
    expect(calls.single.arguments, {'from': 1, 'to': 2, 'fraction': .5});
    handler.setPosition(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(calls.last.arguments, {'from': 0, 'to': 1, 'fraction': .25});
    handler.setPosition(const Duration(milliseconds: 2050));
    await tester.pump();
    expect(calls.last.method, 'show');
    expect((calls.last.arguments as Map)['line'], '晚风');
    expect((calls.last.arguments as Map).containsKey('fraction'), isFalse);
    await tester.pump(Duration.zero);
  });

  test('逐字时间沿用演唱起点，空拍停在上一字，UTF-16 边界供桌面窗口绘制', () {
    const line = MusicLyricLine(Duration(seconds: 3), '月🌙光', [
      (text: '月', startMs: 0, durationMs: 400),
      (text: '🌙', startMs: 800, durationMs: 200),
      (text: '光', startMs: 1300, durationMs: 700),
    ]);
    expect(line.sweepAt(const Duration(milliseconds: 3200)), (
      from: 0,
      to: 1,
      fraction: .5,
    ));
    expect(line.sweepAt(const Duration(milliseconds: 3650)), (
      from: 1,
      to: 3,
      fraction: 0.0,
    ));
    expect(line.sweepAt(const Duration(milliseconds: 3900)), (
      from: 1,
      to: 3,
      fraction: .5,
    ));
    expect(line.sweepAt(const Duration(seconds: 6)), (
      from: 4,
      to: 4,
      fraction: 1.0,
    ));
    expect(line.sweepAt(const Duration(seconds: 3)), (
      from: 0,
      to: 1,
      fraction: 0.0,
    ));
    expect(
      const MusicLyricLine(Duration.zero, '普通行').sweepAt(Duration.zero),
      isNull,
    );
  });

  testWidgets('悬浮歌词在换行、暂停拖动和回到前奏后沿用当前音频位置', (tester) async {
    final handler = _FakeHandler(
      initialPosition: const Duration(milliseconds: 1500),
    );
    await tester.pumpWidget(
      _playerApp(
        handler: handler,
        lyrics: (_) => const MusicLyrics([
          MusicLyricLine(Duration(seconds: 1), '星光', [
            (text: '星', startMs: 0, durationMs: 450),
            (text: '光', startMs: 600, durationMs: 350),
          ]),
          MusicLyricLine(Duration(seconds: 2), '晚风'),
          MusicLyricLine(Duration(seconds: 4), '清晨'),
        ]),
        home: const Scaffold(body: MusicFloatLyrics(sidebar: 0, docked: false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('星光'), findsOneWidget);
    expect(find.text('晚风'), findsOneWidget);
    handler.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('清晨'), findsOneWidget);
    handler.setPosition(Duration.zero);
    await tester.pump();
    expect(find.text(_sampleTrack.title), findsOneWidget);
    expect(find.text('星光'), findsOneWidget);
  });
  testWidgets(
    'lyrics highlight tracks positionListenable and tapping a timed line seeks',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final handler = _FakeHandler(
        initialPosition: const Duration(seconds: 22),
      );
      await tester.pumpWidget(
        _playerApp(handler: handler, current: _samplePerformance),
      );
      await tester.pumpAndSettle();

      // Cover is shown initially; tapping 歌词 switches to the lyrics view.
      expect(find.byType(MusicCoverHero), findsOneWidget);
      expect(find.text('歌词'), findsOneWidget);
      await tester.tap(find.text('歌词'));
      await tester.pumpAndSettle();

      final colors = AppTheme.light.colorScheme;
      TextStyle styleOf(String text) =>
          DefaultTextStyle.of(tester.element(find.text(text))).style;

      // 22s -> index 1 ("第 2 句歌词内容").
      expect(styleOf('第 2 句歌词内容').color, colors.onSurface);
      expect(styleOf('第 2 句歌词内容').fontWeight, FontWeight.w600);
      expect(styleOf('第 1 句歌词内容').color, colors.onSurfaceVariant);

      // Position update moves highlight via positionListenable.
      handler.setPosition(const Duration(seconds: 45));
      await tester.pumpAndSettle();
      expect(styleOf('第 4 句歌词内容').color, colors.onSurface);
      expect(styleOf('第 4 句歌词内容').fontWeight, FontWeight.w600);
      expect(styleOf('第 2 句歌词内容').color, colors.onSurfaceVariant);

      // Tapping a timed line seeks to its timestamp.
      await tester.tap(find.text('第 6 句歌词内容'));
      await tester.pumpAndSettle();
      expect(handler.seeks, [const Duration(seconds: 60)]);
      // A tapped line plays from there, as on the web radio.
      expect(handler.plays, 1);
      expect(styleOf('第 6 句歌词内容').color, colors.onSurface);

      // Dragging the lyrics pauses auto-following while the pause timer runs.
      final lyricsScroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -140));
      await tester.pump();
      final draggedOffset = lyricsScroll.position.pixels;
      expect(draggedOffset, greaterThan(0));
      handler.setPosition(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 500));
      expect(lyricsScroll.position.pixels, closeTo(draggedOffset, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wide player shows cover and lyrics side by side without the toggle button, and handles empty/loading/error lyrics',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final handler = _FakeHandler(
        initialPosition: const Duration(seconds: 15),
      );
      await tester.pumpWidget(
        _playerApp(handler: handler, current: _samplePerformance),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MusicCoverHero), findsOneWidget);
      expect(find.text('第 1 句歌词内容'), findsOneWidget);
      // The action row has no 歌词 toggle at >= 840 (歌词 only appears in the right pane's segments).
      expect(find.byIcon(AppIcons.subtitles), findsNothing);
      expect(tester.takeException(), isNull);

      // Loading shows AppLoading.inline().
      final pending = Completer<MusicLyrics?>();
      await tester.pumpWidget(
        _playerApp(handler: _FakeHandler(), lyrics: (_) => pending.future),
      );
      await tester.pump();
      expect(
        tester.widget<AppLoading>(find.byType(AppLoading)).variant,
        AppLoadingVariant.inline,
      );

      // Empty lyrics shows quiet 这首歌暂无歌词.
      await tester.pumpWidget(
        _playerApp(handler: _FakeHandler(), lyrics: (_) => null),
      );
      await tester.pumpAndSettle();
      expect(find.text('这首歌暂无歌词'), findsOneWidget);

      // Error shows quiet line with retry.
      var attempts = 0;
      await tester.pumpWidget(
        _playerApp(
          handler: _FakeHandler(),
          lyrics: (_) {
            attempts++;
            if (attempts == 1) throw Exception('boom');
            return const MusicLyrics([MusicLyricLine(null, '重试后加载的纯文本歌词')]);
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('歌词加载失败'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('重试后加载的纯文本歌词'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'source chip appears only with two or more sources and calls useSource',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // One source: no source chip.
      final single = _FakeHandler(
        sources: const [MusicSourceKind.netease],
        source: MusicSourceKind.netease,
      );
      await tester.pumpWidget(_playerApp(handler: single));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切换音源'), findsNothing);
      expect(find.text('网易云'), findsNothing);

      // Multiple sources: chip opens AppMenu with current checked, selecting calls useSource.
      final multi = _FakeHandler(
        sources: const [
          MusicSourceKind.studio,
          MusicSourceKind.netease,
          MusicSourceKind.bilibili,
        ],
        source: MusicSourceKind.studio,
      );
      await tester.pumpWidget(_playerApp(handler: multi));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切换音源'), findsOneWidget);
      expect(find.text('网易云精修'), findsOneWidget);

      await tester.tap(find.byTooltip('切换音源'));
      await tester.pumpAndSettle();

      final menu = tester.widget<AppMenuSurface>(find.byType(AppMenuSurface));
      final items = menu.items.whereType<AppMenuItem>().toList();
      expect(items.map((e) => (e.label, e.selected)), [
        ('网易云精修', true),
        ('网易云', false),
        ('B 站', false),
      ]);

      await tester.tap(find.text('B 站'));
      await tester.pumpAndSettle();
      expect(multi.chosenSources, [MusicSourceKind.bilibili]);
      expect(find.text('B 站'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'title metadata shows version and original artist, links sit under the player and 去作品页 closes player then navigates',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final links = _FakeLinks();
      final handler = _FakeHandler();
      String? workLanded;
      String? sessionLanded;
      final router = GoRouter(
        initialLocation: '/music',
        routes: [
          GoRoute(
            path: '/music',
            builder: (_, _) => const Scaffold(body: Text('音乐页')),
            routes: [
              GoRoute(
                path: 'works/:id',
                builder: (_, state) {
                  workLanded = state.pathParameters['id'];
                  return Scaffold(
                    body: Text('作品:${state.pathParameters['id']}'),
                  );
                },
              ),
              GoRoute(
                path: 'sessions/:id',
                builder: (_, state) {
                  sessionLanded = state.pathParameters['id'];
                  return Scaffold(
                    body: Text('场次:${state.pathParameters['id']}'),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: '/music/player',
            pageBuilder: (_, state) => MusicPlayerRoutePage(
              key: state.pageKey,
              child: const MusicPlayerPage(),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        _playerApp(
          handler: handler,
          current: _samplePerformance,
          links: links,
          router: router,
        ),
      );
      await tester.pumpAndSettle();
      unawaited(router.push('/music/player'));
      await tester.pumpAndSettle();

      // Secondary metadata line under singers.
      expect(find.text('录播 · 原唱 林俊杰'), findsOneWidget);

      // The replay and video sit under the player.
      expect(find.text('看视频'), findsOneWidget);
      await tester.ensureVisible(find.text('看录播'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('看录播'));
      await tester.pumpAndSettle();
      expect(links.opened, [_samplePerformance.replayLink]);

      // Open more menu -> 去作品页 closes player and navigates to work path.
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('去场次页'), findsOneWidget);
      expect(find.text('播放器设置'), findsOneWidget);
      await tester.tap(find.text('去作品页'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicPlayerPage), findsNothing);
      expect(workLanded, _samplePerformance.workId);
      expect(find.text('作品:${_samplePerformance.workId}'), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.path,
        musicWorkPath(_samplePerformance.workId),
      );

      // Re-open player -> 去场次页 closes player and navigates to session path.
      unawaited(router.push('/music/player'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('去场次页'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicPlayerPage), findsNothing);
      expect(sessionLanded, _samplePerformance.sessionId);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'player surfaces handle very long titles and undated tracks without overflow',
    (tester) async {
      final longTrack = MusicTrack(
        id: 'bili:BV113eGeXEwT',
        date: null,
        title: '这是一首标题超级长长长长长长长长长长到一定会被截断的多人合唱歌回曲目',
        members: const ['嘉然', '贝拉', '乃琳', '心宜', '思诺'],
        duration: const Duration(minutes: 4, seconds: 20),
        status: '完整',
        versionType: 'official_cover',
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final (size, widget) in [
        (const Size(320, 640), const MusicPlayerPage() as Widget),
        (
          const Size(320, 640),
          const Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MusicMiniPlayer(),
            ),
          ),
        ),
        (
          const Size(900, 640),
          const Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MusicPlayerBar(),
            ),
          ),
        ),
        (
          const Size(400, 640),
          const Scaffold(
            body: Row(
              children: [
                MusicDockPlayer(expanded: true),
                SizedBox(width: 12),
                MusicDockPlayer(expanded: false),
              ],
            ),
          ),
        ),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          _playerApp(
            handler: _FakeHandler(
              track: longTrack,
              sources: const [MusicSourceKind.studio, MusicSourceKind.bilibili],
              source: MusicSourceKind.studio,
            ),
            home: widget,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('网易云该出声却没有声音时，断流 6 秒或等满 18 秒换下一个音源，能播、暂停、切歌和停止都不再计时', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    void mock(String name, Future<Object?> Function(MethodCall) callback) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, callback);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    const idle = 0, loading = 1, buffering = 2, ready = 3;
    var events = '';
    Future<void> emit(int state, {int at = 0, int ahead = 0, int? error}) =>
        messenger.handlePlatformMessage(
          events,
          const StandardMethodCodec().encodeSuccessEnvelope({
            'processingState': state,
            'updatePosition': at * 1000000,
            'updateTime': DateTime.now().millisecondsSinceEpoch,
            'bufferedPosition': (at + ahead) * 1000000,
            'duration': 180000000,
            'currentIndex': 0,
            'errorCode': error,
          }),
          (_) {},
        );
    // The sources that never open, those that cannot be, and those whose
    // failure only the player's state tells of, as on Windows.
    var stuck = <String>{};
    var broken = <String>{};
    var dead = <String>{};
    // Holds back a player being set up.
    Completer<void>? setup;
    var openedAt = 0;
    final streams = _Streams();
    for (final name in [
      'plugins.flutter.io/path_provider',
      'com.tekartik.sqflite',
    ]) {
      mock(name, (_) => Completer<Object?>().future);
    }
    for (final name in [
      'asasfans.next/music_loudness',
      'com.ryanheise.audio_session',
      'com.ryanheise.audio_service.client.methods',
      'com.ryanheise.audio_service.handler.methods',
    ]) {
      mock(name, (_) async => null);
    }
    mock('com.ryanheise.just_audio.methods', (call) async {
      if (call.method != 'init') return <String, Object?>{};
      await setup?.future;
      final id = (call.arguments as Map<Object?, Object?>)['id'];
      events = 'com.ryanheise.just_audio.events.$id';
      mock(events, (_) async => null);
      mock('com.ryanheise.just_audio.data.$id', (_) async => null);
      mock('com.ryanheise.just_audio.methods.$id', (call) async {
        if (call.method != 'load') return <String, Object?>{};
        final args = call.arguments as Map<Object?, Object?>;
        final key = streams.asked.last;
        openedAt = (args['initialPosition'] as int? ?? 0) ~/ 1000000;
        // Where it starts is reported before anything has arrived.
        await emit(loading);
        await emit(loading, at: openedAt);
        if (dead.contains(key)) await emit(idle, error: 1);
        if (stuck.contains(key) || dead.contains(key)) {
          return Completer<Object?>().future;
        }
        if (broken.contains(key)) {
          throw PlatformException(code: '1', message: 'unavailable');
        }
        await emit(ready, at: openedAt);
        return {'duration': 180000000};
      });
      return <String, Object?>{};
    });

    // The player also waits on futures the fake clock does not run.
    Future<void> pass(num seconds) async {
      await tester.pump(Duration(milliseconds: (seconds * 1000).round()));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
    }

    const netease = MusicSource(MusicSourceKind.netease, neteaseId: '1');
    const studio = MusicSource(MusicSourceKind.studio, neteaseId: '2');
    const bilibili = MusicSource(MusicSourceKind.bilibili);
    final copy = MusicSource(
      MusicSourceKind.cdn,
      origin: netease,
      uri: Uri.parse('https://example.com/copy.mp3'),
    );
    final songs = [
      for (final id in ['a', 'b', 'c', 'd'])
        MusicTrack(
          id: id,
          date: null,
          title: id,
          members: const [],
          duration: const Duration(minutes: 3),
          status: '',
        ),
    ];
    final handler = MusicAudioHandler(streams);
    Future<void> open(List<MusicSource> choices, {int at = 0}) async {
      streams
        ..choices = choices
        ..asked.clear();
      unawaited(handler.playTracks(songs, at: Duration(seconds: at)));
      await pass(0);
    }

    // 加载途中断流，也是播放器的第一次加载。
    stuck = {'netease'};
    await open([netease, bilibili, copy], at: 9);
    await pass(5.9);
    expect(streams.asked, ['netease']);
    expect(handler.sourceKey, 'netease');
    await pass(.1);
    expect(streams.asked, ['netease', 'cdn']);
    expect(handler.source, MusicSourceKind.cdn);
    expect(handler.playing, isTrue);
    expect(openedAt, 9);
    // AS CDN 不计时。
    await emit(buffering, at: 12);
    await pass(30);
    expect(handler.source, MusicSourceKind.cdn);

    // 还在收数据时继续等，等满 18 秒才换。
    await open([netease, copy]);
    for (var i = 1; i <= 3; i++) {
      await pass(5);
      await emit(loading, ahead: i);
    }
    await pass(2.9);
    expect(streams.asked, ['netease']);
    await pass(.1);
    expect(streams.asked, ['netease', 'cdn']);

    // 播放途中断流，从同一位置接切片。
    stuck = {};
    await open([netease, bilibili, copy]);
    await emit(buffering, at: 9);
    await pass(5.9);
    expect(handler.source, MusicSourceKind.netease);
    await pass(.1);
    expect(streams.asked, ['netease', 'cdn']);
    expect(openedAt, 9);
    expect(handler.playing, isTrue);

    // 能播了、暂停了、切歌了、停止了都不再计时。
    await open([netease, copy]);
    await emit(buffering);
    await pass(5);
    await emit(ready);
    await pass(20);
    await emit(buffering);
    await pass(5);
    unawaited(handler.pause());
    await pass(20);
    unawaited(handler.play());
    await pass(5);
    unawaited(handler.skipToNext());
    await pass(20);
    expect(handler.current, songs[1]);
    expect(handler.playing, isTrue);
    await emit(buffering);
    await pass(5);
    unawaited(handler.stop());
    await pass(20);
    expect(streams.asked, ['netease', 'netease']);
    expect(handler.failure, isNull);

    // 上一首一直打不开时切歌，下一首照常从网易云开始。
    stuck = {'netease'};
    await open([netease, copy]);
    await pass(3);
    stuck = {};
    unawaited(handler.skipToNext());
    await pass(20);
    expect(streams.asked, ['netease', 'netease']);
    expect(handler.playing, isTrue);

    // 播放器还没重建好又切歌，最后那首照常播放。
    stuck = {'netease'};
    await open([netease, copy]);
    unawaited(handler.skipToNext());
    setup = Completer();
    await pass(1);
    stuck = {};
    unawaited(handler.skipToNext());
    await pass(1);
    unawaited(handler.skipToNext());
    await pass(1);
    setup.complete();
    setup = null;
    await pass(1);
    expect(handler.current, songs[3]);
    expect(handler.failure, isNull);
    expect(handler.source, MusicSourceKind.netease);
    expect(handler.playing, isTrue);

    // 只从播放器状态得知打不开时，也换下一个。
    unawaited(handler.stop());
    await pass(0);
    dead = {'netease'};
    await open([netease, copy]);
    await pass(1);
    expect(streams.asked, ['netease', 'cdn']);
    expect(handler.playing, isTrue);
    dead = {};

    // 播放器报错时给的位置可能是旧的，仍从断掉的位置接。
    await open([netease, copy]);
    await emit(ready, at: 60);
    await emit(idle, error: 1);
    await pass(0);
    expect(streams.asked, ['netease', 'cdn']);
    expect(openedAt, 60);

    // 上一首中断后还在找音源时切歌，这一首中断照样接上，进度照常走。
    await open([netease, copy]);
    final lookup = streams.lookup = Completer();
    await emit(idle, error: 1);
    await pass(0);
    streams.lookup = null;
    unawaited(handler.skipToNext());
    await pass(0);
    await emit(ready, at: 10);
    await emit(idle, error: 1);
    await pass(0);
    expect(streams.asked, ['netease', 'netease', 'cdn']);
    expect(openedAt, 10);
    await emit(ready, at: 90);
    await pass(0);
    expect(handler.position.inSeconds, 90);
    lookup.complete();
    await pass(0);
    expect(handler.current, songs[1]);
    expect(handler.playing, isTrue);

    // 取不到地址的音源也算试过，反馈照样带上它。
    streams.gone.addAll(['netease', 'netease relay']);
    await open([netease]);
    expect(handler.failure, MusicAudioHandler.noSource);
    expect(handler.sourceKey, 'netease');
    streams.gone.clear();

    // 睡眠定时在加载途中到点后不换。
    unawaited(handler.stop());
    stuck = {'netease'};
    await open([netease, copy]);
    handler.setSleepTimer(const Duration(seconds: 3));
    await pass(20);
    expect(streams.asked, ['netease']);

    // 没有切片时，同一首录音改由电台转发，转发的不再计时。
    unawaited(handler.stop());
    await pass(0);
    await open([netease, bilibili], at: 9);
    await pass(6);
    expect(streams.asked, ['netease', 'netease relay']);
    expect(openedAt, 9);
    expect(handler.source, MusicSourceKind.netease);
    expect(handler.playing, isTrue);
    await emit(buffering, at: 12);
    await pass(60);
    expect(streams.asked, hasLength(2));
    stuck = {};

    // 中断后先重新要一次地址，再中断就由电台转发。
    await open([netease, bilibili]);
    for (final next in ['netease', 'netease relay']) {
      await emit(ready, at: 9, error: 1);
      await pass(0);
      expect(streams.asked.last, next);
      expect(openedAt, 9);
      expect(handler.playing, isTrue);
    }
    expect(streams.asked, hasLength(3));

    // 出错重试过一次后断流，仍然换到还没试过的音源。
    broken = {'netease_studio relay'};
    await open([studio, netease, bilibili]);
    await emit(ready, at: 9, error: 1);
    await pass(0);
    expect(streams.asked, ['netease_studio', 'netease_studio']);
    for (final next in ['netease', 'netease relay']) {
      await emit(buffering, at: 9);
      await pass(6);
      expect(streams.asked.last, next);
      expect(handler.failure, isNull);
    }
    broken = {};
    // 接手的音源出错时照样重试一次。
    await emit(ready, at: 9, error: 2);
    await pass(0);
    expect(handler.playing, isTrue);
    expect(handler.failure, isNull);

    // 停在 9 秒的播放器重新加载，位置归零不算收到数据。其余音源都放不了时，
    // 回到断流的那个继续等。
    unawaited(handler.stop());
    await pass(0);
    stuck = {'netease'};
    broken = {'netease relay', 'bilibili'};
    await open([netease, bilibili]);
    await pass(6);
    expect(streams.asked, ['netease', 'netease relay', 'bilibili', 'netease']);
    await pass(60);
    expect(streams.asked, hasLength(4));
    expect(handler.loading, isTrue);
    expect(handler.failure, isNull);

    unawaited(handler.stop());
    await pass(0);
  });
}
