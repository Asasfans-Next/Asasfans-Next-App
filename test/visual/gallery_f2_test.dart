import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_motion.dart';
import 'package:asasfans_next/shared/widgets/app_pressable.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_harness.dart';

const _pressTargetKey = ValueKey('f2-pressed-target');
const _hoverTargetKey = ValueKey('f2-hovered-target');
const _dragSegmentsKey = ValueKey('f2-drag-segments');
const _pressSwitchKey = ValueKey('f2-pressed-switch');

Widget _sectionHeader(BuildContext context, String title, String badge) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;
  return Row(
    children: [
      Expanded(child: Text(title, style: text.titleLarge)),
      DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.surfaceContainerHigh,
          shape: AppShape.pill,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            badge,
            style: text.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontFeatures: AppTheme.tabular,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _buttonsSpecimenCard(BuildContext context) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;
  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('胶囊与圆钮 · 四种层级', style: text.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton.withIcon(
              primary: true,
              onPressed: () {},
              icon: const Icon(AppIcons.shuffle),
              label: const Text('随机播放'),
            ),
            AppButton(
              selected: true,
              onPressed: () {},
              child: const Text('已选标签'),
            ),
            AppButton(
              tonal: true,
              onPressed: () {},
              child: const Text('次要操作'),
            ),
            AppButton(
              onPressed: () {},
              child: const Text('无底文字'),
            ),
            const AppButton(
              tonal: true,
              onPressed: null,
              child: Text('禁用状态'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton.icon(
              tooltip: '搜索',
              filled: true,
              onPressed: () {},
              icon: const Icon(AppIcons.search),
            ),
            AppButton.icon(
              tooltip: '筛选',
              selected: true,
              onPressed: () {},
              icon: const Icon(AppIcons.filter),
            ),
            AppButton.icon(
              tooltip: '更多操作',
              tonal: true,
              onPressed: () {},
              icon: const Icon(AppIcons.more),
            ),
            AppChoice(
              label: const Text('嘉然'),
              selected: true,
              onSelected: (_) {},
              avatar: DecoratedBox(
                decoration: const ShapeDecoration(
                  color: AppTheme.dianaPink,
                  shape: CircleBorder(),
                ),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: Text(
                      '然',
                      style: text.labelSmall?.copyWith(color: AppTheme.ink),
                    ),
                  ),
                ),
              ),
            ),
            AppChoice(
              label: const Text('乃琳'),
              selected: false,
              onSelected: (_) {},
            ),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.surfaceContainerHigh,
                shape: AppShape.pill,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Text(
                  '无墨水波纹 · 按下 0.97',
                  style: text.labelSmall?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _pressableStatesCard(BuildContext context, FocusNode focusedNode) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;

  Widget tile({
    Key? pressableKey,
    FocusNode? focusNode,
    required String stateTitle,
    required String spec,
    required IconData icon,
    required Color tone,
  }) {
    return AppPressable(
      key: pressableKey,
      focusNode: focusNode,
      radius: 14,
      onTap: () {},
      onLongPressAt: (_) {},
      onSecondaryTapAt: (_) {},
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.surfaceContainerHigh.withValues(alpha: .55),
          shape: AppShape.border(
            14,
            side: BorderSide(color: colors.outlineVariant),
            continuous: true,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: tone.withValues(alpha: .18),
                  shape: AppShape.border(10, continuous: true),
                ),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(icon, size: 18, color: tone),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stateTitle, style: text.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      spec,
                      style: text.bodySmall?.copyWith(
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                AppIcons.disclosure,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AppPressable 四种真实状态', style: text.titleMedium),
        const SizedBox(height: 12),
        tile(
          stateTitle: '静止态',
          spec: 'scale 1.00 · 0 遮罩层',
          icon: AppIcons.music,
          tone: AppTheme.memberColors['嘉然']!,
        ),
        const SizedBox(height: 10),
        tile(
          pressableKey: _pressTargetKey,
          stateTitle: '按压态（实时指针按住）',
          spec: 'scale 0.97 · 120ms 压暗 · 松手 snappy 回弹',
          icon: AppIcons.favoriteOn,
          tone: AppTheme.deepRose,
        ),
        const SizedBox(height: 10),
        tile(
          pressableKey: _hoverTargetKey,
          stateTitle: '桌面悬停态（指针移入）',
          spec: '悬停底板 · 无波纹',
          icon: AppIcons.calendar,
          tone: AppTheme.memberColors['乃琳']!,
        ),
        const SizedBox(height: 10),
        tile(
          focusNode: focusedNode,
          stateTitle: '键盘聚焦态（Tab 传统焦点）',
          spec: '2px 主色焦点环 · Enter / Space 激活',
          icon: AppIcons.bookmark,
          tone: AppTheme.memberColors['贝拉']!,
        ),
      ],
    ),
  );
}

Widget _segmentsComparisonCard(BuildContext context, {required bool includeDrag}) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AppSegments · 现值 vs 1.9 跟手玻璃滑块', style: text.titleMedium),
        const SizedBox(height: 12),
        Text('Wave 1 现值（静止实色抬起滑块）', style: text.labelMedium),
        const SizedBox(height: 6),
        AppSegments<int>(
          values: const [0, 1, 2, 3],
          labelOf: (i) => const ['二创', '视频', '动态', '小说'][i],
          selected: 1,
          onChanged: (_) {},
        ),
        const SizedBox(height: 14),
        Text('Wave 1.9 静止态（内容卡内 0 玻璃常驻）', style: text.labelMedium),
        const SizedBox(height: 6),
        AppSegments<int>(
          values: const [0, 1, 2],
          labelOf: (i) => const ['最新', '最热', '随机'][i],
          selected: 0,
          glassDragThumb: true,
          onChanged: (_) {},
        ),
        if (includeDrag) ...[
          const SizedBox(height: 14),
          Text('Wave 1.9 按住拖动中（滑块放大并转为折射玻璃）', style: text.labelMedium),
          const SizedBox(height: 6),
          // Colorful strip behind the track so Impeller glass refraction on the
          // live-dragged thumb is clearly visible in screenshots.
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.dianaPink.withValues(alpha: .30),
                    AppTheme.memberColors['乃琳']!.withValues(alpha: .26),
                    colors.tertiary.withValues(alpha: .28),
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: AppSegments<int>(
                  key: _dragSegmentsKey,
                  values: const [0, 1, 2, 3],
                  labelOf: (i) => const ['全部', '直播', '歌回', '活动'][i],
                  selected: 0,
                  glassDragThumb: true,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

Widget _switchesComparisonCard(BuildContext context) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;

  Widget row({
    required String label,
    required String sub,
    required Widget trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: text.bodySmall?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AppSwitch · 现值 M3 vs 1.9 宽胶囊滑块', style: text.titleMedium),
        const SizedBox(height: 8),
        row(
          label: '现值开关（关 / 开）',
          sub: 'Wave 1 保持 Material Switch 外观',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSwitch(value: false, label: '现值关', onChanged: (_) {}),
              const SizedBox(width: 8),
              AppSwitch(value: true, label: '现值开', onChanged: (_) {}),
            ],
          ),
        ),
        Divider(height: 12, color: colors.outlineVariant),
        row(
          label: '1.9 宽胶囊开关（关 / 开）',
          sub: '轨道 56×28 · 拇指 34×24 · snappy 弹簧',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSwitch(
                value: false,
                label: '胶囊关',
                capsuleStyle: true,
                onChanged: (_) {},
              ),
              const SizedBox(width: 8),
              AppSwitch(
                value: true,
                label: '胶囊开',
                capsuleStyle: true,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
        Divider(height: 12, color: colors.outlineVariant),
        row(
          label: '1.9 按住拉伸态 / 禁用态',
          sub: '按住拇指展宽至 38×24 · 支持横向拨动',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSwitch(
                key: _pressSwitchKey,
                value: true,
                label: '按住态',
                capsuleStyle: true,
                onChanged: (_) {},
              ),
              const SizedBox(width: 8),
              const AppSwitch(
                value: true,
                label: '禁用态',
                capsuleStyle: true,
                onChanged: null,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SpringCurvesCard extends StatelessWidget {
  const _SpringCurvesCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('AppSprings 响应曲线与中途打断继承速度', style: text.titleMedium),
              ),
              Text(
                '0.0s – 0.8s',
                style: text.labelSmall?.copyWith(
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 132,
            width: double.infinity,
            child: CustomPaint(painter: _SpringPlotPainter(colors: colors)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _legendDot(context, colors.primary, 'smooth (0.5s, 0.0)'),
              _legendDot(
                context,
                AppTheme.memberColors['乃琳']!,
                'snappy (0.4s, 0.15)',
              ),
              _legendDot(
                context,
                AppTheme.memberColors['A-SOUL']!,
                'bouncy (0.5s, 0.30)',
              ),
              _legendDot(
                context,
                colors.tertiary,
                '0.12s 打断回退（继承正速度）',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(color: color, shape: const CircleBorder()),
          child: const SizedBox(width: 10, height: 10),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(fontFeatures: AppTheme.tabular),
        ),
      ],
    );
  }
}

class _SpringPlotPainter extends CustomPainter {
  const _SpringPlotPainter({required this.colors});

  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = colors.surfaceContainerHigh.withValues(alpha: .5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );

    const padX = 14.0;
    const topY = 26.0;
    final bottomY = size.height - 16.0;
    final spanY = bottomY - topY;
    final spanX = size.width - padX * 2;

    double yFor(double v) => bottomY - v * spanY;
    double xFor(double t) => padX + (t / 0.8) * spanX;

    // Reference target lines at 0.0 and 1.0.
    final guide = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    canvas.drawLine(Offset(padX, yFor(0)), Offset(size.width - padX, yFor(0)), guide);
    canvas.drawLine(Offset(padX, yFor(1)), Offset(size.width - padX, yFor(1)), guide);

    void drawSimulation(Simulation sim, Color color) {
      final path = Path();
      const steps = 120;
      for (var i = 0; i <= steps; i++) {
        final t = 0.8 * i / steps;
        final pt = Offset(xFor(t), yFor(sim.x(t)));
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    drawSimulation(
      SpringSimulation(AppSprings.smooth, 0, 1, 0),
      colors.primary,
    );
    drawSimulation(
      SpringSimulation(AppSprings.snappy, 0, 1, 0),
      AppTheme.memberColors['乃琳']!,
    );
    drawSimulation(
      SpringSimulation(AppSprings.bouncy, 0, 1, 0),
      AppTheme.memberColors['A-SOUL']!,
    );

    // Interrupted trajectory: starts toward 1.0, reverses to 0.0 at t=0.12s
    // inheriting instantaneous dx(0.12).
    const interruptAt = 0.12;
    final firstLeg = SpringSimulation(AppSprings.snappy, 0, 1, 0);
    final secondLeg = SpringSimulation(
      AppSprings.snappy,
      firstLeg.x(interruptAt),
      0,
      firstLeg.dx(interruptAt),
    );
    final interrupted = Path();
    const steps = 120;
    for (var i = 0; i <= steps; i++) {
      final t = 0.8 * i / steps;
      final v = t <= interruptAt
          ? firstLeg.x(t)
          : secondLeg.x(t - interruptAt);
      final pt = Offset(xFor(t), yFor(v));
      if (i == 0) {
        interrupted.moveTo(pt.dx, pt.dy);
      } else {
        interrupted.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      interrupted,
      Paint()
        ..color = colors.tertiary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(_SpringPlotPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

Widget _buildWideBody(BuildContext context, FocusNode focusedNode) {
  return SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          'F2 动效、按压反馈与基础控件画廊',
          'AppSprings · AppPressable · AppSegments · AppSwitch',
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buttonsSpecimenCard(context)),
            const SizedBox(width: 14),
            Expanded(child: _pressableStatesCard(context, focusedNode)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _segmentsComparisonCard(context, includeDrag: true),
            ),
            const SizedBox(width: 14),
            Expanded(child: _switchesComparisonCard(context)),
          ],
        ),
        const SizedBox(height: 14),
        const _SpringCurvesCard(),
      ],
    ),
  );
}

Widget _buildMobileBody(BuildContext context, FocusNode focusedNode) {
  return SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'F2 控件与按压画廊', '390 宽'),
        const SizedBox(height: 12),
        _buttonsSpecimenCard(context),
        const SizedBox(height: 12),
        _pressableStatesCard(context, focusedNode),
        const SizedBox(height: 12),
        _segmentsComparisonCard(context, includeDrag: true),
        const SizedBox(height: 12),
        _switchesComparisonCard(context),
        const SizedBox(height: 12),
        const _SpringCurvesCard(),
      ],
    ),
  );
}

Future<List<TestGesture>> _stageInteractiveStates(
  WidgetTester tester,
  FocusNode focusedNode,
) async {
  final activeGestures = <TestGesture>[];

  // Force traditional keyboard highlight mode and focus the target AppPressable.
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });
  focusedNode.requestFocus();
  await tester.pump();

  // Hover pointer over hover specimen.
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await tester.pump();
  await mouse.moveTo(tester.getCenter(find.byKey(_hoverTargetKey)));
  await tester.pump(const Duration(milliseconds: 140));

  // Hold press on AppPressable press specimen (0.97 scale + subtle dim).
  final pressGesture = await tester.startGesture(
    tester.getCenter(find.byKey(_pressTargetKey)),
  );
  activeGestures.add(pressGesture);

  // Hold press on Wave 1.9 capsule AppSwitch (widens thumb to 38x24).
  final switchGesture = await tester.startGesture(
    tester.getCenter(find.byKey(_pressSwitchKey)),
  );
  activeGestures.add(switchGesture);

  // Start horizontal drag on Wave 1.9 AppSegments so the enlarged glass thumb
  // sits mid-track between segment 1 and segment 2.
  final segRect = tester.getRect(find.byKey(_dragSegmentsKey));
  final dragGesture = await tester.startGesture(
    Offset(segRect.left + 36, segRect.center.dy),
  );
  activeGestures.add(dragGesture);
  await tester.pump(const Duration(milliseconds: 40));
  await dragGesture.moveTo(
    Offset(segRect.left + segRect.width * 0.44, segRect.center.dy),
  );
  await tester.pump(const Duration(milliseconds: 140));

  return activeGestures;
}

void main() {
  setUpAll(Visual.setUp);

  const wideView = VisualView('1280', Size(1280, 1000), pixelRatio: 2);
  const mobileView = VisualView('390', Size(390, 1620), pixelRatio: 2);

  Future<void> pumpGallery(
    WidgetTester tester,
    VisualView view, {
    required bool mobile,
  }) async {
    view.apply(tester);
    final runtime = GlassRuntime.device();
    addTearDown(runtime.dispose);
    final focusedNode = FocusNode();
    addTearDown(focusedNode.dispose);

    final theme = AppTheme.resolve(view.brightness, d4Typography: true);
    await tester.pumpWidget(
      visualRoot(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: theme,
          themeMode: view.brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          builder: (context, child) => AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            detail: GlassDetail.full,
            transparencyOverride: SystemTransparency.allowed,
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => mobile
                  ? _buildMobileBody(context, focusedNode)
                  : _buildWideBody(context, focusedNode),
            ),
          ),
        ),
      ),
    );

    // Let Impeller shaders preload when running under visual_capture.sh.
    for (var i = 0; i < 12; i++) {
      await settleVisual(tester, rounds: 1);
      final tier = AppGlassScope.of(
        tester.element(find.byType(Scaffold)),
      ).tier;
      if (!ui.ImageFilter.isShaderFilterSupported ||
          tier == GlassTier.premium) {
        break;
      }
    }

    final gestures = await _stageInteractiveStates(tester, focusedNode);
    expect(tester.takeException(), isNull);

    await shoot(
      tester,
      mobile ? 'f2-mobile' : 'f2-overview',
      view,
      notes:
          'F2 AppButton variants, AppPressable normal/pressed/hovered/focused, '
          'AppSegments solid vs live-dragged glass thumb, AppSwitch M3 vs Wave 1.9 capsule',
    );

    for (final g in gestures) {
      await g.up();
    }
    await tester.pump(const Duration(milliseconds: 450));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  }

  for (final view in [wideView, wideView.dark]) {
    testVisual('f2 gallery overview ${view.name}', (tester) async {
      await pumpGallery(tester, view, mobile: false);
    });
  }

  for (final view in [mobileView, mobileView.dark]) {
    testVisual('f2 gallery mobile ${view.name}', (tester) async {
      await pumpGallery(tester, view, mobile: true);
    });
  }
}
