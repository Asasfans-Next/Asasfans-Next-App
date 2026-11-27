import 'package:asasfans_next/app/router/app_shell.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/presentation/music_widgets.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/app_routes.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_navigation.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/app_scroll_edge.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:asasfans_next/shared/widgets/page_heading.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers/today_fixture.dart';
import 'visual/visual_fixture.dart';

class _TestAudioHandler extends MusicAudioHandler {
  _TestAudioHandler({bool withSong = false})
    : super(MusicStreamRepository(Dio())) {
    if (withSong) {
      restore(fixtureSongs, index: 0);
    }
  }
}

GoRouter _buildTestShellRouter() {
  Widget branchList(String name) => Scaffold(
    backgroundColor: Colors.transparent,
    body: ListView.builder(
      key: ValueKey('list-$name'),
      itemCount: 40,
      itemExtent: 56,
      itemBuilder: (_, index) => Center(child: Text('$name-row-$index')),
    ),
  );

  return GoRouter(
    initialLocation: '/today',
    routes: [
      GoRoute(
        path: '/music/player',
        builder: (_, _) => const Scaffold(body: Center(child: Text('播放页'))),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            FadeThroughBranches(
              currentIndex: shell.currentIndex,
              children: children,
            ),
        builder: (context, state, navigationShell) => AppShell(
          navigationShell: navigationShell,
          location: state.uri.path,
          isTabRoot: !state.uri.path.endsWith('/sub'),
        ),
        branches: [
          for (final slug in ['today', 'content', 'music', 'calendar', 'mine'])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/$slug',
                  builder: (_, _) => branchList(slug),
                  routes: [
                    GoRoute(
                      path: 'sub',
                      builder: (_, _) => Scaffold(
                        appBar: const AppPageBar(title: Text('子页面')),
                        body: Center(child: Text('$slug-sub')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

void main() {
  testWidgets(
    'AppPageBar.root stays pinned and cross-fades compact title as RootHeading fades out',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppPageBar.root(
              title: const Text('今日'),
              actions: [
                AppButton.icon(
                  tooltip: '搜索',
                  icon: const Icon(AppIcons.search),
                  onPressed: () {},
                ),
                AppButton.icon(
                  tooltip: '刷新',
                  icon: const Icon(AppIcons.refresh),
                  onPressed: () {},
                ),
              ],
            ),
            body: Builder(
              builder: (context) => ListView(
                controller: controller,
                padding: pageInsets(context),
                children: [
                  const RootHeading(
                    title: '9月26日 星期六',
                    subtitle: '今天 2 场安排',
                    fadeOutOnScroll: true,
                  ),
                  for (var i = 0; i < 30; i++)
                    SizedBox(height: 48, child: Text('条目 $i')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Icon actions are grouped into a single AppGlassGroup capsule.
      expect(find.byType(AppGlassGroup), findsOneWidget);

      Opacity barTitleOpacity() => tester.widget<Opacity>(
        find.ancestor(
          of: find.descendant(
            of: find.byType(AppPageBar),
            matching: find.text('今日'),
          ),
          matching: find.byType(Opacity),
        ),
      );
      Opacity headingOpacity() => tester.widget<Opacity>(
        find.ancestor(of: find.text('9月26日'), matching: find.byType(Opacity)),
      );
      AnimatedSlide barSlide() => tester.widget<AnimatedSlide>(
        find.descendant(
          of: find.byType(AppPageBar),
          matching: find.byType(AnimatedSlide),
        ),
      );
      AppScrollEdge topEdge() => tester.widget<AppScrollEdge>(
        find.descendant(
          of: find.byType(AppPageBar),
          matching: find.byType(AppScrollEdge),
        ),
      );

      // At rest: compact bar title is hidden, RootHeading is opaque, top veil is hidden.
      expect(barTitleOpacity().opacity, 0.0);
      expect(headingOpacity().opacity, 1.0);
      expect(topEdge().visible, isFalse);

      // Scroll past scrollTitleThreshold (36px): bar stays pinned, compact title appears.
      controller.jumpTo(80);
      await tester.pumpAndSettle();
      expect(barSlide().offset, Offset.zero);
      expect(barTitleOpacity().opacity, 1.0);
      expect(headingOpacity().opacity, 0.0);
      expect(topEdge().visible, isTrue);

      // Top actions remain tappable while scrolled deep into the list.
      expect(find.byTooltip('搜索'), findsOneWidget);
      expect(find.byTooltip('刷新'), findsOneWidget);
    },
  );

  testWidgets(
    'AppPageBar adapts back icon by platform and caps floating groups at 3',
    (tester) async {
      Future<void> pumpForPlatform(TargetPlatform platform) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light.copyWith(platform: platform),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppPageBar(
                            title: const Text('详情'),
                            actions: [
                              AppButton.icon(
                                tooltip: '收藏',
                                icon: const Icon(AppIcons.bookmark),
                                onPressed: () {},
                              ),
                              AppButton.icon(
                                tooltip: '更多',
                                icon: const Icon(AppIcons.more),
                                onPressed: () {},
                              ),
                              AppButton(
                                onPressed: () {},
                                child: const Text('整理'),
                              ),
                            ],
                            primaryAction: AppButton(
                              primary: true,
                              onPressed: () {},
                              child: const Text('完成'),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: const Text('打开'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开'));
        await tester.pumpAndSettle();
      }

      await pumpForPlatform(TargetPlatform.iOS);
      expect(find.byIcon(AppIcons.backApple), findsOneWidget);
      // Leading back button (1) + coalesced AppGlassGroup (2) + primary pill (3) = 3 groups max.
      expect(find.byType(AppGlassGroup), findsOneWidget);
      expect(find.text('整理'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpForPlatform(TargetPlatform.android);
      expect(find.byIcon(AppIcons.back), findsOneWidget);
    },
  );

  testWidgets(
    'pushRootPage pushes onto root Navigator with platform, sheet, viewer, and reduced-motion fallbacks',
    (tester) async {
      late BuildContext nestedContext;
      Route<dynamic>? pushedRoute;
      final observer = _RecordingNavigatorObserver(
        onPush: (route) => pushedRoute = route,
      );

      Widget app({bool disableAnimations = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: AppGlassScope(
          runtime: GlassRuntime(
            shaderFiltersSupported: false,
            load: (_) async {},
          ),
          mode: GlassMaterialMode.clear,
          child: MaterialApp(
            navigatorObservers: [observer],
            home: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) {
                  nestedContext = context;
                  return const Scaffold(body: Text('shell-body'));
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      // 1. Default platform transition uses MaterialPageRoute on root Navigator.
      final resultFuture = pushRootPage<String>(
        nestedContext,
        Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(context).pop('ok'),
              child: const Text('返回结果'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(pushedRoute, isA<MaterialPageRoute<String>>());
      await tester.tap(find.text('返回结果'));
      await tester.pumpAndSettle();
      expect(await resultFuture, 'ok');

      // 2. Sheet transition uses CupertinoSheetRoute when animations are enabled.
      // ignore: unawaited_futures
      pushRootPage<void>(
        nestedContext,
        const Scaffold(body: Text('sheet-page')),
        transition: AppRootTransition.sheet,
      );
      await tester.pumpAndSettle();
      expect(pushedRoute, isA<CupertinoSheetRoute<void>>());
      Navigator.of(nestedContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();

      // 3. Viewer transition is non-opaque so underlying route stays painted.
      // ignore: unawaited_futures
      pushRootPage<void>(
        nestedContext,
        const ColoredBox(color: Colors.transparent, child: Text('viewer-page')),
        transition: AppRootTransition.viewer,
      );
      await tester.pumpAndSettle();
      expect(pushedRoute, isA<PageRoute<void>>());
      expect((pushedRoute! as PageRoute<void>).opaque, isFalse);
      expect(find.text('shell-body'), findsOneWidget);
      Navigator.of(nestedContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();

      // 4. Reduced motion disables sheet/viewer animation durations.
      await tester.pumpWidget(app(disableAnimations: true));
      await tester.pumpAndSettle();
      // ignore: unawaited_futures
      pushRootPage<void>(
        nestedContext,
        const Scaffold(body: Text('instant-sheet')),
        transition: AppRootTransition.sheet,
      );
      await tester.pump();
      expect(
        (pushedRoute! as PageRoute<void>).transitionDuration,
        Duration.zero,
      );
    },
  );

  testWidgets(
    'AppSidebar stays 76px compact at 960px and expands to 200px with horizontal labels at 1280px',
    (tester) async {
      tester.view
        ..physicalSize = const Size(960, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final audio = _TestAudioHandler(withSong: true);
      final router = _buildTestShellRouter();
      addTearDown(router.dispose);
      final runtime = GlassRuntime(
        shaderFiltersSupported: false,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...offlineTodayOverrides(),
            musicAudioHandlerProvider.overrideWith((ref) => audio),
          ],
          child: AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.clear,
            transparencyOverride: SystemTransparency.allowed,
            child: MaterialApp.router(
              theme: AppTheme.light.copyWith(platform: TargetPlatform.macOS),
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<AppSidebar>(find.byType(AppSidebar)).expanded,
        isFalse,
      );
      expect(tester.getSize(find.byType(AppSidebar)).width, AppSidebar.width);
      expect(find.text('Asasfans'), findsNothing);
      expect(
        tester.widget<MusicDockPlayer>(find.byType(MusicDockPlayer)).expanded,
        isFalse,
      );

      // Compact rail stacks icon above label.
      final compactIcon = tester.getCenter(find.byIcon(AppIcons.today));
      final compactLabel = tester.getCenter(find.text('今日'));
      expect(compactIcon.dy, lessThan(compactLabel.dy - 10));

      // Expand window to >= 1200: sidebar widens with horizontal rows and
      // bottom-anchored Tools.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();

      expect(
        tester.widget<AppSidebar>(find.byType(AppSidebar)).expanded,
        isTrue,
      );
      expect(
        tester.getSize(find.byType(AppSidebar)).width,
        AppSidebar.expandedWidth,
      );
      expect(
        tester.widget<MusicDockPlayer>(find.byType(MusicDockPlayer)).expanded,
        isTrue,
      );

      final expandedIcon = tester.getCenter(find.byIcon(AppIcons.today));
      final expandedLabel = tester.getCenter(find.text('今日'));
      expect(expandedIcon.dx, lessThan(expandedLabel.dx));
      expect((expandedIcon.dy - expandedLabel.dy).abs(), lessThan(4));

      // Grouped desktop shortcuts populate the sidebar above bottom utilities.
      for (final shortcut in [
        '搜索',
        '二创',
        '视频',
        '动态',
        '小说',
        '收藏的歌',
        '歌单',
        '最近播放',
        '我的收藏',
        '稍后看',
        '历史记录',
      ]) {
        expect(
          find.descendant(
            of: find.byType(AppSidebar),
            matching: find.text(shortcut),
          ),
          findsOneWidget,
        );
      }
      final historyRect = tester.getRect(
        find.descendant(
          of: find.byType(AppSidebar),
          matching: find.text('历史记录'),
        ),
      );
      final toolsRect = tester.getRect(find.text('工具'));
      expect(toolsRect.top, greaterThan(historyRect.bottom));

      // Active icon uses optical fill = 1.0, inactive icon uses fill = 0.0.
      expect(tester.widget<Icon>(find.byIcon(AppIcons.today)).fill, 1.0);
      expect(tester.widget<Icon>(find.byIcon(AppIcons.content)).fill, 0.0);

      // Collapse button folds the 1280px sidebar down to the 76px compact rail,
      // and expand button restores the full grouped sidebar.
      await tester.tap(find.byTooltip('收起侧栏'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppSidebar>(find.byType(AppSidebar)).expanded,
        isFalse,
      );
      expect(tester.getSize(find.byType(AppSidebar)).width, AppSidebar.width);
      expect(
        tester.widget<MusicDockPlayer>(find.byType(MusicDockPlayer)).expanded,
        isFalse,
      );

      await tester.tap(find.byTooltip('展开侧栏'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppSidebar>(find.byType(AppSidebar)).expanded,
        isTrue,
      );
      expect(
        tester.getSize(find.byType(AppSidebar)).width,
        AppSidebar.expandedWidth,
      );
    },
  );
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  _RecordingNavigatorObserver({required this.onPush});

  final ValueChanged<Route<dynamic>> onPush;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onPush(route);
  }
}
