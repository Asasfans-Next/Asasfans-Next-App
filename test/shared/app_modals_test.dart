import 'dart:async';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_dialog.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';
import 'package:asasfans_next/shared/widgets/app_panel.dart';
import 'package:asasfans_next/shared/widgets/app_toast.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppMenu & showAppContextMenu', () {
    for (final morphingGlass in [false, true]) {
      testWidgets(
        'runs callback after menu closes and survives immediate trigger unmount '
        '(morphingGlass: $morphingGlass)',
        (tester) async {
          var showTrigger = true;
          var latestOpenState = false;
          bool? canPopDuringCallback;
          var callbackCount = 0;

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  body: showTrigger
                      ? Center(
                          child: AppMenu(
                            morphingGlass: morphingGlass,
                            items: [
                              AppMenuItem(
                                label: '移出该行',
                                icon: AppIcons.delete,
                                destructive: true,
                                onSelected: () {
                                  callbackCount++;
                                  canPopDuringCallback = Navigator.of(
                                    context,
                                    rootNavigator: true,
                                  ).canPop();
                                  setState(() => showTrigger = false);
                                },
                              ),
                            ],
                            builder: (context, toggle, isOpen) {
                              latestOpenState = isOpen;
                              return ElevatedButton(
                                onPressed: toggle,
                                child: const Text('更多操作'),
                              );
                            },
                          ),
                        )
                      : const Center(child: Text('已移出')),
                ),
              ),
            ),
          );

          await tester.tap(find.text('更多操作'));
          await tester.pumpAndSettle();
          expect(latestOpenState, isTrue);
          expect(find.text('移出该行'), findsOneWidget);

          await tester.tap(find.text('移出该行'));
          await tester.pumpAndSettle();

          expect(callbackCount, 1);
          expect(canPopDuringCallback, isFalse);
          expect(find.text('已移出'), findsOneWidget);
          expect(find.text('更多操作'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'open AppMenu action still executes if trigger row unmounts while menu is open',
      (tester) async {
        late StateSetter outerSetState;
        var showRow = true;
        var executed = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: StatefulBuilder(
              builder: (context, setState) {
                outerSetState = setState;
                return Scaffold(
                  body: showRow
                      ? AppMenu(
                          tooltip: '歌曲操作',
                          morphingGlass: true,
                          items: [
                            AppMenuItem(
                              label: '下一首播放',
                              icon: AppIcons.playNext,
                              onSelected: () => executed = true,
                            ),
                          ],
                        )
                      : const Text('列表已刷新'),
                );
              },
            ),
          ),
        );

        await tester.tap(find.byTooltip('歌曲操作'));
        await tester.pumpAndSettle();
        expect(find.text('下一首播放'), findsOneWidget);

        // Unmount the trigger row while the menu remains open.
        outerSetState(() => showRow = false);
        await tester.pump();
        expect(find.text('列表已刷新'), findsOneWidget);
        expect(find.text('下一首播放'), findsOneWidget);

        await tester.tap(find.text('下一首播放'));
        await tester.pumpAndSettle();

        expect(executed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'showAppContextMenu renders selected check, divider, error tone, and '
      'closes before unmounting callback',
      (tester) async {
        final runtime = GlassRuntime(
          shaderFiltersSupported: false,
          load: (_) async {},
        );
        addTearDown(runtime.dispose);
        var showCaller = true;
        var chosen = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => AppGlassScope(
              runtime: runtime,
              mode: GlassMaterialMode.clear,
              child: child!,
            ),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: showCaller
                    ? Center(
                        child: GestureDetector(
                          onTapUp: (details) {
                            unawaited(
                              showAppContextMenu(
                                context,
                                position: details.globalPosition,
                                morphingGlass: true,
                                items: [
                                  const AppMenuItem(
                                    label: '2026 年',
                                    selected: true,
                                  ),
                                  const AppMenuDivider(),
                                  AppMenuItem(
                                    label: '删除记录',
                                    icon: AppIcons.delete,
                                    destructive: true,
                                    onSelected: () {
                                      chosen = true;
                                      setState(() => showCaller = false);
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                          child: const Text('右键目标'),
                        ),
                      )
                    : const Text('目标已卸载'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('右键目标'));
        await tester.pumpAndSettle();

        // Solid fallback allocates zero BackdropFilter widgets.
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byIcon(AppIcons.check), findsOneWidget);
        expect(find.byType(Divider), findsOneWidget);

        final deleteText = tester.widget<Text>(find.text('删除记录'));
        expect(deleteText.style?.color, AppTheme.light.colorScheme.error);

        await tester.tap(find.text('删除记录'));
        await tester.pumpAndSettle();

        expect(chosen, isTrue);
        expect(find.text('目标已卸载'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AppToastHost & showAppToast', () {
    tearDown(() {
      AppTokens.bottomChromeObstruction.value = 0;
    });

    testWidgets(
      'replaces active toast, exposes liveRegion semantics, and clears '
      'bottomChromeObstruction',
      (tester) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final semanticsHandle = tester.ensureSemantics();
        try {
          AppTokens.bottomChromeObstruction.value = 112;
          var undoTapped = false;

          late BuildContext bodyContext;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              builder: (context, child) => AppToastHost(
                glassCapsule: true,
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    bodyContext = context;
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          );

          showAppToast(bodyContext, '已加入稍后看');
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.text('已加入稍后看'), findsOneWidget);

          final liveSemantics = tester.getSemantics(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.liveRegion == true,
            ),
          );
          expect(liveSemantics.flagsCollection.isLiveRegion, isTrue);
          expect(liveSemantics.label, contains('已加入稍后看'));

          final toastBottom = tester.getBottomRight(find.text('已加入稍后看')).dy;
          expect(toastBottom, lessThanOrEqualTo(844 - 112));

          // New toast immediately replaces the previous one and resets timer to 5s.
          showAppToast(
            bodyContext,
            '已移除歌曲',
            actionLabel: '撤销',
            onAction: () => undoTapped = true,
          );
          await tester.pump();

          expect(find.text('已加入稍后看'), findsNothing);
          expect(find.text('已移除歌曲'), findsOneWidget);
          expect(find.text('撤销'), findsOneWidget);

          // Still visible at 3.5s because action toasts stay for 5s.
          await tester.pump(const Duration(milliseconds: 3500));
          expect(find.text('已移除歌曲'), findsOneWidget);

          await tester.tap(find.text('撤销'));
          await tester.pumpAndSettle();
          expect(undoTapped, isTrue);
          expect(find.text('已移除歌曲'), findsNothing);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'captureAppToast delivers toast after originating widget unmounts and '
      'showAppToast falls back cleanly in bare MaterialApp',
      (tester) async {
        // 1. Bare MaterialApp fallback (no AppToastHost ancestor).
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showAppToast(context, '回退提示'),
                  child: const Text('触发'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('触发'));
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('回退提示'), findsOneWidget);

        // 2. captureAppToast survives unmounting of the child widget.
        var mountedChild = true;
        AppToastCallback? sendToast;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => AppToastHost(child: child!),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: mountedChild
                    ? Builder(
                        builder: (innerContext) => ElevatedButton(
                          onPressed: () {
                            sendToast = captureAppToast(innerContext);
                            setState(() => mountedChild = false);
                          },
                          child: const Text('开始异步任务'),
                        ),
                      )
                    : const Text('子部件已卸载'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('开始异步任务'));
        await tester.pump();
        expect(find.text('子部件已卸载'), findsOneWidget);

        sendToast!('后台下载已完成');
        await tester.pump();
        expect(find.text('后台下载已完成'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('showAppSheet', () {
    for (final insetGlass in [false, true]) {
      testWidgets(
        'keeps TextField visible above MediaQueryData(viewInsets: EdgeInsets.only(bottom: 320)) '
        '(insetGlass: $insetGlass)',
        (tester) async {
          tester.view
            ..physicalSize = const Size(390, 844)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          const fieldKey = ValueKey('sheet-input');

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: const Size(390, 844),
                  viewInsets: const EdgeInsets.only(bottom: 320),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () {
                      unawaited(
                        showAppSheet<void>(
                          context,
                          insetGlass: insetGlass,
                          detents: insetGlass
                              ? const [0.55, 0.92]
                              : const [0.80],
                          builder: (context) => Column(
                            children: [
                              const AppPanelHeader(title: '新建歌单'),
                              const Spacer(),
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: TextField(
                                  key: fieldKey,
                                  decoration: InputDecoration(
                                    hintText: '输入歌单名称',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: const Text('打开面板'),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('打开面板'));
          await tester.pumpAndSettle();

          final fieldRect = tester.getRect(find.byKey(fieldKey));
          expect(fieldRect.top, greaterThanOrEqualTo(0));
          expect(fieldRect.bottom, lessThanOrEqualTo(844 - 320));
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'mobile two-detent sheet opens at inset-8 half detent and expands to '
      'edge-to-edge solid at full detent',
      (tester) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    unawaited(
                      showAppSheet<void>(
                        context,
                        detents: const [0.50, 0.94],
                        insetGlass: true,
                        builder: (_) => const AppPanelHeader(title: '播放队列'),
                      ),
                    );
                  },
                  child: const Text('展开队列'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('展开队列'));
        await tester.pumpAndSettle();

        final halfRect = tester.getRect(find.byType(AppSheetSurface));
        expect(halfRect.left, closeTo(8.0, 0.5));
        expect(halfRect.right, closeTo(390.0 - 8.0, 0.5));
        expect(halfRect.height, closeTo(844.0 * 0.50, 16.0));

        // Drag upward to full detent.
        await tester.drag(find.byType(AppSheetSurface), const Offset(0, -360));
        await tester.pumpAndSettle();

        final fullRect = tester.getRect(find.byType(AppSheetSurface));
        expect(fullRect.left, closeTo(0.0, 0.5));
        expect(fullRect.right, closeTo(390.0, 0.5));
        expect(fullRect.bottom, closeTo(844.0, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'wide viewport opens anchored popover near anchorContext',
      (tester) async {
        tester.view
          ..physicalSize = const Size(1280, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const triggerKey = ValueKey('filter-anchor');
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Builder(
                    builder: (anchorCtx) => ElevatedButton(
                      key: triggerKey,
                      onPressed: () {
                        unawaited(
                          showAppSheet<void>(
                            anchorCtx,
                            anchorContext: anchorCtx,
                            maxWidth: 400,
                            detents: const [0.55],
                            builder: (_) =>
                                const AppPanelHeader(title: '筛选条件'),
                          ),
                        );
                      },
                      child: const Text('筛选'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(triggerKey));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsNothing);
        final triggerRect = tester.getRect(find.byKey(triggerKey));
        final headerRect = tester.getRect(find.byType(AppPanelHeader));
        expect(headerRect.top, greaterThanOrEqualTo(triggerRect.bottom));
        expect(headerRect.right, closeTo(triggerRect.right, 24.0));
      },
    );
  });

  group('showAppConfirm', () {
    testWidgets(
      'returns true on confirm, false on barrier tap, and keeps cancel button '
      'when barrierDismissible is false',
      (tester) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        late BuildContext pageContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  pageContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        // 1. Mobile adaptive sheet with barrierDismissible: true omits cancel
        // button and returns false on barrier tap.
        bool? barrierResult;
        unawaited(
          showAppConfirm(
            pageContext,
            title: '清空播放历史？',
            message: '清空后无法恢复。',
            confirmLabel: '清空',
            destructive: true,
            adaptiveSheet: true,
          ).then((value) => barrierResult = value),
        );
        await tester.pumpAndSettle();

        expect(find.text('清空'), findsOneWidget);
        expect(find.text('取消'), findsNothing);

        await tester.tapAt(const Offset(24, 24));
        await tester.pumpAndSettle();
        expect(barrierResult, isFalse);

        // 2. Confirm tap returns true.
        bool? confirmResult;
        unawaited(
          showAppConfirm(
            pageContext,
            title: '删除下载？',
            confirmLabel: '删除',
            destructive: true,
            adaptiveSheet: true,
          ).then((value) => confirmResult = value),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();
        expect(confirmResult, isTrue);

        // 3. barrierDismissible: false keeps explicit cancel button, ignores
        // barrier taps, and returns false when tapping cancel.
        bool? nonDismissibleResult;
        unawaited(
          showAppConfirm(
            pageContext,
            title: '复制本机收藏到账号？',
            message: '首次登录可将设备上的收藏带入当前账号。',
            confirmLabel: '带入收藏',
            cancelLabel: '暂不带入',
            barrierDismissible: false,
            adaptiveSheet: true,
          ).then((value) => nonDismissibleResult = value),
        );
        await tester.pumpAndSettle();

        expect(find.text('暂不带入'), findsOneWidget);

        // Barrier tap does not dismiss.
        await tester.tapAt(const Offset(24, 24));
        await tester.pumpAndSettle();
        expect(nonDismissibleResult, isNull);
        expect(find.text('暂不带入'), findsOneWidget);

        await tester.tap(find.text('暂不带入'));
        await tester.pumpAndSettle();
        expect(nonDismissibleResult, isFalse);
      },
    );

    testWidgets(
      'wide viewport uses compact confirm dialog with error color on destructive',
      (tester) async {
        tester.view
          ..physicalSize = const Size(1280, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        late BuildContext pageContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  pageContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        bool? result;
        unawaited(
          showAppConfirm(
            pageContext,
            title: '删除歌单「秋日歌回」？',
            message: '歌单里的歌曲仍保留在收藏与下载中。',
            confirmLabel: '删除歌单',
            destructive: true,
            adaptiveSheet: true,
          ).then((value) => result = value),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('取消'), findsOneWidget);

        final button = tester.widget<TextButton>(
          find.ancestor(
            of: find.text('删除歌单'),
            matching: find.byType(TextButton),
          ),
        );
        final bg = button.style?.backgroundColor?.resolve(const <WidgetState>{});
        expect(bg, AppTheme.light.colorScheme.error);

        await tester.tap(find.text('删除歌单'));
        await tester.pumpAndSettle();
        expect(result, isTrue);
      },
    );
  });
}
