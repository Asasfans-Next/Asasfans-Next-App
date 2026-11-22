import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/app_scroll_edge.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'visual_harness.dart';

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

/// High-contrast colourful backdrop with member-tone bands, geometric discs,
/// and CJK text rows so refraction, frosting, deep-rose tinting, and
/// progressive edge blur are immediately legible in screenshots.
class _ColourfulBackdrop extends StatelessWidget {
  const _ColourfulBackdrop({required this.brightness, this.dense = false});

  final Brightness brightness;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final dark = brightness == Brightness.dark;
    final cardBg = dark
        ? AppTokens.contentDark.withValues(alpha: .88)
        : Colors.white.withValues(alpha: .88);
    final inkColor = dark ? AppTokens.textDark : AppTokens.textLight;
    final subColor = dark ? AppTokens.secondaryDark : AppTokens.secondaryLight;

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? const [
                        Color(0xFF3A1E30),
                        Color(0xFF1F2847),
                        Color(0xFF3A2449),
                        Color(0xFF172D2D),
                      ]
                    : const [
                        Color(0xFFF6C6D6),
                        Color(0xFFC9D6F5),
                        Color(0xFFFAD4C0),
                        Color(0xFFD9CCF3),
                      ],
              ),
            ),
          ),
          CustomPaint(painter: _BackdropBandsPainter(dark: dark)),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: dense ? 8 : 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (tag, title, meta, tone) in const [
                  ('嘉然 · 歌回切片', '星海巡航夜现场录音精选', '09-25 · 12,480 播放', Color(0xFFE799B0)),
                  ('乃琳 · 二创画集', '暮色街角与霓虹橱窗插画', '10-14 · 3,920 收藏', Color(0xFF576690)),
                  ('贝拉 · 舞台混剪', '夜空灯带下的高帧率直拍', '11-02 · 8,640 点赞', Color(0xFFDB7D74)),
                  ('心宜 & 思诺', '双人合唱特辑与幕后花絮', '11-18 · 6,150 分享', Color(0xFFC93773)),
                ])
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: cardBg,
                      shape: AppShape.border(12),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: dense ? 6 : 8,
                      ),
                      child: Row(
                        children: [
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: tone,
                              shape: AppShape.border(8),
                            ),
                            child: SizedBox(
                              width: dense ? 26 : 32,
                              height: dense ? 26 : 32,
                              child: const Icon(
                                AppIcons.fanart,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: dense ? 12 : 13,
                                    fontWeight: FontWeight.w600,
                                    color: inkColor,
                                  ),
                                ),
                                Text(
                                  '$tag · $meta',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: subColor,
                                    fontFeatures: AppTheme.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackdropBandsPainter extends CustomPainter {
  const _BackdropBandsPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = dark ? .52 : .68;
    final palette = [
      AppTheme.dianaPink.withValues(alpha: alpha),
      const Color(0xFF576690).withValues(alpha: alpha),
      const Color(0xFFFC966E).withValues(alpha: alpha),
      const Color(0xFF7252C0).withValues(alpha: alpha),
      const Color(0xFFC93773).withValues(alpha: alpha),
    ];

    for (var i = 0; i < palette.length; i++) {
      final y = size.height * (i + 0.5) / palette.length;
      final path = Path()
        ..moveTo(0, y - 26)
        ..lineTo(size.width, y - 62)
        ..lineTo(size.width, y + 8)
        ..lineTo(0, y + 44)
        ..close();
      canvas.drawPath(path, Paint()..color = palette[i]);
    }

    canvas.drawCircle(
      Offset(size.width * .22, size.height * .26),
      size.shortestSide * .22,
      Paint()..color = const Color(0xFFE799B0).withValues(alpha: dark ? .40 : .55),
    );
    canvas.drawCircle(
      Offset(size.width * .78, size.height * .72),
      size.shortestSide * .24,
      Paint()..color = const Color(0xFF576690).withValues(alpha: dark ? .45 : .50),
    );
  }

  @override
  bool shouldRepaint(covariant _BackdropBandsPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

Widget _tierScope({
  required GlassRuntime runtime,
  required GlassTier tier,
  required Brightness brightness,
  required Widget child,
}) {
  final platform = tier == GlassTier.premium
      ? TargetPlatform.iOS
      : TargetPlatform.android;
  final mode = tier == GlassTier.solid
      ? GlassMaterialMode.clear
      : GlassMaterialMode.liquid;
  final detail = tier == GlassTier.premium
      ? GlassDetail.full
      : GlassDetail.platform;
  final theme = AppTheme.resolve(brightness).copyWith(platform: platform);

  return Theme(
    data: theme,
    child: AppGlassScope(
      runtime: runtime,
      mode: mode,
      detail: detail,
      transparencyOverride: SystemTransparency.allowed,
      child: child,
    ),
  );
}

Widget _tierShowcaseColumn({
  required BuildContext context,
  required GlassRuntime runtime,
  required GlassTier tier,
  required String heading,
  required String subtitle,
  required Brightness brightness,
}) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  final useProgBlur = tier != GlassTier.solid;

  return DecoratedBox(
    decoration: ShapeDecoration(
      color: colors.surfaceContainerLow,
      shape: AppShape.border(
        AppTokens.cardRadius,
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(heading, style: text.titleMedium)),
              Text(
                subtitle,
                style: text.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _tierScope(
            runtime: runtime,
            tier: tier,
            brightness: brightness,
            child: AppShape.clip(
              14,
              SizedBox(
                height: 452,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ColourfulBackdrop(brightness: brightness),
                    // Top scroll edge + floating navigation bar controls.
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: AppScrollEdge(
                        side: AppScrollEdgeSide.top,
                        extent: 76,
                        progressiveBlur: useProgBlur,
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          AppGlassButton.icon(
                            onPressed: () {},
                            icon: const Icon(AppIcons.back),
                            tooltip: '返回',
                          ),
                          const Spacer(),
                          AppGlassGroup(
                            children: [
                              AppGlassButton.icon(
                                onPressed: () {},
                                icon: const Icon(AppIcons.search),
                                tooltip: '搜索',
                              ),
                              AppGlassButton.icon(
                                onPressed: () {},
                                icon: const Icon(AppIcons.updates),
                                tooltip: '更新',
                                selected: true,
                              ),
                              AppGlassButton.icon(
                                onPressed: () {},
                                icon: const Icon(AppIcons.refresh),
                                tooltip: '刷新',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Mid-canvas control specimen strip over vivid bands.
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                AppGlassButton.icon(
                                  onPressed: () {},
                                  icon: const Icon(AppIcons.favoriteOn),
                                  tooltip: '已收藏',
                                  selected: true,
                                ),
                                AppGlassButton(
                                  onPressed: () {},
                                  child: const Text('重置缩放'),
                                ),
                                AppGlassGroup(
                                  children: [
                                    AppGlassButton.icon(
                                      onPressed: () {},
                                      icon: const Icon(AppIcons.zoomOut),
                                      tooltip: '缩小',
                                    ),
                                    AppGlassButton.icon(
                                      onPressed: () {},
                                      icon: const Icon(AppIcons.zoomIn),
                                      tooltip: '放大',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                AppGlassButton.withIcon(
                                  onPressed: () {},
                                  icon: const Icon(AppIcons.filter),
                                  label: const Text('筛选 · 2'),
                                  selected: true,
                                ),
                                const AppGlassButton(
                                  onPressed: null,
                                  child: Text('不可用'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Bottom scroll edge + floating detail action bar with primary deep-rose CTA.
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: AppScrollEdge(
                        side: AppScrollEdgeSide.bottom,
                        extent: 84,
                        progressiveBlur: useProgBlur,
                      ),
                    ),
                    Positioned(
                      bottom: 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppGlassButton.withIcon(
                            onPressed: () {},
                            icon: const Icon(AppIcons.enlargeImage),
                            label: const Text('看原图'),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: AppGlassButton.withIcon(
                              onPressed: () {},
                              icon: const Icon(AppIcons.openOriginal),
                              label: const Text('去 B 站看原动态'),
                              primary: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _scrollEdgeSpecimen({
  required BuildContext context,
  required GlassRuntime runtime,
  required Brightness brightness,
  required String label,
  required String tag,
  required AppScrollEdgeSide side,
  required GlassTier tier,
  required bool progressiveBlur,
}) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  final isTop = side == AppScrollEdgeSide.top;

  return DecoratedBox(
    decoration: ShapeDecoration(
      color: colors.surfaceContainerLow,
      shape: AppShape.border(
        AppTokens.cardRadius,
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: text.titleSmall)),
              Text(
                tag,
                style: text.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _tierScope(
            runtime: runtime,
            tier: tier,
            brightness: brightness,
            child: AppShape.clip(
              12,
              SizedBox(
                height: 224,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ColourfulBackdrop(brightness: brightness, dense: true),
                    Positioned(
                      top: isTop ? 0 : null,
                      bottom: isTop ? null : 0,
                      left: 0,
                      right: 0,
                      child: AppScrollEdge(
                        side: side,
                        extent: 88,
                        progressiveBlur: progressiveBlur,
                      ),
                    ),
                    Positioned(
                      top: isTop ? 10 : null,
                      bottom: isTop ? null : 10,
                      left: 10,
                      right: 10,
                      child: Row(
                        children: [
                          if (isTop) ...[
                            AppGlassButton.icon(
                              onPressed: () {},
                              icon: const Icon(AppIcons.back),
                              tooltip: '返回',
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '二创详情',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium,
                              ),
                            ),
                            AppGlassGroup(
                              children: [
                                AppGlassButton.icon(
                                  onPressed: () {},
                                  icon: const Icon(AppIcons.bookmark),
                                  tooltip: '收藏',
                                ),
                                AppGlassButton.icon(
                                  onPressed: () {},
                                  icon: const Icon(AppIcons.more),
                                  tooltip: '更多',
                                ),
                              ],
                            ),
                          ] else ...[
                            Expanded(
                              child: Center(
                                child: AppGlassButton.withIcon(
                                  onPressed: () {},
                                  icon: const Icon(AppIcons.openOriginal),
                                  label: const Text('去 B 站看原动态'),
                                  primary: true,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _wideGallery(GlassRuntime runtime, Brightness brightness) {
  return Builder(
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            '1. 浮动玻璃按钮、胶囊组与深玫瑰主操作',
            '流畅实色 · 标准玻璃 · 高级玻璃',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _tierShowcaseColumn(
                  context: context,
                  runtime: runtime,
                  tier: GlassTier.solid,
                  heading: '实色退化 (Solid)',
                  subtitle: '0 BackdropFilter',
                  brightness: brightness,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _tierShowcaseColumn(
                  context: context,
                  runtime: runtime,
                  tier: GlassTier.standard,
                  heading: '标准档 (Standard)',
                  subtitle: '44 胶囊 · 36 槽',
                  brightness: brightness,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _tierShowcaseColumn(
                  context: context,
                  runtime: runtime,
                  tier: GlassTier.premium,
                  heading: '高级档 (Premium)',
                  subtitle: '折射 + 深玫瑰着色',
                  brightness: brightness,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _sectionHeader(
            context,
            '2. 滚动边缘遮罩 AppScrollEdge 对照',
            '顶部 / 底部 · 线性页面色渐变 vs 渐进模糊 + 轻薄面纱',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _scrollEdgeSpecimen(
                  context: context,
                  runtime: runtime,
                  brightness: brightness,
                  label: '顶部 · 线性渐变',
                  tag: 'Wave 1 / 实色档',
                  side: AppScrollEdgeSide.top,
                  tier: GlassTier.solid,
                  progressiveBlur: false,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _scrollEdgeSpecimen(
                  context: context,
                  runtime: runtime,
                  brightness: brightness,
                  label: '顶部 · 渐进模糊',
                  tag: 'Standard σ=14',
                  side: AppScrollEdgeSide.top,
                  tier: GlassTier.standard,
                  progressiveBlur: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _scrollEdgeSpecimen(
                  context: context,
                  runtime: runtime,
                  brightness: brightness,
                  label: '顶部 · 渐进模糊',
                  tag: 'Premium σ=18',
                  side: AppScrollEdgeSide.top,
                  tier: GlassTier.premium,
                  progressiveBlur: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _scrollEdgeSpecimen(
                  context: context,
                  runtime: runtime,
                  brightness: brightness,
                  label: '底部 · 渐进模糊',
                  tag: 'Bottom CTA',
                  side: AppScrollEdgeSide.bottom,
                  tier: GlassTier.premium,
                  progressiveBlur: true,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _mobileTierScreen({
  required GlassRuntime runtime,
  required GlassTier tier,
  required Brightness brightness,
}) {
  final useProgBlur = tier != GlassTier.solid;
  final tierLabel = switch (tier) {
    GlassTier.solid => '流畅实色档 · 0 背景采样',
    GlassTier.standard => '标准玻璃档 · Android/Windows 默认',
    GlassTier.premium => '高级玻璃档 · iOS/macOS 默认',
  };

  return _tierScope(
    runtime: runtime,
    tier: tier,
    brightness: brightness,
    child: Builder(
      builder: (context) {
        final pad = MediaQuery.paddingOf(context);
        final text = Theme.of(context).textTheme;
        final colors = Theme.of(context).colorScheme;
        return Stack(
          fit: StackFit.expand,
          children: [
            _ColourfulBackdrop(brightness: brightness),
            // Solid content summary card (zero glass inside content cards) +
            // floating viewer zoom controls directly over the artwork below it.
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colors.surfaceContainerLow,
                        shape: AppShape.border(
                          AppTokens.cardRadius,
                          side: BorderSide(
                            color: colors.outlineVariant.withValues(alpha: .7),
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '二创画集详情',
                                style: text.titleMedium,
                              ),
                            ),
                            Text(
                              tierLabel,
                              style: text.bodySmall?.copyWith(
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppGlassButton(
                          onPressed: () {},
                          child: const Text('100% 视图'),
                        ),
                        AppGlassGroup(
                          children: [
                            AppGlassButton.icon(
                              onPressed: () {},
                              icon: const Icon(AppIcons.zoomOut),
                              tooltip: '缩小',
                            ),
                            AppGlassButton.icon(
                              onPressed: () {},
                              icon: const Icon(AppIcons.resetZoom),
                              tooltip: '适应窗口',
                            ),
                            AppGlassButton.icon(
                              onPressed: () {},
                              icon: const Icon(AppIcons.zoomIn),
                              tooltip: '放大',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Top progressive scroll edge + floating back & 3-icon group.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AppScrollEdge(
                side: AppScrollEdgeSide.top,
                extent: pad.top + 68,
                progressiveBlur: useProgBlur,
              ),
            ),
            Positioned(
              top: pad.top + 8,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  AppGlassButton.icon(
                    onPressed: () {},
                    icon: const Icon(AppIcons.backApple),
                    tooltip: '返回',
                  ),
                  const Spacer(),
                  AppGlassGroup(
                    children: [
                      AppGlassButton.icon(
                        onPressed: () {},
                        icon: const Icon(AppIcons.search),
                        tooltip: '搜索',
                      ),
                      AppGlassButton.icon(
                        onPressed: () {},
                        icon: const Icon(AppIcons.bookmark),
                        tooltip: '已加入收藏夹',
                        selected: true,
                      ),
                      AppGlassButton.icon(
                        onPressed: () {},
                        icon: const Icon(AppIcons.more),
                        tooltip: '更多操作',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Bottom progressive scroll edge + secondary & primary deep-rose CTAs.
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AppScrollEdge(
                side: AppScrollEdgeSide.bottom,
                extent: pad.bottom + 78,
                progressiveBlur: useProgBlur,
              ),
            ),
            Positioned(
              bottom: pad.bottom + 10,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppGlassButton.withIcon(
                    onPressed: () {},
                    icon: const Icon(AppIcons.enlargeImage),
                    label: const Text('看原图'),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: AppGlassButton.withIcon(
                      onPressed: () {},
                      icon: const Icon(AppIcons.openOriginal),
                      label: const Text('去 B 站看原动态'),
                      primary: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

Future<GlassRuntime> _prepareGalleryRuntime(WidgetTester tester) async {
  final runtime = GlassRuntime.device();
  if (ui.ImageFilter.isShaderFilterSupported) {
    await tester.runAsync(() async {
      await runtime.prepare(premium: true);
      await ProgressiveBlur.preload();
    });
  }
  return runtime;
}

void main() {
  setUpAll(Visual.setUp);

  const wideView = VisualView('1280', Size(1280, 960), pixelRatio: 2);
  final phoneView = VisualView.phone.withSystemBars;

  for (final view in [wideView, wideView.dark]) {
    testVisual('f3 gallery overview ${view.name}', (tester) async {
      view.apply(tester);
      final runtime = await _prepareGalleryRuntime(tester);
      addTearDown(runtime.dispose);

      final theme = AppTheme.resolve(view.brightness);
      await tester.pumpWidget(
        visualRoot(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            darkTheme: theme,
            themeMode: view.brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            home: Scaffold(body: _wideGallery(runtime, view.brightness)),
          ),
        ),
      );
      await settleVisual(tester, rounds: 4);
      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f3-overview',
        view,
        material: ui.ImageFilter.isShaderFilterSupported
            ? 'solid+standard+premium'
            : 'solid',
        notes:
            'F3 floating glass buttons, groups, deep-rose primary CTA, and scroll edge progressive blur vs solid',
      );
    });
  }

  for (final tier in GlassTier.values) {
    for (final view in [phoneView, phoneView.dark]) {
      testVisual('f3 mobile ${tier.name} ${view.name}', (tester) async {
        view.apply(tester);
        final runtime = await _prepareGalleryRuntime(tester);
        addTearDown(runtime.dispose);

        final theme = AppTheme.resolve(view.brightness);
        await tester.pumpWidget(
          visualRoot(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              darkTheme: theme,
              themeMode: view.brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              home: Scaffold(
                body: _mobileTierScreen(
                  runtime: runtime,
                  tier: tier,
                  brightness: view.brightness,
                ),
              ),
            ),
          ),
        );
        await settleVisual(tester, rounds: 4);
        expect(tester.takeException(), isNull);
        await shoot(
          tester,
          'f3-mobile-${tier.name}',
          view,
          material: ui.ImageFilter.isShaderFilterSupported
              ? tier.name
              : 'solid',
          notes:
              'F3 mobile floating controls and scroll edge in ${tier.name} tier',
        );
      });
    }
  }
}
