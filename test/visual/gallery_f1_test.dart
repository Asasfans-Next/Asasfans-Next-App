import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_harness.dart';

enum _CardSurfaceMode { currentBoth, borderOnly, shadowOnly }

Future<int> _measureCornerCurveDiff({required bool clipMode}) async {
  const size = 240;
  const rect = Rect.fromLTWH(16, 16, 208, 208);
  const radius = BorderRadius.all(Radius.circular(48));

  Future<ByteData> rasterize(bool superellipse) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 240, 240),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    final fill = Paint()
      ..color = const Color(0xFF8A3E59)
      ..isAntiAlias = true;
    if (clipMode) {
      canvas.save();
      if (superellipse) {
        canvas.clipRSuperellipse(radius.toRSuperellipse(rect));
      } else {
        canvas.clipRRect(radius.toRRect(rect));
      }
      canvas.drawRect(rect, fill);
      canvas.restore();
    } else {
      final border = superellipse
          ? const RoundedSuperellipseBorder(borderRadius: radius)
          : const RoundedRectangleBorder(borderRadius: radius);
      canvas.drawPath(border.getOuterPath(rect), fill);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    picture.dispose();
    return bytes!;
  }

  final circular = await rasterize(false);
  final continuous = await rasterize(true);
  var diff = 0;
  for (var i = 0; i < circular.lengthInBytes; i += 4) {
    if (circular.getUint32(i) != continuous.getUint32(i)) {
      diff++;
    }
  }
  return diff;
}

class _CornerOverlayDiagram extends StatelessWidget {
  const _CornerOverlayDiagram({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(116, 116),
      painter: _CornerOverlayPainter(colors: colors),
    );
  }
}

