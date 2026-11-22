import 'package:asasfans_next/app/router/app_shell.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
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
import 'package:flutter/services.dart';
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

GoRouter _buildTestShellRouter({required bool enableDockCollapse}) {
  Widget branchList(String name) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Builder(
      builder: (context) {
        final scope = AppDockCollapseScope.maybeOf(context);
        return ListView.builder(
          key: ValueKey('list-$name'),
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          itemCount: 40,
          itemExtent: 56,
          itemBuilder: (_, index) => Center(
            child: Text(
              index == 0
                  ? '$name-head-${scope?.collapsed ?? false}'
                  : '$name-row-$index',
            ),
          ),
        );
      },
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
          isTabRoot: !state.uri.path.endsWith('/sub'),
          enableDockCollapse: enableDockCollapse,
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
              floatingGlass: true,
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
        find.ancestor(
          of: find.text('9月26日'),
          matching: find.byType(Opacity),
        ),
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
    'AppPageBar floatingGlass adapts back icon by platform and caps floating groups at 3',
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
                            floatingGlass: true,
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
      expect((pushedRoute! as PageRoute<void>).transitionDuration, Duration.zero);
    },
  );

  testWidgets(
    'D5 phone dock collapses on downward scroll, keeps inline mini-player & Tools, and expands on scroll up, tap, tab switch, or keyboard',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1
        ..padding = const FakeViewPadding(top: 47, bottom: 34)
        ..viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);

      var selectionHaptics = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.selectionClick') {
            selectionHaptics++;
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

      final audio = _TestAudioHandler(withSong: true);
      final router = _buildTestShellRouter(enableDockCollapse: true);
      addTearDown(router.dispose);
      final runtime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);
      await runtime.prepare();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...offlineTodayOverrides(),
            musicAudioHandlerProvider.overrideWith((ref) => audio),
          ],
          child: AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            transparencyOverride: SystemTransparency.allowed,
            child: MaterialApp.router(
              theme: AppTheme.light.copyWith(platform: TargetPlatform.iOS),
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      AppGlassNavigation nav() =>
          tester.widget<AppGlassNavigation>(find.byType(AppGlassNavigation));

      final expandedObstruction = AppTokens.bottomChromeObstruction.value;
      expect(expandedObstruction, greaterThan(150));
      expect(nav().collapsed, isFalse);
      expect(find.byType(MusicMiniPlayer), findsOneWidget);

      final todayScrollable = find.descendant(
        of: find.byKey(const ValueKey('list-today')),
        matching: find.byType(Scrollable),
      );

      // Small downward scroll (<= 24px) does not collapse the dock.
      await tester.drag(todayScrollable, const Offset(0, -16));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isFalse);

      // Sustained downward scroll (> 24px past minScrollExtent + 24) collapses dock.
      await tester.drag(todayScrollable, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isTrue);
      expect(find.text('today-head-true'), findsOneWidget);
      // Stacked mini-player folds away into the single collapsed row.
      expect(find.byType(MusicMiniPlayer), findsNothing);
      expect(
        find.byKey(const ValueKey('dock-collapsed-active-tab')),
        findsOneWidget,
      );
      expect(find.byIcon(AppIcons.tools), findsOneWidget);
      expect(find.text(fixtureSongs.first.title), findsOneWidget);

      final collapsedObstruction = AppTokens.bottomChromeObstruction.value;
      expect(collapsedObstruction, lessThan(expandedObstruction - 40));
      expect(collapsedObstruction, greaterThan(80));

      // Bottom overscroll bounce-back (including coarse single-frame settle onto
      // maxScrollExtent) must NOT spuriously expand the dock.
      final pos = tester.state<ScrollableState>(todayScrollable).position;
      pos.jumpTo(pos.maxScrollExtent);
      await tester.pump();
      await tester.drag(todayScrollable, const Offset(0, -80));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isTrue);

      // Upward scroll (> 12px) inside scroll range expands the dock.
      await tester.drag(todayScrollable, const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isFalse);
      expect(find.byType(MusicMiniPlayer), findsOneWidget);
      expect(
        AppTokens.bottomChromeObstruction.value,
        closeTo(expandedObstruction, 1.0),
      );

      // Collapse again, then tap the collapsed active-tab circle -> haptics + expand.
      pos.jumpTo(120);
      await tester.pump();
      await tester.drag(todayScrollable, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isTrue);

      final hapticsBeforeExpandTap = selectionHaptics;
      await tester.tap(find.byKey(const ValueKey('dock-collapsed-active-tab')));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isFalse);
      expect(selectionHaptics, greaterThan(hapticsBeforeExpandTap));

      // Tab switch fires selection haptic and resets collapsed state.
      final hapticsBeforeTabSwitch = selectionHaptics;
      await tester.tap(find.text('内容').first);
      await tester.pumpAndSettle();
      expect(selectionHaptics, greaterThan(hapticsBeforeTabSwitch));

      // Collapse on Content branch, then open keyboard -> obstruction drops to 0
      // and closing keyboard restores the dock in expanded state.
      final contentScrollable = find.descendant(
        of: find.byKey(const ValueKey('list-content')),
        matching: find.byType(Scrollable),
      );
      await tester.drag(contentScrollable, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(nav().collapsed, isTrue);

      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(find.byType(AppGlassNavigation), findsNothing);
      expect(AppTokens.bottomChromeObstruction.value, 0.0);

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(nav().collapsed, isFalse);

      // Navigating to a subpage without music resets obstruction; here music is
      // active so only mini-player remains; unmounting AppShell resets to 0.
      await tester.pumpWidget(const SizedBox());
      expect(AppTokens.bottomChromeObstruction.value, 0.0);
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
