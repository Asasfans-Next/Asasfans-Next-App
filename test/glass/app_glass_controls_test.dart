import 'dart:math' as math;
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_dialog.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/app_panel.dart';
import 'package:asasfans_next/shared/widgets/app_toast.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_surface.dart';
import 'package:asasfans_next/shared/widgets/glass/app_scroll_edge.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

Widget _controlsHarness({
  required GlassRuntime runtime,
  required GlassMaterialMode mode,
  required Widget child,
  GlassDetail detail = GlassDetail.platform,
  SystemTransparency transparency = SystemTransparency.allowed,
  TargetPlatform platform = TargetPlatform.android,
  Brightness brightness = Brightness.light,
  bool highContrast = false,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  final theme = AppTheme.resolve(
    brightness,
    highContrast: highContrast,
  ).copyWith(platform: platform);
  return MaterialApp(
    theme: theme,
    darkTheme: theme,
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, appChild) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        highContrast: highContrast,
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: AppGlassScope(
        runtime: runtime,
        mode: mode,
        detail: detail,
        transparencyOverride: transparency,
        child: appChild!,
      ),
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets(
    'solid tier, reduce transparency, high contrast, and unsupported runtime allocate zero BackdropFilters or liquid shaders',
    (tester) async {
      final supportedRuntime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      final unsupportedRuntime = GlassRuntime(
        shaderFiltersSupported: false,
        load: (_) async {},
      );
      addTearDown(supportedRuntime.dispose);
      addTearDown(unsupportedRuntime.dispose);
      await supportedRuntime.prepare(premium: true);

      Widget specimen() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppGlassButton.icon(
            onPressed: () {},
            icon: const Icon(AppIcons.back),
            tooltip: '返回',
          ),
          AppGlassButton(onPressed: () {}, child: const Text('看原图')),
          AppGlassButton.withIcon(
            onPressed: () {},
            icon: const Icon(AppIcons.openOriginal),
            label: const Text('去 B 站看原动态'),
            primary: true,
          ),
          AppGlassGroup(
            children: [
              AppGlassButton.icon(
                onPressed: () {},
                icon: const Icon(AppIcons.search),
                tooltip: '搜索',
              ),
              AppGlassButton.icon(
                onPressed: () {},
                icon: const Icon(AppIcons.refresh),
                tooltip: '刷新',
                selected: true,
              ),
            ],
          ),
          const AppScrollEdge(
            side: AppScrollEdgeSide.top,
            extent: 64,
            progressiveBlur: true,
          ),
          const AppScrollEdge(
            side: AppScrollEdgeSide.bottom,
            extent: 64,
            progressiveBlur: true,
          ),
        ],
      );

      final cases = <({
        String name,
        GlassRuntime runtime,
        GlassMaterialMode mode,
        SystemTransparency transparency,
        bool highContrast,
      })>[
        (
          name: 'user solid mode',
          runtime: supportedRuntime,
          mode: GlassMaterialMode.clear,
          transparency: SystemTransparency.allowed,
          highContrast: false,
        ),
        (
          name: 'system reduced transparency',
          runtime: supportedRuntime,
          mode: GlassMaterialMode.liquid,
          transparency: SystemTransparency.reduced,
          highContrast: false,
        ),
        (
          name: 'system high contrast',
          runtime: supportedRuntime,
          mode: GlassMaterialMode.liquid,
          transparency: SystemTransparency.allowed,
          highContrast: true,
        ),
        (
          name: 'unsupported shader runtime',
          runtime: unsupportedRuntime,
          mode: GlassMaterialMode.liquid,
          transparency: SystemTransparency.allowed,
          highContrast: false,
        ),
      ];

      for (final c in cases) {
        await tester.pumpWidget(
          _controlsHarness(
            runtime: c.runtime,
            mode: c.mode,
            detail: GlassDetail.full,
            transparency: c.transparency,
            highContrast: c.highContrast,
            child: specimen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsNothing, reason: c.name);
        expect(find.byType(AdaptiveGlass), findsNothing, reason: c.name);
        expect(
          find.byType(LightweightLiquidGlass),
          findsNothing,
          reason: c.name,
        );
        expect(find.byType(ProgressiveBlur), findsNothing, reason: c.name);
        expect(tester.takeException(), isNull, reason: c.name);
      }
    },
  );

  testWidgets(
    'AppGlassGroup shares one glass layer with zero nested glass and renders empty children as SizedBox.shrink',
    (tester) async {
      final runtime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);
      await runtime.prepare(premium: true);

      bool? insideFromGroupChild;
      bool? insideOutsideGroup;

      for (final (platform, detail, expectedQuality) in [
        (TargetPlatform.android, GlassDetail.platform, GlassQuality.standard),
        (TargetPlatform.iOS, GlassDetail.full, GlassQuality.premium),
      ]) {
        await tester.pumpWidget(
          _controlsHarness(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            platform: platform,
            detail: detail,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppGlassGroup(key: ValueKey('empty'), children: []),
                Builder(
                  builder: (context) {
                    insideOutsideGroup = AppGlassGroup.isInside(context);
                    return AppGlassButton.icon(
                      key: const ValueKey('standalone'),
                      onPressed: () {},
                      icon: const Icon(AppIcons.back),
                      tooltip: '返回',
                    );
                  },
                ),
                AppGlassGroup(
                  key: const ValueKey('group'),
                  children: [
                    Builder(
                      builder: (context) {
                        insideFromGroupChild = AppGlassGroup.isInside(context);
                        return AppGlassButton.icon(
                          key: const ValueKey('g1'),
                          onPressed: () {},
                          icon: const Icon(AppIcons.search),
                          tooltip: '搜索',
                        );
                      },
                    ),
                    AppGlassButton.icon(
                      key: const ValueKey('g2'),
                      onPressed: () {},
                      icon: const Icon(AppIcons.updates),
                      tooltip: '更新',
                      selected: true,
                    ),
                    AppGlassButton.icon(
                      key: const ValueKey('g3'),
                      onPressed: () {},
                      icon: const Icon(AppIcons.refresh),
                      tooltip: '刷新',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(insideOutsideGroup, isFalse);
        expect(insideFromGroupChild, isTrue);

        // Empty group renders zero-size SizedBox.shrink with zero surfaces.
        expect(tester.getSize(find.byKey(const ValueKey('empty'))), Size.zero);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('empty')),
            matching: find.byType(AppGlassSurface),
          ),
          findsNothing,
        );

        // Populated group mounts ONE shared AppGlassSurface and ONE AdaptiveGlass.
        final group = find.byKey(const ValueKey('group'));
        expect(tester.getSize(group).height, 44.0);
        expect(
          find.descendant(of: group, matching: find.byType(AppGlassSurface)),
          findsOneWidget,
        );
        final groupGlass = find.descendant(
          of: group,
          matching: find.byType(AdaptiveGlass),
        );
        expect(groupGlass, findsOneWidget);
        expect(
          tester.widget<AdaptiveGlass>(groupGlass).quality,
          expectedQuality,
        );

        // Inner slots are 36x36 with zero nested glass surfaces.
        for (final key in ['g1', 'g2', 'g3']) {
          final item = find.byKey(ValueKey(key));
          expect(tester.getSize(item), const Size(36, 36));
          expect(
            find.descendant(of: item, matching: find.byType(AppGlassSurface)),
            findsNothing,
          );
          expect(
            find.descendant(of: item, matching: find.byType(AdaptiveGlass)),
            findsNothing,
          );
        }

        // Standalone button also passes AppGlassStyle.qualityOf(context).
        final standaloneGlass = find.descendant(
          of: find.byKey(const ValueKey('standalone')),
          matching: find.byType(AdaptiveGlass),
        );
        expect(standaloneGlass, findsOneWidget);
        expect(
          tester.widget<AdaptiveGlass>(standaloneGlass).quality,
          expectedQuality,
        );
      }
    },
  );

  testWidgets(
    'standalone AppGlassButton enforces >= 48 touch target on mobile, 44 visual size on desktop, and scales at 2x text',
    (tester) async {
      final runtime = GlassRuntime(
        shaderFiltersSupported: false,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);

      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        var iconTaps = 0;
        var ctaTaps = 0;
        await tester.pumpWidget(
          _controlsHarness(
            runtime: runtime,
            mode: GlassMaterialMode.clear,
            platform: platform,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppGlassButton.icon(
                  key: const ValueKey('icon-btn'),
                  onPressed: () => iconTaps++,
                  icon: const Icon(AppIcons.back),
                  tooltip: '返回',
                ),
                AppGlassButton.withIcon(
                  key: const ValueKey('cta-btn'),
                  onPressed: () => ctaTaps++,
                  icon: const Icon(AppIcons.openOriginal),
                  label: const Text('去 B 站看原动态'),
                  primary: true,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final iconBtn = find.byKey(const ValueKey('icon-btn'));
        final iconRect = tester.getRect(iconBtn);
        expect(iconRect.width, greaterThanOrEqualTo(48));
        expect(iconRect.height, greaterThanOrEqualTo(48));
        // Visual circle inside remains 44x44.
        expect(
          tester.getSize(
            find.descendant(
              of: iconBtn,
              matching: find.byType(AppGlassSurface),
            ),
          ),
          const Size(44, 44),
        );
        // Outer 2px touch margin is hit-testable.
        await tester.tapAt(iconRect.topLeft + const Offset(1.5, 1.5));
        await tester.pump();
        expect(iconTaps, 1);

        final ctaBtn = find.byKey(const ValueKey('cta-btn'));
        final ctaRect = tester.getRect(ctaBtn);
        expect(ctaRect.width, greaterThanOrEqualTo(48));
        expect(ctaRect.height, greaterThanOrEqualTo(48));
        await tester.tapAt(ctaRect.topLeft + const Offset(8, 1.5));
        await tester.pump();
        expect(ctaTaps, 1);
      }

      for (final desktop in [TargetPlatform.macOS, TargetPlatform.windows]) {
        await tester.pumpWidget(
          _controlsHarness(
            runtime: runtime,
            mode: GlassMaterialMode.clear,
            platform: desktop,
            child: AppGlassButton.icon(
              key: const ValueKey('desktop-icon'),
              onPressed: () {},
              icon: const Icon(AppIcons.back),
              tooltip: '返回',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.byKey(const ValueKey('desktop-icon'))),
          const Size(44, 44),
        );
      }

      // 320px narrow viewport with 2.0x accessibility text scale.
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _controlsHarness(
          runtime: runtime,
          mode: GlassMaterialMode.clear,
          textScale: 2.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppGlassButton.withIcon(
                  key: const ValueKey('scaled-cta'),
                  onPressed: () {},
                  icon: const Icon(AppIcons.openOriginal),
                  label: const Text('去 B 站看原动态'),
                  primary: true,
                ),
                const SizedBox(height: 8),
                AppGlassGroup(
                  key: const ValueKey('scaled-group'),
                  children: [
                    AppGlassButton.icon(
                      onPressed: () {},
                      icon: const Icon(AppIcons.search),
                      tooltip: '搜索',
                    ),
                    AppGlassButton(
                      onPressed: () {},
                      child: const Text('筛选'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('scaled-cta'))).height,
        greaterThan(44),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('scaled-group'))).height,
        greaterThan(44),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard focus, Enter/Space activation, material round-trips, tooltips, and semantics work cleanly',
    (tester) async {
      final runtime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);
      await runtime.prepare();
      final mode = ValueNotifier(GlassMaterialMode.liquid);
      addTearDown(mode.dispose);

      final log = <String>[];
      final semanticsHandle = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (_, child) => ValueListenableBuilder(
            valueListenable: mode,
            builder: (_, current, _) => AppGlassScope(
              runtime: runtime,
              mode: current,
              transparencyOverride: SystemTransparency.allowed,
              child: child!,
            ),
          ),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppGlassButton.icon(
                    key: const ValueKey('back'),
                    onPressed: () => log.add('back'),
                    icon: const Icon(AppIcons.back),
                    tooltip: '返回',
                  ),
                  AppGlassButton.icon(
                    key: const ValueKey('disabled'),
                    onPressed: null,
                    icon: const Icon(AppIcons.delete),
                    tooltip: '不可用',
                  ),
                  AppGlassGroup(
                    children: [
                      AppGlassButton.icon(
                        key: const ValueKey('fav'),
                        onPressed: () => log.add('fav'),
                        icon: const Icon(AppIcons.favoriteOn),
                        tooltip: '已收藏',
                        selected: true,
                      ),
                      AppGlassButton.withIcon(
                        key: const ValueKey('origin'),
                        onPressed: () => log.add('origin'),
                        icon: const Icon(AppIcons.image),
                        label: const Text('看原图'),
                        tooltip: '查看原图',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tooltip lookup and semantics flags.
      expect(find.byTooltip('返回'), findsOneWidget);
      expect(find.byTooltip('已收藏'), findsOneWidget);
      expect(find.byTooltip('查看原图'), findsOneWidget);

      final favData = tester.getSemantics(find.byKey(const ValueKey('fav'))).getSemanticsData();
      expect(favData.label, '已收藏');
      expect(favData.flagsCollection.isButton, isTrue);
      expect(favData.flagsCollection.isSelected, Tristate.isTrue);
      expect(favData.hasAction(SemanticsAction.tap), isTrue);

      final disabledData = tester
          .getSemantics(find.byKey(const ValueKey('disabled')))
          .getSemanticsData();
      expect(disabledData.label, '不可用');
      expect(disabledData.flagsCollection.isEnabled, Tristate.isFalse);
      expect(disabledData.hasAction(SemanticsAction.tap), isFalse);

      // Keyboard traversal: Tab -> 'back', Enter activates; next Tab skips disabled -> 'fav'.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(log, ['back']);

      // Switch liquid -> clear -> liquid and continue keyboard focus into group.
      mode.value = GlassMaterialMode.clear;
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(log, ['back', 'fav']);

      mode.value = GlassMaterialMode.liquid;
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(log, ['back', 'fav', 'origin']);
      semanticsHandle.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'solid, selected, and deep-rose primary floating controls maintain >= 4.5:1 contrast across light and dark backdrops',
    () {
      const backdrops = [
        Colors.black,
        Colors.white,
        AppTheme.dianaPink,
        AppTokens.pageLight,
        AppTokens.pageDark,
      ];

      for (final brightness in Brightness.values) {
        final solidSurface = AppGlassSurface.surfaceColor(brightness);
        final solidFg = AppGlassSurface.foregroundColor(brightness);

        for (final backdrop in backdrops) {
          // 1. Solid fallback normal surface.
          expect(
            _contrastRatio(
              solidFg,
              Color.alphaBlend(solidSurface, backdrop),
            ),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness solid normal over $backdrop',
          );

          // 2. Primary deep-rose CTA (solid & liquid).
          for (final liquid in [false, true]) {
            final primaryBg = Color.alphaBlend(
              AppGlassButton.primaryFill(liquid: liquid),
              backdrop,
            );
            expect(
              _contrastRatio(AppGlassButton.primaryForeground, primaryBg),
              greaterThanOrEqualTo(4.5),
              reason: '$brightness primary (liquid=$liquid) over $backdrop',
            );
          }

          // 3. Selected floating control (solid & liquid).
          for (final liquid in [false, true]) {
            final selectedBg = Color.alphaBlend(
              AppGlassButton.selectedFill(brightness, liquid: liquid),
              backdrop,
            );
            final selectedFg = AppGlassButton.selectedForeground(
              brightness,
              liquid: liquid,
            );
            expect(
              _contrastRatio(selectedFg, selectedBg),
              greaterThanOrEqualTo(4.5),
              reason: '$brightness selected (liquid=$liquid) over $backdrop',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'AppScrollEdge ignores pointer events, defaults to linear veil in Wave 1, and activates ProgressiveBlur only when requested in liquid mode',
    (tester) async {
      final runtime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);
      await runtime.prepare();

      expect(AppScrollEdge.defaultProgressiveBlur, isFalse);

      var behindTaps = 0;
      final visible = ValueNotifier(true);
      final progressive = ValueNotifier<bool?>(null);
      addTearDown(visible.dispose);
      addTearDown(progressive.dispose);

      await tester.pumpWidget(
        _controlsHarness(
          runtime: runtime,
          mode: GlassMaterialMode.liquid,
          child: SizedBox(
            width: 320,
            height: 200,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => behindTaps++,
                  child: const ColoredBox(color: AppTheme.dianaPink),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ValueListenableBuilder(
                    valueListenable: visible,
                    builder: (_, isVisible, _) => ValueListenableBuilder(
                      valueListenable: progressive,
                      builder: (_, useBlur, _) => AppScrollEdge(
                        side: AppScrollEdgeSide.top,
                        extent: 80,
                        visible: isVisible,
                        progressiveBlur: useBlur,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Wave 1 default: zero ProgressiveBlur / BackdropFilter even when liquid.
      expect(find.byType(ProgressiveBlur), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);

      // Taps pass straight through AppScrollEdge to content underneath.
      await tester.tapAt(
        tester.getTopLeft(find.byType(AppScrollEdge)) + const Offset(40, 20),
      );
      await tester.pump();
      expect(behindTaps, 1);

      // Opt-in progressive blur mounts ProgressiveBlur while visible and still passes taps through.
      progressive.value = true;
      await tester.pumpAndSettle();
      expect(find.byType(ProgressiveBlur), findsOneWidget);
      await tester.tapAt(
        tester.getTopLeft(find.byType(AppScrollEdge)) + const Offset(40, 20),
      );
      await tester.pump();
      expect(behindTaps, 2);

      // Hiding drops ProgressiveBlur to zero once settled.
      visible.value = false;
      await tester.pumpAndSettle();
      expect(find.byType(ProgressiveBlur), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
    },
  );

  testWidgets(
    'Wave 1.9 defaults enable new chrome and AppPageBar separates icon slots from custom labeled pills',
    (tester) async {
      expect(AppPageBar.useFloatingGlassBar, isTrue);
      expect(AppToastHost.useGlassCapsule, isTrue);
      expect(AppDialog.useAdaptiveConfirmSheet, isTrue);
      expect(AppMenu.useMorphingGlass, isTrue);
      expect(useInsetGlassSheet, isTrue);

      final runtime = GlassRuntime(
        shaderFiltersSupported: true,
        load: (_) async {},
      );
      addTearDown(runtime.dispose);
      await runtime.prepare();

      var menuTapped = 0;
      var studioTapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          builder: (_, child) => AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            transparencyOverride: SystemTransparency.allowed,
            child: child!,
          ),
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppPageBar.root(
              title: const Text('测试页'),
              actions: [
                AppButton.icon(
                  tooltip: '搜索',
                  icon: const Icon(AppIcons.search),
                  onPressed: () {},
                ),
                const _TestBellButton(),
                AppMenu(
                  key: const ValueKey('bar-menu'),
                  tooltip: '更多操作',
                  icon: AppIcons.more,
                  items: [
                    AppMenuItem(
                      label: '重命名',
                      icon: AppIcons.edit,
                      onSelected: () => menuTapped++,
                    ),
                  ],
                ),
                const AppBarIconSlot(
                  key: ValueKey('explicit-slot'),
                  child: _TestExplicitIcon(),
                ),
                _TestStudioButton(onPressed: () => studioTapped++),
                const _TestEmptyShortcuts(),
              ],
            ),
            body: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Icon actions (AppButton.icon, *BellButton, default-icon AppMenu,
      // AppBarIconSlot) are grouped into ONE AppGlassGroup capsule; custom
      // labeled button stays outside as its own standalone floating glass pill.
      final group = find.byType(AppGlassGroup);
      expect(group, findsOneWidget);
      expect(tester.getSize(group).height, AppPageBar.floatingGroupHeight);
      expect(
        find.descendant(of: group, matching: find.byType(AppGlassSurface)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.byType(AdaptiveGlass)),
        findsOneWidget,
      );

      for (final tip in ['搜索', '应用内更新', '更多操作', '自定义图标']) {
        final item = find.descendant(of: group, matching: find.byTooltip(tip));
        expect(item, findsOneWidget, reason: 'Expected $tip inside AppGlassGroup');
        expect(tester.getSize(item), const Size(36, 36), reason: tip);
        final iconElement = find
            .descendant(of: item, matching: find.byType(Icon))
            .evaluate()
            .first;
        expect(
          IconTheme.of(iconElement).color,
          AppGlassSurface.foregroundColor(Brightness.dark),
          reason: '$tip icon uses glass foreground color',
        );
      }

      // Labeled custom widget renders outside AppGlassGroup as standalone glass pill.
      final studio = find.byType(_TestStudioButton);
      expect(studio, findsOneWidget);
      expect(
        find.descendant(of: group, matching: studio),
        findsNothing,
      );
      expect(
        find.descendant(of: studio, matching: find.byType(AppGlassButton)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: studio, matching: find.byType(AppGlassSurface)),
        findsOneWidget,
      );

      // Empty custom widget contributes zero size and zero glass surfaces.
      final emptyShortcuts = find.byType(_TestEmptyShortcuts);
      expect(tester.getSize(emptyShortcuts), Size.zero);
      expect(
        find.descendant(
          of: emptyShortcuts,
          matching: find.byType(AppGlassSurface),
        ),
        findsNothing,
      );

      // Interactive callbacks work cleanly for both standalone pill and grouped AppMenu.
      await tester.tap(find.text('录音棚'));
      await tester.pumpAndSettle();
      expect(studioTapped, 1);

      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      expect(find.byType(AppMenuSurface), findsOneWidget);
      await tester.tap(find.text('重命名'));
      await tester.pumpAndSettle();
      expect(menuTapped, 1);
      expect(tester.takeException(), isNull);
    },
  );
}

class _TestBellButton extends StatelessWidget {
  const _TestBellButton();

  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: '应用内更新',
    onPressed: () {},
    icon: const Icon(AppIcons.updates),
  );
}

class _TestExplicitIcon extends StatelessWidget {
  const _TestExplicitIcon();

  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: '自定义图标',
    onPressed: () {},
    icon: const Icon(AppIcons.bookmark),
  );
}

class _TestStudioButton extends StatelessWidget {
  const _TestStudioButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppButton.withIcon(
    onPressed: onPressed,
    icon: const Icon(AppIcons.externalLink),
    label: const Text('录音棚'),
  );
}

class _TestEmptyShortcuts extends StatelessWidget {
  const _TestEmptyShortcuts();

  @override
  Widget build(BuildContext context) => const Row(mainAxisSize: MainAxisSize.min);
}
