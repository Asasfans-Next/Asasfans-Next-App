import 'dart:async';
import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_dialog.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';
import 'package:asasfans_next/shared/widgets/app_panel.dart';
import 'package:asasfans_next/shared/widgets/app_toast.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_surface.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_harness.dart';

Widget _sectionHeader(BuildContext context, String title, String badge) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;
  return Row(
    children: [
      Expanded(child: Text(title, style: text.titleMedium)),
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

class _ArtworkBackdrop extends StatelessWidget {
  const _ArtworkBackdrop({required this.brightness, this.compact = false});

  final Brightness brightness;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = brightness == Brightness.dark;
    final tileFill = dark
        ? AppTokens.contentDark.withValues(alpha: .86)
        : Colors.white.withValues(alpha: .88);
    final titleColor = dark ? AppTokens.textDark : AppTokens.textLight;
    final metaColor = dark ? AppTokens.secondaryDark : AppTokens.secondaryLight;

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
                        Color(0xFF391D2E),
                        Color(0xFF1E2948),
                        Color(0xFF372448),
                        Color(0xFF182C30),
                      ]
                    : const [
                        Color(0xFFF6C6D6),
                        Color(0xFFCAD6F4),
                        Color(0xFFF9D5C2),
                        Color(0xFFDACEF4),
                      ],
              ),
            ),
          ),
          CustomPaint(painter: _RibbonBackdropPainter(dark: dark)),
          Padding(
            padding: EdgeInsets.all(compact ? 10 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (member, song, meta, tone) in const [
                  ('嘉然 · 夜航歌回', '猫中毒 (Live 录音棚版)', '09-25 · 03:42', Color(0xFFE799B0)),
                  ('乃琳 · 爵士专场', 'Fly Me to the Moon', '10-14 · 04:11', Color(0xFF576690)),
                  ('贝拉 · 生日歌回', '起风了 (不插电现场)', '11-02 · 05:06', Color(0xFFDB7D74)),
                  ('心宜 & 思诺', '私奔到月球 (双人合唱)', '11-18 · 03:58', Color(0xFFC93773)),
                ])
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: tileFill,
                      shape: AppShape.border(12),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: compact ? 6 : 9,
                      ),
                      child: Row(
                        children: [
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: tone,
                              shape: AppShape.border(8),
                            ),
                            child: SizedBox(
                              width: compact ? 26 : 34,
                              height: compact ? 26 : 34,
                              child: const Icon(
                                AppIcons.music,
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
                                  song,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: compact ? 12 : 13,
                                    fontWeight: FontWeight.w600,
                                    color: titleColor,
                                  ),
                                ),
                                Text(
                                  '$member · $meta',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: metaColor,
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

class _RibbonBackdropPainter extends CustomPainter {
  const _RibbonBackdropPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = dark ? .50 : .66;
    final palette = [
      AppTheme.dianaPink.withValues(alpha: alpha),
      const Color(0xFF576690).withValues(alpha: alpha),
      const Color(0xFFFC966E).withValues(alpha: alpha),
      const Color(0xFF7252C0).withValues(alpha: alpha),
    ];

    for (var i = 0; i < palette.length; i++) {
      final y = size.height * (i + 0.5) / palette.length;
      final ribbon = Path()
        ..moveTo(0, y - 28)
        ..lineTo(size.width, y - 64)
        ..lineTo(size.width, y + 10)
        ..lineTo(0, y + 46)
        ..close();
      canvas.drawPath(ribbon, Paint()..color = palette[i]);
    }

    canvas.drawCircle(
      Offset(size.width * .24, size.height * .30),
      size.shortestSide * .22,
      Paint()
        ..color = AppTheme.dianaPink.withValues(alpha: dark ? .38 : .52),
    );
    canvas.drawCircle(
      Offset(size.width * .78, size.height * .72),
      size.shortestSide * .25,
      Paint()
        ..color = const Color(0xFF576690).withValues(alpha: dark ? .44 : .50),
    );
  }

  @override
  bool shouldRepaint(covariant _RibbonBackdropPainter oldDelegate) =>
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
  final theme = AppTheme.resolve(
    brightness,
    d4Typography: true,
  ).copyWith(platform: platform);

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

List<AppMenuEntry> _sampleSongMenuItems() => const [
  AppMenuItem(
    label: '下一首播放',
    icon: AppIcons.playNext,
  ),
  AppMenuItem(
    label: '加入播放队列',
    icon: AppIcons.enqueue,
  ),
  AppMenuItem(
    label: '加入歌单',
    icon: AppIcons.addToPlaylist,
    selected: true,
  ),
  AppMenuItem(
    label: '搜这天的录播',
    icon: AppIcons.recordings,
  ),
  AppMenuDivider(),
  AppMenuItem(
    label: '删除本机下载',
    icon: AppIcons.delete,
    destructive: true,
  ),
];

Widget _sheetComparisonPanel({
  required BuildContext context,
  required GlassRuntime runtime,
  required Brightness brightness,
}) {
  final text = Theme.of(context).textTheme;
  final colors = Theme.of(context).colorScheme;

  Widget miniQueueBody(BuildContext ctx) {
    final rowText = Theme.of(ctx).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanelHeader(
          title: '播放队列 · 18 首',
          onClose: () {},
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (title, singer, active) in const [
                  ('猫中毒 (Live)', '嘉然 · 正在播放', true),
                  ('私奔到月球', '心宜 & 思诺', false),
                  ('起风了', '贝拉 · 11-02', false),
                ])
                  Row(
                    children: [
                      Icon(
                        active ? AppIcons.nowPlaying : AppIcons.music,
                        size: 16,
                        color: active ? Theme.of(ctx).colorScheme.primary : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$title · $singer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: rowText.bodySmall?.copyWith(
                            color: active
                                ? Theme.of(ctx).colorScheme.primary
                                : AppGlassSurface.foregroundColor(brightness),
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          '1. 可停靠 Sheet (showAppSheet)',
          '半高内缩 8 玻璃 vs 全高贴边实色',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('半高档 · 内缩 8 + 折射玻璃', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      SizedBox(
                        height: 316,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ArtworkBackdrop(
                              brightness: brightness,
                              compact: true,
                            ),
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              height: 196,
                              child: Builder(
                                builder: (ctx) => AppSheetSurface(
                                  fullProgress: 0.0,
                                  child: miniQueueBody(ctx),
                                ),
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
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('全高档 · 0 边距实色 (0 采样)', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: SizedBox(
                          height: 316,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _ArtworkBackdrop(
                                brightness: brightness,
                                compact: true,
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                height: 294,
                                child: Builder(
                                  builder: (ctx) => AppSheetSurface(
                                    fullProgress: 1.0,
                                    child: miniQueueBody(ctx),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _menuComparisonPanel({
  required BuildContext context,
  required GlassRuntime runtime,
  required Brightness brightness,
}) {
  final text = Theme.of(context).textTheme;

  Widget specimen(GlassTier tier, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelMedium),
          const SizedBox(height: 6),
          _tierScope(
            runtime: runtime,
            tier: tier,
            brightness: brightness,
            child: AppShape.clip(
              14,
              SizedBox(
                height: 316,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ArtworkBackdrop(brightness: brightness, compact: true),
                    Positioned(
                      top: 10,
                      right: 12,
                      child: AppGlassButton.icon(
                        onPressed: () {},
                        selected: true,
                        icon: const Icon(AppIcons.more),
                        tooltip: '更多操作',
                      ),
                    ),
                    Positioned(
                      top: 60,
                      right: 12,
                      left: 16,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: AppMenuSurface(
                          morphingGlass: true,
                          items: _sampleSongMenuItems(),
                          onSelectItem: (_) {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          '2. 展开菜单 (AppMenu & ContextMenu)',
          'snappy 形变 · 关闭后回调',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            specimen(GlassTier.premium, '高级玻璃档 · 同心高亮与警示色'),
            const SizedBox(width: 12),
            specimen(GlassTier.solid, '流畅实色档 · 描边回退 (0 模糊)'),
          ],
        ),
      ],
    ),
  );
}

Widget _confirmComparisonPanel({
  required BuildContext context,
  required GlassRuntime runtime,
  required Brightness brightness,
}) {
  final text = Theme.of(context).textTheme;

  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          '3. 自适应确认与对话框 (showAppConfirm)',
          '窄屏底部面板 · 宽屏左对齐对话框',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('窄屏 (< 840) · 点外部取消，不放冗余取消键', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      SizedBox(
                        height: 292,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ArtworkBackdrop(
                              brightness: brightness,
                              compact: true,
                            ),
                            ColoredBox(
                              color: Colors.black.withValues(alpha: .28),
                            ),
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              child: AppConfirmSheetSurface(
                                icon: AppIcons.clearAll,
                                title: '清空全部 24 首已下载歌曲？',
                                message: '释放 128 MB 空间，之后播放需要联网。',
                                confirmLabel: '清空下载',
                                destructive: true,
                                showCancelButton: false,
                                onConfirm: () {},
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
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('宽屏 (>= 840) · 紧凑左对齐加粗标题', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      SizedBox(
                        height: 292,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ArtworkBackdrop(
                              brightness: brightness,
                              compact: true,
                            ),
                            ColoredBox(
                              color: Colors.black.withValues(alpha: .28),
                            ),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: MediaQuery(
                                  data: const MediaQueryData(
                                    size: Size(420, 292),
                                  ),
                                  child: AppDialog(
                                    modernLayout: true,
                                    maxWidth: 340,
                                    title: const Text('删除歌单「秋日歌单」？'),
                                    content: const Text('歌单内的歌曲仍保留在收藏和下载中。'),
                                    actions: [
                                      AppButton(
                                        onPressed: () {},
                                        child: const Text('取消'),
                                      ),
                                      Builder(
                                        builder: (ctx) => TextButton(
                                          onPressed: () {},
                                          style: TextButton.styleFrom(
                                            backgroundColor: Theme.of(
                                              ctx,
                                            ).colorScheme.error,
                                            foregroundColor: Theme.of(
                                              ctx,
                                            ).colorScheme.onError,
                                            shape: AppShape.pill,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 6,
                                            ),
                                          ),
                                          child: const Text('删除歌单'),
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
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _toastComparisonPanel({
  required BuildContext context,
  required GlassRuntime runtime,
  required Brightness brightness,
  required Key liveToastTriggerKey,
}) {
  final text = Theme.of(context).textTheme;

  Widget simulatedBottomDock(BuildContext ctx) {
    return AppGlassSurface(
      radius: 26,
      solidShape: AppShape.pill,
      child: SizedBox(
        height: 54,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Icon(AppIcons.today, size: 20),
              Icon(AppIcons.content, size: 20),
              Icon(AppIcons.music, size: 20),
              Icon(AppIcons.calendar, size: 20),
              Icon(AppIcons.mine, size: 20),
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
        _sectionHeader(
          context,
          '4. 提示条宿主 (AppToastHost)',
          '底栏上方胶囊 · liveRegion · 单行带操作',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('高级玻璃胶囊 · 自动避让底栏高度', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      SizedBox(
                        height: 292,
                        child: AppToastHost(
                          glassCapsule: true,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _ArtworkBackdrop(
                                brightness: brightness,
                                compact: true,
                              ),
                              SizedBox(
                                key: liveToastTriggerKey,
                                width: 1,
                                height: 1,
                              ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 10,
                                child: Builder(builder: simulatedBottomDock),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('流畅实色档胶囊 · 无障碍降低透明度退化', style: text.labelMedium),
                  const SizedBox(height: 6),
                  _tierScope(
                    runtime: runtime,
                    tier: GlassTier.solid,
                    brightness: brightness,
                    child: AppShape.clip(
                      14,
                      SizedBox(
                        height: 292,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ArtworkBackdrop(
                              brightness: brightness,
                              compact: true,
                            ),
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: 76,
                              child: Center(
                                child: AppGlassSurface(
                                  radius: 24,
                                  solidShape: AppShape.pill,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 11,
                                    ),
                                    child: Text(
                                      '日历订阅已更新至最新日程',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 10,
                              child: Builder(builder: simulatedBottomDock),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Future<void> _warmUpShaders(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await settleVisual(tester, rounds: 1);
    final scaffolds = find.byType(Scaffold);
    if (scaffolds.evaluate().isEmpty) break;
    final tier = AppGlassScope.of(tester.element(scaffolds.first)).tier;
    if (!ui.ImageFilter.isShaderFilterSupported || tier == GlassTier.premium) {
      break;
    }
  }
}

void main() {
  setUpAll(Visual.setUp);

  tearDown(() {
    AppTokens.bottomChromeObstruction.value = 0;
  });

  const overviewView = VisualView('1280', Size(1280, 956), pixelRatio: 2);
  const widePopoverView = VisualView('1280', Size(1280, 800), pixelRatio: 2);
  final phoneBarsView = VisualView.phone.withSystemBars;

  for (final view in [overviewView, overviewView.dark]) {
    testVisual('f4 overview ${view.name}', (tester) async {
      view.apply(tester);
      final runtime = GlassRuntime.device();
      addTearDown(runtime.dispose);
      AppTokens.bottomChromeObstruction.value = 66;
      const toastTriggerKey = ValueKey('f4-overview-toast-trigger');

      final theme = AppTheme.resolve(
        view.brightness,
        d4Typography: true,
      ).copyWith(platform: TargetPlatform.iOS);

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
                builder: (context) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'F4 弹层体系画廊 · Sheet、形变菜单、确认面板与提示条宿主',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          Text(
                            view.brightness == Brightness.dark
                                ? '深色 · Impeller'
                                : '浅色 · Impeller',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _sheetComparisonPanel(
                              context: context,
                              runtime: runtime,
                              brightness: view.brightness,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _menuComparisonPanel(
                              context: context,
                              runtime: runtime,
                              brightness: view.brightness,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _confirmComparisonPanel(
                              context: context,
                              runtime: runtime,
                              brightness: view.brightness,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _toastComparisonPanel(
                              context: context,
                              runtime: runtime,
                              brightness: view.brightness,
                              liveToastTriggerKey: toastTriggerKey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await _warmUpShaders(tester);
      showAppToast(
        tester.element(find.byKey(toastTriggerKey)),
        '已将「猫中毒」移出稍后看',
        actionLabel: '撤销',
        onAction: () {},
        duration: Duration.zero,
      );
      await settleVisual(tester, rounds: 4);
      expect(tester.takeException(), isNull);

      await shoot(
        tester,
        'f4-overview',
        view,
        notes: 'F4 overview: sheet detents, morphing glass menu, adaptive confirm, and toast host',
      );
    });
  }

  // Live mobile half-detent inset-8 glass sheet (light + dark).
  for (final view in [phoneBarsView, phoneBarsView.dark]) {
    testVisual('f4 live half sheet ${view.name}', (tester) async {
      view.apply(tester);
      final runtime = GlassRuntime.device();
      addTearDown(runtime.dispose);

      final theme = AppTheme.resolve(
        view.brightness,
        d4Typography: true,
      ).copyWith(platform: TargetPlatform.iOS);

      late BuildContext hostContext;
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
              child: AppToastHost(glassCapsule: true, child: child!),
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return _ArtworkBackdrop(brightness: view.brightness);
                },
              ),
            ),
          ),
        ),
      );

      await _warmUpShaders(tester);

      unawaited(
        showAppSheet<void>(
          hostContext,
          detents: const [0.62, 0.94],
          insetGlass: true,
          builder: (sheetCtx) => AppFilterPanel(
            title: '二创筛选',
            onReset: () {},
            onApply: () => Navigator.of(sheetCtx).pop(),
            onClose: () => Navigator.of(sheetCtx).pop(),
            sections: [
              AppFilterSection(
                title: '排序方式',
                child: AppChoiceWrap<String>(
                  values: const ['最新发布', '最多点赞', '最多收藏', '随机漫游'],
                  labelOf: (v) => v,
                  selected: '最新发布',
                  onChanged: (_) {},
                ),
              ),
              AppFilterSection(
                title: '成员相关',
                child: AppChoiceWrap<String>(
                  values: const ['全部', '嘉然', '乃琳', '贝拉', '心宜', '思诺'],
                  labelOf: (v) => v,
                  selected: '嘉然',
                  onChanged: (_) {},
                ),
              ),
            ],
          ),
        ),
      );

      await settleVisual(tester, rounds: 5);
      expect(tester.takeException(), isNull);

      await shoot(
        tester,
        'f4-sheet-half',
        view,
        notes: 'Live showAppSheet opened at half detent with 8px inset and Liquid Glass',
      );

      Navigator.of(hostContext, rootNavigator: true).pop();
      await settleVisual(tester, rounds: 2);
    });
  }

  // Live mobile morphing menu + active floating glass toast above bottom chrome.
  for (final view in [phoneBarsView, phoneBarsView.dark]) {
    testVisual('f4 live menu and toast ${view.name}', (tester) async {
      view.apply(tester);
      final runtime = GlassRuntime.device();
      addTearDown(runtime.dispose);
      AppTokens.bottomChromeObstruction.value = 96;

      final theme = AppTheme.resolve(
        view.brightness,
        d4Typography: true,
      ).copyWith(platform: TargetPlatform.iOS);

      const menuKey = ValueKey('f4-live-menu');
      late BuildContext hostContext;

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
              child: AppToastHost(glassCapsule: true, child: child!),
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      _ArtworkBackdrop(brightness: view.brightness),
                      Positioned(
                        top: MediaQuery.paddingOf(context).top + 12,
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
                            AppMenu(
                              key: menuKey,
                              morphingGlass: true,
                              items: _sampleSongMenuItems(),
                              builder: (ctx, toggle, isOpen) =>
                                  AppGlassButton.icon(
                                    onPressed: toggle,
                                    selected: isOpen,
                                    icon: const Icon(AppIcons.more),
                                    tooltip: '歌曲操作',
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: MediaQuery.paddingOf(context).bottom + 8,
                        child: AppGlassSurface(
                          radius: 28,
                          solidShape: AppShape.pill,
                          child: SizedBox(
                            height: 56,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: const [
                                  Icon(AppIcons.today, size: 22),
                                  Icon(AppIcons.content, size: 22),
                                  Icon(AppIcons.music, size: 22),
                                  Icon(AppIcons.calendar, size: 22),
                                  Icon(AppIcons.mine, size: 22),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      await _warmUpShaders(tester);

      showAppToast(
        hostContext,
        '已将「猫中毒」加入秋日歌单',
        actionLabel: '撤销',
        onAction: () {},
        duration: Duration.zero,
      );
      await tester.tap(find.byKey(menuKey));
      await settleVisual(tester, rounds: 5);
      expect(tester.takeException(), isNull);

      await shoot(
        tester,
        'f4-menu-toast',
        view,
        notes: 'Live AppMenu morphed from glass button + AppToastHost capsule above dock',
      );

      Navigator.of(hostContext, rootNavigator: true).pop();
      hideAppToast(hostContext);
      await settleVisual(tester, rounds: 2);
    });
  }

  // Live mobile adaptive confirm action sheet + live wide anchored popover.
  testVisual('f4 live mobile confirm sheet', (tester) async {
    phoneBarsView.apply(tester);
    final runtime = GlassRuntime.device();
    addTearDown(runtime.dispose);

    final theme = AppTheme.resolve(
      Brightness.light,
      d4Typography: true,
    ).copyWith(platform: TargetPlatform.iOS);

    late BuildContext hostContext;
    await tester.pumpWidget(
      visualRoot(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          builder: (context, child) => AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            detail: GlassDetail.full,
            transparencyOverride: SystemTransparency.allowed,
            child: AppToastHost(glassCapsule: true, child: child!),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return _ArtworkBackdrop(brightness: Brightness.light);
              },
            ),
          ),
        ),
      ),
    );

    await _warmUpShaders(tester);

    unawaited(
      showAppConfirm(
        hostContext,
        icon: AppIcons.delete,
        title: '移除「猫中毒」的本机下载？',
        message: '释放 8.4 MB 存储空间，收藏记录与歌单不受影响。',
        confirmLabel: '删除下载',
        destructive: true,
        adaptiveSheet: true,
      ),
    );
    await settleVisual(tester, rounds: 5);
    expect(tester.takeException(), isNull);

    await shoot(
      tester,
      'f4-confirm-mobile',
      phoneBarsView,
      notes: 'Live showAppConfirm mobile glass action sheet omitting redundant cancel button',
    );

    Navigator.of(hostContext, rootNavigator: true).pop();
    await settleVisual(tester, rounds: 2);
  });

  testVisual('f4 live wide anchored popover', (tester) async {
    widePopoverView.apply(tester);
    final runtime = GlassRuntime.device();
    addTearDown(runtime.dispose);

    final theme = AppTheme.resolve(
      Brightness.light,
      d4Typography: true,
    ).copyWith(platform: TargetPlatform.macOS);

    const filterAnchorKey = ValueKey('f4-wide-filter-anchor');
    await tester.pumpWidget(
      visualRoot(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          builder: (context, child) => AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            detail: GlassDetail.full,
            transparencyOverride: SystemTransparency.allowed,
            child: AppToastHost(glassCapsule: true, child: child!),
          ),
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const _ArtworkBackdrop(brightness: Brightness.light),
                Positioned(
                  top: 20,
                  right: 28,
                  child: Builder(
                    builder: (anchorCtx) => AppGlassButton.withIcon(
                      key: filterAnchorKey,
                      selected: true,
                      onPressed: () {
                        unawaited(
                          showAppSheet<void>(
                            anchorCtx,
                            anchorContext: anchorCtx,
                            maxWidth: 420,
                            detents: const [0.58],
                            builder: (popCtx) => AppFilterPanel(
                              title: '动态筛选',
                              onReset: () {},
                              onApply: () => Navigator.of(popCtx).pop(),
                              onClose: () => Navigator.of(popCtx).pop(),
                              sections: [
                                AppFilterSection(
                                  title: '内容类型',
                                  child: AppChoiceWrap<String>(
                                    values: const ['全部动态', '图文', '转发', '专栏'],
                                    labelOf: (v) => v,
                                    selected: '图文',
                                    onChanged: (_) {},
                                  ),
                                ),
                                AppFilterSection(
                                  title: '成员',
                                  child: AppChoiceWrap<String>(
                                    values: const ['全部', '嘉然', '乃琳', '贝拉', '心宜', '思诺'],
                                    labelOf: (v) => v,
                                    selected: '乃琳',
                                    onChanged: (_) {},
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      icon: const Icon(AppIcons.filter),
                      label: const Text('筛选 · 2'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await _warmUpShaders(tester);
    await tester.tap(find.byKey(filterAnchorKey));
    await settleVisual(tester, rounds: 5);
    expect(tester.takeException(), isNull);

    await shoot(
      tester,
      'f4-wide-popover',
      widePopoverView,
      notes: 'Live showAppSheet anchored glass popover beside wide filter trigger',
    );

    await tester.tapAt(const Offset(24, 24));
    await settleVisual(tester, rounds: 2);
  });
}