class _CornerOverlayPainter extends CustomPainter {
  const _CornerOverlayPainter({required this.colors});

  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = colors.surfaceContainerHigh;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
      bg,
    );
    // Zoomed top-left corner (radius 68 inside a 180x180 virtual box) so the
    // shoulder transition difference between circular RRect and RSuperellipse
    // is clearly visible at 1x and 2x inspection.
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
    );
    const virtualRect = Rect.fromLTWH(18, 18, 220, 220);
    const virtualRadius = BorderRadius.all(Radius.circular(72));
    final superPath = const RoundedSuperellipseBorder(
      borderRadius: virtualRadius,
    ).getOuterPath(virtualRect);
    final circlePath = const RoundedRectangleBorder(
      borderRadius: virtualRadius,
    ).getOuterPath(virtualRect);

    canvas.drawPath(superPath, Paint()..color = colors.primaryContainer);
    canvas.drawPath(
      superPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = colors.primary,
    );
    canvas.drawPath(
      circlePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = colors.onSurface.withValues(alpha: .55),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CornerOverlayPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

Widget _sectionTitle(BuildContext context, String title, String tag) {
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
            tag,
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

Widget _radiusScaleCard(
  BuildContext context, {
  required String heading,
  required double smallR,
  required double controlR,
  required double cardR,
  required double panelR,
  required bool continuous,
}) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  const outerPad = 12.0;
  final innerR = AppShape.inner(cardR, outerPad, minRadius: smallR);
  final borderSide = BorderSide(
    color: colors.outlineVariant.withValues(alpha: .7),
  );

  return DecoratedBox(
    decoration: ShapeDecoration(
      color: colors.surfaceContainerLow,
      shape: AppShape.border(cardR, side: borderSide, continuous: continuous),
      shadows: AppTokens.cardShadow(colors.brightness),
    ),
    child: Padding(
      padding: EdgeInsets.all(cardR >= 20 ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(heading, style: text.titleMedium)),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.primaryContainer,
                  shape: AppShape.border(smallR, continuous: continuous),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'small ${smallR.toInt()}',
                    style: text.labelSmall?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Concentric inner preview: cardR outer -> innerR nested block.
          DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.surfaceContainerHigh,
              shape: AppShape.border(cardR, continuous: continuous),
            ),
            child: Padding(
              padding: const EdgeInsets.all(outerPad),
              child: Row(
                children: [
                  AppShape.clip(
                    innerR,
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppTheme.dianaPink, Color(0xFF576690)],
                          ),
                        ),
                        child: const Icon(
                          AppIcons.music,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    continuous: continuous,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'card ${cardR.toInt()} · 同心内层 ${innerR.toInt()}',
                          style: text.titleSmall?.copyWith(
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'control ${controlR.toInt()} · panel ${panelR.toInt()}',
                          style: text.bodySmall?.copyWith(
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
          const SizedBox(height: 12),
          // Panel top-edge specimen.
          DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.surface,
              shape: AppShape.verticalTop(
                panelR,
                side: BorderSide(color: colors.outlineVariant),
                continuous: continuous,
              ),
            ),
            child: SizedBox(
              height: 54,
              width: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: colors.outline.withValues(alpha: .45),
                      shape: AppShape.pill,
                    ),
                    child: const SizedBox(width: 36, height: 4),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '面板顶部圆角 ${panelR.toInt()}',
                    style: text.labelMedium?.copyWith(
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _curvatureProofCard(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;

  Widget clipTile(String label, {required bool continuous}) {
    return Expanded(
      child: Column(
        children: [
          AppShape.clip(
            34,
            SizedBox(
              height: 96,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTheme.deepRose,
                      AppTheme.dianaPink,
                      colors.tertiary,
                    ],
                  ),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: text.labelMedium?.copyWith(
                      color: Colors.white,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ),
              ),
            ),
            continuous: continuous,
          ),
        ],
      ),
    );
  }

  return DecoratedBox(
    decoration: ShapeDecoration(
      color: colors.surfaceContainerLow,
      shape: AppShape.border(
        20,
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
        continuous: true,
      ),
      shadows: AppTokens.cardShadow(colors.brightness),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('同半径 R=34 裁切与转角叠放', style: text.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              clipTile('R=34 圆弧', continuous: false),
              const SizedBox(width: 10),
              clipTile('R=34 连续曲率', continuous: true),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _CornerOverlayDiagram(colors: colors),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('实线色边：连续曲率', style: text.titleSmall),
                    const SizedBox(height: 4),
                    Text('深灰细线：传统圆弧', style: text.bodySmall),
                    const SizedBox(height: 6),
                    Text('连续曲率更早收进直线边，避免圆弧与直边交界处的曲率跳变。', style: text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _surfaceVariantCard(
  BuildContext context, {
  required String title,
  required String badge,
  required _CardSurfaceMode mode,
}) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  final dark = colors.brightness == Brightness.dark;
  final useCurrentRadius = mode == _CardSurfaceMode.currentBoth;
  final radius = useCurrentRadius ? 16.0 : 20.0;

  final BorderSide side = switch (mode) {
    _CardSurfaceMode.currentBoth || _CardSurfaceMode.borderOnly => BorderSide(
      color: colors.outlineVariant.withValues(alpha: .7),
    ),
    // Dark pages always retain the hairline per section 3.3; light pages test
    // pure shadow separation against #F7F5F6.
    _CardSurfaceMode.shadowOnly =>
      dark
          ? BorderSide(color: colors.outlineVariant.withValues(alpha: .7))
          : BorderSide.none,
  };

  final List<BoxShadow> shadows = switch (mode) {
    _CardSurfaceMode.currentBoth ||
    _CardSurfaceMode.shadowOnly => AppTokens.cardShadow(colors.brightness),
    _CardSurfaceMode.borderOnly => const [],
  };

  Widget sampleRow({
    required IconData icon,
    required Color tone,
    required String rowTitle,
    required String rowMeta,
    required String trailing,
  }) {
    return Padding(
      padding: AppTokens.rowInset.copyWith(top: 10, bottom: 10),
      child: Row(
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: tone.withValues(alpha: dark ? .24 : .16),
              shape: AppShape.border(10, continuous: !useCurrentRadius),
            ),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(icon, size: 18, color: tone),
            ),
          ),
          const SizedBox(width: AppTokens.rowLeadingGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rowTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  rowMeta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            style: text.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontFeatures: AppTheme.tabular,
            ),
          ),
          const SizedBox(width: 4),
          Icon(AppIcons.disclosure, size: 18, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }

  return DecoratedBox(
    decoration: ShapeDecoration(
      color: colors.surfaceContainerLow,
      shape: AppShape.border(radius, side: side, continuous: !useCurrentRadius),
      shadows: shadows,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 6),
          child: Row(
            children: [
              Expanded(child: Text(title, style: text.titleMedium)),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.surfaceContainerHigh,
                  shape: AppShape.pill,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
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
          ),
        ),
        sampleRow(
          icon: AppIcons.calendar,
          tone: AppTheme.memberColors['嘉然']!,
          rowTitle: '周末歌回直播',
          rowMeta: '嘉然 · 预约提醒',
          trailing: '20:00',
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 64),
          child: Divider(height: 1, color: colors.outlineVariant),
        ),
        sampleRow(
          icon: AppIcons.playlists,
          tone: AppTheme.memberColors['乃琳']!,
          rowTitle: '收藏的歌',
          rowMeta: '最近同步 · 本机优先',
          trailing: '128 首',
        ),
        const SizedBox(height: 6),
      ],
    ),
  );
}

Widget _typographySpecimenCard({
  required ThemeData specimenTheme,
  required String modeLabel,
  required String specTag,
  required bool continuous,
  ThemeData? highContrastFooterTheme,
}) {
  return Theme(
    data: specimenTheme,
    child: Builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final radius = continuous ? 20.0 : 16.0;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.surfaceContainerLow,
            shape: AppShape.border(
              radius,
              side: BorderSide(
                color: colors.outlineVariant.withValues(alpha: .7),
              ),
              continuous: continuous,
            ),
            shadows: AppTokens.cardShadow(colors.brightness),
          ),
          child: Padding(
            padding: EdgeInsets.all(continuous ? 20 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        modeLabel,
                        style: text.labelLarge?.copyWith(color: colors.primary),
                      ),
                    ),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colors.surfaceContainerHigh,
                        shape: AppShape.pill,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          specTag,
                          style: text.labelSmall?.copyWith(
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '9月26日 星期六',
                  style: text.headlineSmall?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '接下来 · 团播歌回 20:00',
                  style: text.titleLarge?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
                const SizedBox(height: 8),
                Text('给未来的歌 · 嘉然 & 乃琳', style: text.titleMedium),
                const SizedBox(height: 6),
                Text('今晚八点枝江录音棚见，提前挑好想听的曲目与歌单。', style: text.bodyLarge),
                const SizedBox(height: 4),
                Text(
                  '收录 128 首 · 最近更新 2026-09-26',
                  style: text.bodyMedium?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colors.primary,
                        shape: AppShape.pill,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              AppIcons.shuffle,
                              size: 16,
                              color: colors.onPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '随机播放',
                              style: text.labelLarge?.copyWith(
                                color: colors.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      AppIcons.downloaded,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '2026.09.26 · 04:18',
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ),
                  ],
                ),
                if (highContrastFooterTheme != null) ...[
                  const SizedBox(height: 12),
                  Theme(
                    data: highContrastFooterTheme,
                    child: Builder(
                      builder: (hcContext) {
                        final hcColors = Theme.of(hcContext).colorScheme;
                        final hcText = Theme.of(hcContext).textTheme;
                        return DecoratedBox(
                          decoration: ShapeDecoration(
                            color: hcColors.surfaceContainerLow,
                            shape: AppShape.border(
                              12,
                              side: BorderSide(color: hcColors.outline),
                              continuous: true,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  AppIcons.appearance,
                                  size: 16,
                                  color: hcColors.onSurface,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '高对比度：加深描边 · 次要字升为主色',
                                    style: hcText.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

Widget _wideGallery(Brightness brightness) {
  final baseTheme = AppTheme.resolve(brightness);
  final d4Theme = AppTheme.resolve(brightness, d4Typography: true);
  final d4BoldTheme = AppTheme.resolve(
    brightness,
    d4Typography: true,
    boldText: true,
  );
  final hcTheme = AppTheme.resolve(
    brightness,
    d4Typography: true,
    highContrast: true,
  );

  return Builder(
    builder: (context) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
              context,
              '1. 圆角尺度与连续曲率',
              '现值 8/12/16/28 圆弧 vs 建议 10/14/20/34 连续曲率',
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _radiusScaleCard(
                      context,
                      heading: '现值圆弧',
                      smallR: 8,
                      controlR: 12,
                      cardR: 16,
                      panelR: 28,
                      continuous: false,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _radiusScaleCard(
                      context,
                      heading: '建议连续曲率 (D4)',
                      smallR: 10,
                      controlR: 14,
                      cardR: 20,
                      panelR: 34,
                      continuous: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _curvatureProofCard(context)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _sectionTitle(context, '2. 内容卡片表面对比', '暖灰底 #F7F5F6 / 深色底 #131215'),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _surfaceVariantCard(
                    context,
                    title: '现值：细描边 + 浅阴影',
                    badge: 'R=16 圆弧',
                    mode: _CardSurfaceMode.currentBoth,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _surfaceVariantCard(
                    context,
                    title: '候选 A：仅细描边',
                    badge: 'R=20 连续曲率',
                    mode: _CardSurfaceMode.borderOnly,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _surfaceVariantCard(
                    context,
                    title: '候选 B：仅浅阴影',
                    badge: 'R=20 连续曲率',
                    mode: _CardSurfaceMode.shadowOnly,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _sectionTitle(
              context,
              '3. 字体层级、字距与粗体文本',
              '现值 28/w800 vs D4 32/w700 · 字距 0 · boldText',
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _typographySpecimenCard(
                      specimenTheme: baseTheme,
                      modeLabel: '现值排版',
                      specTag: '28/w800 · 19/w700 · M3字距',
                      continuous: false,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _typographySpecimenCard(
                      specimenTheme: d4Theme,
                      modeLabel: '建议排版 (D4)',
                      specTag: '32/w700 · 20/w600 · 字距 0',
                      continuous: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _typographySpecimenCard(
                      specimenTheme: d4BoldTheme,
                      modeLabel: 'D4 + 粗体文本',
                      specTag: 'boldText: true',
                      continuous: true,
                      highContrastFooterTheme: hcTheme,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _mobileGallery(Brightness brightness) {
  final baseTheme = AppTheme.resolve(brightness);
  final d4Theme = AppTheme.resolve(brightness, d4Typography: true);
  final d4BoldTheme = AppTheme.resolve(
    brightness,
    d4Typography: true,
    boldText: true,
  );

  return Builder(
    builder: (context) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, '卡片表面', '390 宽'),
            const SizedBox(height: 12),
            _surfaceVariantCard(
              context,
              title: '现值：细描边 + 浅阴影',
              badge: 'R=16',
              mode: _CardSurfaceMode.currentBoth,
            ),
            const SizedBox(height: 12),
            _surfaceVariantCard(
              context,
              title: '候选 A：仅细描边',
              badge: 'R=20',
              mode: _CardSurfaceMode.borderOnly,
            ),
            const SizedBox(height: 12),
            _surfaceVariantCard(
              context,
              title: '候选 B：仅浅阴影',
              badge: 'R=20',
              mode: _CardSurfaceMode.shadowOnly,
            ),
            const SizedBox(height: 24),
            _sectionTitle(context, '排版对照', '390 宽'),
            const SizedBox(height: 12),
            _typographySpecimenCard(
              specimenTheme: baseTheme,
              modeLabel: '现值排版',
              specTag: '28/w800 · M3字距',
              continuous: false,
            ),
            const SizedBox(height: 12),
            _typographySpecimenCard(
              specimenTheme: d4Theme,
              modeLabel: '建议排版 (D4)',
              specTag: '32/w700 · 字距 0',
              continuous: true,
            ),
            const SizedBox(height: 12),
            _typographySpecimenCard(
              specimenTheme: d4BoldTheme,
              modeLabel: 'D4 + 粗体文本',
              specTag: 'boldText: true',
              continuous: true,
            ),
          ],
        ),
      );
    },
  );
}

void main() {
  setUpAll(Visual.setUp);

  const wideView = VisualView('1280', Size(1280, 1060), pixelRatio: 2);
  const mobileView = VisualView('390', Size(390, 1560), pixelRatio: 2);

  for (final view in [wideView, wideView.dark]) {
    testVisual('f1 gallery overview ${view.name}', (tester) async {
      view.apply(tester);
      final borderDiff = await tester.runAsync(
        () => _measureCornerCurveDiff(clipMode: false),
      );
      final clipDiff = await tester.runAsync(
        () => _measureCornerCurveDiff(clipMode: true),
      );
      // Verify RoundedSuperellipseBorder draws a distinct path from circular RRect.
      expect(borderDiff, greaterThan(0));

      final pageTheme = AppTheme.resolve(view.brightness, d4Typography: true);
      await tester.pumpWidget(
        visualRoot(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: pageTheme,
            darkTheme: pageTheme,
            themeMode: view.brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            home: Scaffold(body: _wideGallery(view.brightness)),
          ),
        ),
      );
      await settleVisual(tester, rounds: 3);
      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f1-overview',
        view,
        notes:
            'F1 tokens, continuous curvature, card surfaces, and D4 typography',
        measurements: {
          'superellipse_border_diff_pixels_240x240': borderDiff,
          'superellipse_clip_diff_pixels_240x240': clipDiff,
        },
      );
    });
  }

  for (final view in [mobileView, mobileView.dark]) {
    testVisual('f1 gallery mobile ${view.name}', (tester) async {
      view.apply(tester);
      final pageTheme = AppTheme.resolve(view.brightness, d4Typography: true);
      await tester.pumpWidget(
        visualRoot(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: pageTheme,
            darkTheme: pageTheme,
            themeMode: view.brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            home: Scaffold(body: _mobileGallery(view.brightness)),
          ),
        ),
      );
      await settleVisual(tester, rounds: 3);
      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f1-mobile',
        view,
        notes: 'F1 mobile 390 card surface and typography comparison',
      );
    });
  }
}
