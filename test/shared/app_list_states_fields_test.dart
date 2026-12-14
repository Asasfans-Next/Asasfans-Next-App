import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_fields.dart';
import 'package:asasfans_next/shared/widgets/app_list.dart';
import 'package:asasfans_next/shared/widgets/app_pressable.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:asasfans_next/shared/widgets/member_tone.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSection & AppRow', () {
    testWidgets(
      'computes textStartIndent accurately, aligns section dividers, and avoids LayoutBuilder/Opacity',
      (tester) async {
        var tapped = 0;
        var disabledTapped = 0;

        const rowPlain = AppRow(title: Text('无前导图标行'));
        const rowIcon = AppRow(
          leading: Icon(AppIcons.appearance),
          title: Text('普通图标行'),
        );
        const rowBadge = AppRow(
          leading: ToneBadge(icon: AppIcons.music, member: '嘉然'),
          title: Text('徽章图标行'),
          value: Text('128 首'),
          showChevron: true,
        );
        const rowThumb = AppRow(
          leadingWidth: 68,
          leading: SizedBox(width: 68, height: 48),
          title: Text('视频缩略图行'),
          subtitle: Text('乃琳 · 2026-11-20'),
        );

        expect(rowPlain.textStartIndent, 16.0);
        expect(rowIcon.textStartIndent, 52.0);
        expect(rowBadge.textStartIndent, 60.0);
        expect(rowThumb.textStartIndent, 96.0);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AppSection(
                  header: '分组列表测试',
                  children: [
                    rowPlain,
                    rowIcon,
                    AppSwipeActions(
                      actions: [
                        AppSwipeAction(
                          label: '删除',
                          icon: AppIcons.delete,
                          destructive: true,
                          onTrigger: () {},
                        ),
                      ],
                      child: rowBadge,
                    ),
                    rowThumb,
                    AppRow(
                      leading: const Icon(AppIcons.favoriteOn),
                      title: const Text('可点击选中行'),
                      selected: true,
                      showChevron: true,
                      onTap: () => tapped++,
                    ),
                    AppRow(
                      leading: const Icon(AppIcons.block),
                      title: const Text('已禁用行'),
                      enabled: false,
                      onTap: () => disabledTapped++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // Dividers inside AppSection match each following row's textStartIndent,
        // even when wrapped in AppSwipeActions.
        final dividers = tester
            .widgetList<Divider>(
              find.descendant(
                of: find.byType(AppSection),
                matching: find.byType(Divider),
              ),
            )
            .toList();
        expect(dividers.map((d) => d.indent).toList(), [
          52.0,
          60.0,
          96.0,
          52.0,
          52.0,
        ]);

        // Minimum row height >= 52.
        for (final element in find.byType(AppRow).evaluate()) {
          final box = element.renderObject! as RenderBox;
          expect(box.size.height, greaterThanOrEqualTo(52.0));
        }

        // Performance (6.6): zero per-row LayoutBuilder and zero per-row Opacity
        // across AppRow and AppSwipeActions.
        expect(
          find.descendant(
            of: find.byType(AppSection),
            matching: find.byType(LayoutBuilder),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(AppSection),
            matching: find.byType(Opacity),
          ),
          findsNothing,
        );

        // Interactive enabled row uses AppPressable; disabled row suppresses tap.
        expect(
          find.descendant(
            of: find.byType(AppSection),
            matching: find.byType(AppPressable),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('可点击选中行'));
        await tester.pumpAndSettle();
        expect(tapped, 1);

        await tester.tap(find.text('已禁用行'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(disabledTapped, 0);
      },
    );

    testWidgets('handles narrow 320px at 2.0x text scale without overflow', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AppSection(
                    header: '窄屏大字号分组',
                    children: [
                      AppRow(
                        leading: const ToneBadge(
                          icon: AppIcons.announcement,
                          member: '贝拉',
                        ),
                        title: const Text('公告与活动通知中心'),
                        subtitle: const Text('最近更新于 2026-11-22'),
                        value: const Text('12 条未读消息'),
                        showChevron: true,
                        onTap: () {},
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AppSwipeActions', () {
    testWidgets(
      'exposes CustomSemanticsActions for screen readers without swiping',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          var archived = 0;
          var deleted = 0;

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: AppSwipeActions(
                  actions: [
                    AppSwipeAction(
                      label: '标为已处理',
                      icon: AppIcons.check,
                      onTrigger: () => archived++,
                    ),
                    AppSwipeAction(
                      label: '移出记录',
                      icon: AppIcons.delete,
                      destructive: true,
                      onTrigger: () => deleted++,
                    ),
                  ],
                  child: AppRow(
                    title: const Text('稍后看的歌回切片'),
                    onTap: () {},
                  ),
                ),
              ),
            ),
          );

          final node = tester.getSemantics(find.byType(AppSwipeActions));
          final data = node.getSemanticsData();
          final actionIds = data.customSemanticsActionIds;
          expect(actionIds, isNotNull);
          expect(actionIds!.length, 2);

          final labels = <String, int>{
            for (final id in actionIds)
              CustomSemanticsAction.getAction(id)!.label!: id,
          };
          expect(labels.keys, containsAll(['标为已处理', '移出记录']));

          node.owner!.performAction(
            node.id,
            SemanticsAction.customAction,
            labels['标为已处理'],
          );
          expect(archived, 1);
          expect(deleted, 0);

          node.owner!.performAction(
            node.id,
            SemanticsAction.customAction,
            labels['移出记录'],
          );
          expect(archived, 1);
          expect(deleted, 1);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'reveals pills on partial left swipe and fires single haptic + rightmost action on full swipe',
      (tester) async {
        final haptics = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add('${call.arguments}');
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

        var leftActionCount = 0;
        var rightmostActionCount = 0;
        var rowTapCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light.copyWith(platform: TargetPlatform.iOS),
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 300,
                child: ListView(
                  children: [
                    AppSwipeActions(
                      actions: [
                        AppSwipeAction(
                          label: '已读',
                          icon: AppIcons.markRead,
                          onTrigger: () => leftActionCount++,
                        ),
                        AppSwipeAction(
                          label: '删除',
                          icon: AppIcons.delete,
                          destructive: true,
                          onTrigger: () => rightmostActionCount++,
                        ),
                      ],
                      child: AppRow(
                        title: const Text('测试左滑行'),
                        onTap: () => rowTapCount++,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        final rowCenter = tester.getCenter(find.text('测试左滑行'));

        // 1. Partial swipe left opens the 2 action pills without triggering
        // either swipe action or the child AppRow's onTap.
        final partial = await tester.startGesture(rowCenter);
        await tester.pump();
        for (var i = 0; i < 4; i++) {
          await partial.moveBy(const Offset(-32, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await partial.up();
        await tester.pumpAndSettle();

        expect(haptics, isEmpty);
        expect(rowTapCount, 0);
        expect(leftActionCount, 0);
        expect(rightmostActionCount, 0);
        expect(find.text('已读'), findsOneWidget);
        expect(find.text('删除'), findsOneWidget);

        // Tapping the first revealed pill triggers it and closes the row.
        haptics.clear();
        await tester.tap(find.text('已读'));
        await tester.pumpAndSettle();
        expect(leftActionCount, 1);
        expect(rightmostActionCount, 0);
        expect(find.text('已读'), findsNothing);

        // 2. Full swipe past threshold fires selectionClick ONCE on crossing
        // and triggers the rightmost action on release.
        haptics.clear();
        final full = await tester.startGesture(rowCenter);
        await tester.pump();
        for (var i = 0; i < 10; i++) {
          await full.moveBy(const Offset(-32, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(haptics, ['HapticFeedbackType.selectionClick']);
        expect(rightmostActionCount, 0);

        await full.up();
        await tester.pumpAndSettle();
        expect(rightmostActionCount, 1);
        expect(leftActionCount, 1);
      },
    );

    testWidgets('settles instantly when animations are disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 800),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: SizedBox(
                width: 390,
                child: AppSwipeActions(
                  actions: [
                    AppSwipeAction(
                      label: '移出',
                      icon: AppIcons.delete,
                      destructive: true,
                      onTrigger: () {},
                    ),
                  ],
                  child: const AppRow(title: Text('关闭动画行')),
                ),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('关闭动画行')),
      );
      await gesture.moveBy(const Offset(-80, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      // Already settled open on the immediate frame with no pending animations.
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('移出'), findsOneWidget);
    });
  });

  group('AppLoading, AppEmpty & AppError', () {
    testWidgets(
      'AppLoading defaults to spinner and pauses shimmer in reduced motion / inactive scope',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: AppLoading()),
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Shimmer active when animations enabled.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    AppLoading.list(itemCount: 2),
                    AppLoading.cards(itemCount: 1),
                    AppLoading.masonry(itemCount: 2),
                    AppLoading.section(height: 96),
                    AppLoading.box(height: 24),
                    AppLoading.inline(),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        final animatedDecorations = tester
            .widgetList<DecoratedBox>(find.byType(DecoratedBox))
            .map((b) => b.decoration)
            .whereType<ShapeDecoration>()
            .where((d) => d.gradient != null);
        expect(animatedDecorations, isNotEmpty);

        // Reduced motion renders static tone (zero shimmer gradients) and
        // allows pumpAndSettle to finish immediately.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Scaffold(body: AppLoading.list(itemCount: 3)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final staticDecorations = tester
            .widgetList<DecoratedBox>(find.byType(DecoratedBox))
            .map((b) => b.decoration)
            .whereType<ShapeDecoration>()
            .where((d) => d.gradient != null);
        expect(staticDecorations, isEmpty);

        // Inactive AppGlassScope also pauses shimmer.
        final runtime = GlassRuntime(
          shaderFiltersSupported: false,
          load: (_) async {},
        );
        addTearDown(runtime.dispose);
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (_, child) => AppGlassScope(
              runtime: runtime,
              mode: GlassMaterialMode.clear,
              child: child!,
            ),
            home: const Scaffold(body: AppLoading.section()),
          ),
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pumpAndSettle();
        final inactiveGradients = tester
            .widgetList<DecoratedBox>(find.byType(DecoratedBox))
            .map((b) => b.decoration)
            .whereType<ShapeDecoration>()
            .where((d) => d.gradient != null);
        expect(inactiveGradients, isEmpty);
      },
    );

    testWidgets(
      'AppLoading delays page-level placeholders, preserves layout, honors disableAnimations, and shows inline immediately',
      (tester) async {
        double loadingOpacity() => tester
            .widget<FadeTransition>(
              find.descendant(
                of: find.byType(AppLoading),
                matching: find.byType(FadeTransition),
              ),
            )
            .opacity
            .value;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: AppLoading.list(itemCount: 3)),
          ),
        );
        final initialSize = tester.getSize(find.byType(AppLoading));
        expect(initialSize.height, greaterThan(0));

        // Still transparent at 100 ms while preserving the layout box.
        await tester.pump(const Duration(milliseconds: 100));
        expect(loadingOpacity(), 0.0);
        expect(tester.getSize(find.byType(AppLoading)), initialSize);

        // Crosses the 200 ms delay and finishes fading in by 500 ms.
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 300));
        expect(loadingOpacity(), 1.0);
        expect(tester.getSize(find.byType(AppLoading)), initialSize);

        // With system animations disabled, stays hidden before the delay and
        // becomes opaque immediately at AppTokens.loadingDelay without fading.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Scaffold(body: AppLoading.list(itemCount: 3)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(loadingOpacity(), 0.0);
        await tester.pump(
          AppTokens.loadingDelay - const Duration(milliseconds: 100),
        );
        expect(loadingOpacity(), 1.0);
        expect(tester.binding.hasScheduledFrame, isFalse);

        // Default spinner also delays, and disposing early cancels its timer;
        // inline shows immediately without a delayed fade wrapper.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: AppLoading()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(loadingOpacity(), 0.0);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: AppLoading.inline()),
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppLoading),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'AppEmpty and AppError render concise single-sentence states and honor retry cooldown',
      (tester) async {
        var cleared = 0;
        var retried = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: AppEmpty.filtered(
                      noun: '歌单',
                      filtered: true,
                      onClear: () => cleared++,
                      onRefresh: () {},
                    ),
                  ),
                  Expanded(
                    child: AppError(
                      message: '网络请求失败',
                      failure: ApiFailure(
                        ApiFailureKind.rateLimited,
                        retryAt: DateTime.now().add(
                          const Duration(milliseconds: 250),
                        ),
                      ),
                      onRetry: () => retried++,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('没有符合条件的歌单'), findsOneWidget);
        expect(find.text('清除条件'), findsOneWidget);
        await tester.tap(find.text('清除条件'));
        expect(cleared, 1);

        // Cooldown active -> button disabled with '稍后重试'.
        expect(find.text('稍后重试'), findsOneWidget);
        await tester.tap(find.text('稍后重试'), warnIfMissed: false);
        expect(retried, 0);

        // Advance both wall-clock time and fake-async timer past cooldown.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 280)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('重试'), findsOneWidget);
        await tester.tap(find.text('重试'));
        expect(retried, 1);
      },
    );
  });

  group('AppSearchField', () {
    testWidgets(
      'supports both declarative value and external controller with clear button',
      (tester) async {
        final submitted = <String>[];
        final changed = <String>[];
        var value = '嘉然';

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      AppSearchField(
                        value: value,
                        hintText: '搜索歌名',
                        onChanged: changed.add,
                        onSubmitted: (next) {
                          submitted.add(next);
                          setState(() => value = next);
                        },
                      ),
                      TextButton(
                        onPressed: () => setState(() => value = '乃琳'),
                        child: const Text('外部更新'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Initial non-empty value shows clear button.
        expect(find.byTooltip('清除搜索'), findsOneWidget);

        // Declarative external update syncs text.
        await tester.tap(find.text('外部更新'));
        await tester.pump();
        expect(find.text('乃琳'), findsOneWidget);

        // Tapping clear empties field, hides clear button, and submits ''.
        await tester.tap(find.byTooltip('清除搜索'));
        await tester.pump();
        expect(find.byTooltip('清除搜索'), findsNothing);
        expect(changed.last, '');
        expect(submitted.last, '');

        // External controller mode.
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var cleared = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(highContrast: true),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppSearchField(
                    controller: controller,
                    hintText: '搜索全部内容',
                    onClear: () => cleared++,
                    onSubmitted: submitted.add,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byTooltip('清除搜索'), findsNothing);
        // Programmatic controller mutation updates suffix button automatically.
        controller.text = '红色高跟鞋';
        await tester.pump();
        expect(find.byTooltip('清除搜索'), findsOneWidget);

        await tester.tap(find.byTooltip('清除搜索'));
        await tester.pump();
        expect(controller.text, isEmpty);
        expect(cleared, 1);
        expect(find.byTooltip('清除搜索'), findsNothing);
      },
    );
  });
}
