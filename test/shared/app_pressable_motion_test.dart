import 'dart:async';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_dialog.dart';
import 'package:asasfans_next/shared/widgets/app_haptics.dart';
import 'package:asasfans_next/shared/widgets/app_motion.dart';
import 'package:asasfans_next/shared/widgets/app_pressable.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSprings', () {
    testWidgets('inherits current velocity when interrupted mid-flight', (
      tester,
    ) async {
      late AnimationController controller;
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox();
            },
          ),
        ),
      );

      controller = AnimationController.unbounded(vsync: tester);
      addTearDown(controller.dispose);

      unawaited(
        controller.springTo(capturedContext, 1.0, spring: AppSprings.snappy),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      final midValue = controller.value;
      final midVelocity = controller.velocity;
      expect(midValue, greaterThan(0.1));
      expect(midValue, lessThan(1.0));
      expect(midVelocity, greaterThan(0.5));

      // Interrupt back to 0.0 without passing explicit velocity: the new
      // simulation must inherit the positive upward velocity instead of
      // snapping velocity to zero.
      unawaited(
        controller.springTo(capturedContext, 0.0, spring: AppSprings.snappy),
      );
      expect(controller.velocity, closeTo(midVelocity, 0.001));

      // Because upward velocity was inherited, 4ms into the new ticker the
      // position briefly continues slightly above midValue before reversing.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 4));
      expect(controller.value, greaterThan(midValue));

      await tester.pumpAndSettle();
      expect(controller.value, closeTo(0.0, 0.001));
    });

    testWidgets(
      'jumps immediately when animations are disabled via MediaQuery or AppGlassScope',
      (tester) async {
        late BuildContext disabledMqContext;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Builder(
                builder: (context) {
                  disabledMqContext = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

        final controller = AnimationController.unbounded(vsync: tester);
        addTearDown(controller.dispose);

        unawaited(
          controller.springTo(disabledMqContext, 1.0, spring: AppSprings.bouncy),
        );
        expect(controller.isAnimating, isFalse);
        expect(controller.value, 1.0);

        // Also check AppGlassScope inactive lifecycle (canAnimate == false).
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

        late BuildContext scopeContext;
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => AppGlassScope(
              runtime: runtime,
              mode: GlassMaterialMode.clear,
              child: child!,
            ),
            home: Builder(
              builder: (context) {
                scopeContext = context;
                return const SizedBox();
              },
            ),
          ),
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(AppGlassScope.of(scopeContext).canAnimate, isFalse);

        unawaited(
          controller.springTo(scopeContext, 0.25, spring: AppSprings.smooth),
        );
        expect(controller.isAnimating, isFalse);
        expect(controller.value, 0.25);
      },
    );
  });

  group('AppHaptics', () {
    testWidgets('fires HapticFeedback only on Android and iOS', (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add('${call.arguments}');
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

      Future<BuildContext> pumpFor(TargetPlatform platform) async {
        late BuildContext captured;
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: ThemeData(platform: platform),
            home: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox();
              },
            ),
          ),
        );
        return captured;
      }

      for (final mobile in [TargetPlatform.android, TargetPlatform.iOS]) {
        calls.clear();
        final ctx = await pumpFor(mobile);
        expect(AppHaptics.isSupported(ctx), isTrue);
        await AppHaptics.selection(ctx);
        await AppHaptics.light(ctx);
        await AppHaptics.medium(ctx);
        await AppHaptics.success(ctx);
        await AppHaptics.warning(ctx);
        expect(calls, [
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.successNotification',
          'HapticFeedbackType.warningNotification',
        ]);
      }

      for (final desktop in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      ]) {
        calls.clear();
        final ctx = await pumpFor(desktop);
        expect(AppHaptics.isSupported(ctx), isFalse);
        await AppHaptics.selection(ctx);
        await AppHaptics.light(ctx);
        await AppHaptics.medium(ctx);
        await AppHaptics.success(ctx);
        await AppHaptics.warning(ctx);
        expect(calls, isEmpty);
      }

      // Also verify defaultTargetPlatform fallback when context is omitted.
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      calls.clear();
      expect(AppHaptics.isSupported(), isFalse);
      await AppHaptics.selection();
      expect(calls, isEmpty);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(AppHaptics.isSupported(), isTrue);
      await AppHaptics.selection();
      expect(calls, ['HapticFeedbackType.selectionClick']);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('AppPressable', () {
    testWidgets(
      'handles tap, longPressAt, secondaryTapAt, scale-in/spring release, focus, and zero InkWell',
      (tester) async {
        var taps = 0;
        var longPresses = 0;
        Offset? longPressAt;
        var secondaryTaps = 0;
        Offset? secondaryTapAt;
        final highlights = <bool>[];
        var focused = false;
        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Center(
                child: AppPressable(
                  focusNode: focusNode,
                  onTap: () => taps++,
                  onLongPress: () => longPresses++,
                  onLongPressAt: (pos) => longPressAt = pos,
                  onSecondaryTap: () => secondaryTaps++,
                  onSecondaryTapAt: (pos) => secondaryTapAt = pos,
                  onHighlightChanged: highlights.add,
                  onFocusChange: (v) => focused = v,
                  child: const SizedBox(
                    width: 160,
                    height: 56,
                    child: Center(child: Text('可按区域')),
                  ),
                ),
              ),
            ),
          ),
        );

        // Zero Material ink splash / InkWell inside AppPressable.
        expect(
          find.descendant(
            of: find.byType(AppPressable),
            matching: find.byType(InkWell),
          ),
          findsNothing,
        );

        final center = tester.getCenter(find.byType(AppPressable));

        // Press-in scales toward 0.97 in 120ms, then springs back on release.
        final gesture = await tester.startGesture(center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final transform = tester.widget<Transform>(
          find.descendant(
            of: find.byType(AppPressable),
            matching: find.byType(Transform),
          ),
        );
        expect(transform.transform.storage[0], closeTo(0.97, 0.005));

        await gesture.up();
        await tester.pumpAndSettle();
        expect(taps, 1);
        expect(highlights, [true, false]);

        // Long-press passes global coordinates to onLongPressAt.
        final lpTarget = center + const Offset(14, -6);
        await tester.longPressAt(lpTarget);
        await tester.pumpAndSettle();
        expect(longPresses, 1);
        expect(longPressAt, lpTarget);

        // Right-click passes global coordinates to onSecondaryTapAt.
        final secTarget = center + const Offset(-18, 8);
        await tester.tapAt(secTarget, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(secondaryTaps, 1);
        expect(secondaryTapAt, secTarget);

        // Traditional keyboard focus + Enter activation.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focusNode.hasFocus, isTrue);
        expect(focused, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(taps, 2);
      },
    );

    testWidgets('honors disabled animations without mid-transition frames', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: AppPressable(
                  onTap: () {},
                  child: const SizedBox(width: 120, height: 48),
                ),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AppPressable)),
      );
      await tester.pump();
      final pressedTransform = tester.widget<Transform>(
        find.descendant(
          of: find.byType(AppPressable),
          matching: find.byType(Transform),
        ),
      );
      expect(pressedTransform.transform.storage[0], closeTo(0.97, 0.001));

      await gesture.up();
      await tester.pump();
      final releasedTransform = tester.widget<Transform>(
        find.descendant(
          of: find.byType(AppPressable),
          matching: find.byType(Transform),
        ),
      );
      expect(releasedTransform.transform.storage[0], closeTo(1.0, 0.001));
    });
  });

  group('Core controls (AppSegments, AppSwitch, AppCard)', () {
    testWidgets(
      'AppSegments supports thumb drag and AppSwitch defaults to Wave 1.9 capsule style',
      (tester) async {
        expect(AppSegments.useGlassDragThumb, isTrue);
        expect(AppSwitch.useCapsuleSwitch, isTrue);

        var segment = 0;
        var toggled = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      AppSegments<int>(
                        values: const [0, 1, 2],
                        labelOf: (v) => ['二创', '视频', '动态'][v],
                        selected: segment,
                        onChanged: (v) => setState(() => segment = v),
                      ),
                      const SizedBox(height: 24),
                      AppSwitch(
                        value: toggled,
                        label: '响度均衡',
                        onChanged: (v) => setState(() => toggled = v),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Drag AppSegments from left segment across to right segment.
        final segRect = tester.getRect(find.byType(AppSegments<int>));
        final drag = await tester.startGesture(
          Offset(segRect.left + 28, segRect.center.dy),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await drag.moveTo(Offset(segRect.right - 28, segRect.center.dy));
        await tester.pump(const Duration(milliseconds: 50));
        await drag.up();
        await tester.pumpAndSettle();
        expect(segment, 2);

        // Tap Wave 1.9 capsule AppSwitch (default without explicit capsuleStyle).
        expect(find.byType(Switch), findsNothing);
        await tester.tap(find.byType(AppSwitch));
        await tester.pumpAndSettle();
        expect(toggled, isTrue);

        // Narrow-width fallback opens AppDialog (no SimpleDialog) and returns choice.
        var narrowChoice = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 110,
                    child: AppSegments<int>(
                      values: const [0, 1, 2],
                      labelOf: (v) => ['全部内容', '精选二创', '历史动态'][v],
                      selected: narrowChoice,
                      onChanged: (v) => setState(() => narrowChoice = v),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('全部内容'));
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsOneWidget);
        expect(find.byType(SimpleDialog), findsNothing);
        await tester.tap(find.text('历史动态'));
        await tester.pumpAndSettle();
        expect(narrowChoice, 2);
      },
    );

    testWidgets(
      'AppCard.decorationOf drops border on light lifted cards and preserves borders when unlifted, dark, or highContrast',
      (tester) async {
        Future<ShapeDecoration> readDecoration({
          required Brightness brightness,
          required bool lift,
          bool highContrast = false,
        }) async {
          late Decoration captured;
          await tester.pumpWidget(
            MaterialApp(
              themeAnimationDuration: Duration.zero,
              theme: AppTheme.resolve(brightness, highContrast: highContrast),
              home: MediaQuery(
                data: MediaQueryData(highContrast: highContrast),
                child: Builder(
                  builder: (context) {
                    captured = AppCard.decorationOf(context, lift: lift);
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          );
          return captured as ShapeDecoration;
        }

        final lightLifted = await readDecoration(
          brightness: Brightness.light,
          lift: true,
        );
        expect((lightLifted.shape as OutlinedBorder).side, BorderSide.none);
        expect(lightLifted.shadows, isNotEmpty);

        final lightFlat = await readDecoration(
          brightness: Brightness.light,
          lift: false,
        );
        expect(
          (lightFlat.shape as OutlinedBorder).side,
          isNot(BorderSide.none),
        );
        expect(lightFlat.shadows, isNull);

        final darkLifted = await readDecoration(
          brightness: Brightness.dark,
          lift: true,
        );
        expect(
          (darkLifted.shape as OutlinedBorder).side,
          isNot(BorderSide.none),
        );

        final lightHighContrast = await readDecoration(
          brightness: Brightness.light,
          lift: true,
          highContrast: true,
        );
        expect(
          (lightHighContrast.shape as OutlinedBorder).side.color,
          AppTheme.resolve(Brightness.light, highContrast: true)
              .colorScheme
              .outline,
        );
      },
    );
  });
}
