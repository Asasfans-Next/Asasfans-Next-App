import 'dart:async';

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
}
