import 'dart:ui' as ui;

import 'package:asasfans_next/app/router/app_shell.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_button.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_navigation.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/app_scroll_edge.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:asasfans_next/shared/widgets/page_heading.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'visual_fixture.dart';
import 'visual_harness.dart';

class _GalleryAudioHandler extends MusicAudioHandler {
  _GalleryAudioHandler({bool withSong = true})
    : super(MusicStreamRepository(Dio())) {
    if (withSong) {
      restore(fixtureSongs, index: 0, at: const Duration(minutes: 1, seconds: 24));
    }
  }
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

Widget _tierScope({
  required GlassRuntime runtime,
  required GlassTier tier,
  required Brightness brightness,
  required Widget child,
  TargetPlatform? platform,
}) {
  final resolvedPlatform =
      platform ??
      (tier == GlassTier.premium ? TargetPlatform.iOS : TargetPlatform.android);
  final mode = tier == GlassTier.solid
      ? GlassMaterialMode.clear
      : GlassMaterialMode.liquid;
  final detail = tier == GlassTier.premium
      ? GlassDetail.full
      : GlassDetail.platform;
  final theme = AppTheme.resolve(
    brightness,
  ).copyWith(platform: resolvedPlatform);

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

Widget _sectionHeader(BuildContext context, String title, String tag) {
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

class _FeedBackdrop extends StatelessWidget {
  const _FeedBackdrop({
    super.key,
    required this.brightness,
    this.controller,
    this.withHeading = false,
    this.topPadding = 72,
    this.bottomPadding = 160,
  });

  final Brightness brightness;
  final ScrollController? controller;
  final bool withHeading;
  final double topPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final dark = brightness == Brightness.dark;
    final cardBg = dark ? AppTokens.contentDark : Colors.white;
    final borderColor = dark ? AppTokens.dividerDark : AppTokens.dividerLight;
    final subColor = dark ? AppTokens.secondaryDark : AppTokens.secondaryLight;

    const items = [
      ('嘉然 · 歌回精选', '星海巡航夜现场录音合集', '09-25 · 12,480 播放', Color(0xFFE799B0)),
      ('乃琳 · 二创画集', '暮色街角与霓虹橱窗插画', '10-14 · 3,920 收藏', Color(0xFF576690)),
      ('贝拉 · 舞台直拍', '夜空灯带下的高帧率混剪', '11-02 · 8,640 点赞', Color(0xFFDB7D74)),
      ('珈乐 & 乃琳', '双人合唱排练室纪实片段', '11-09 · 5,210 播放', Color(0xFFB8A6D9)),
      ('向晚 · 游戏切片', '周末深夜连麦高光时刻', '11-15 · 7,430 弹幕', Color(0xFF9AC8E2)),
      ('A-SOUL 团播', '周年纪念夜全场曲目时间轴', '11-20 · 19,800 收藏', Color(0xFFC93773)),
      ('嘉然 & 贝拉', '双人舞蹈练习室一镜到底', '11-21 · 11,300 播放', Color(0xFFE799B0)),
      ('乃琳 · 电台夜话', '秋日歌单分享与读信回放', '11-22 · 6,840 收听', Color(0xFF576690)),
      ('A-SOUL 合唱', '冬日限定曲目多声部混音版', '11-22 · 15,600 收藏', Color(0xFFDB7D74)),
      ('枝江周报', '本周日程回顾与二创精选索引', '11-22 · 4,190 阅读', Color(0xFF7252C0)),
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _SoftRibbonPainter(dark: dark)),
        ListView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
          children: [
            if (withHeading) ...[
              const RootHeading(
                title: '9月26日 星期六',
                subtitle: '今天 2 场直播安排 · 4 首新入库歌回',
                fadeOutOnScroll: true,
              ),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: cardBg,
                  shape: AppShape.border(
                    AppTokens.cardRadius,
                    side: BorderSide(color: borderColor),
                  ),
                  shadows: AppTokens.cardShadow(brightness),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              items[i].$4,
                              items[i].$4.withValues(alpha: .65),
                            ],
                          ),
                          shape: AppShape.border(AppTokens.controlRadius),
                        ),
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            AppIcons.music,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${items[i].$1} · ${items[i].$3}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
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
          ],
        ),
      ],
    );
  }
}

class _SoftRibbonPainter extends CustomPainter {
  const _SoftRibbonPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = dark ? AppTokens.pageDark : AppTokens.pageLight;
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final alpha = dark ? .30 : .42;
    final bands = [
      (0.10, const Color(0xFFE799B0)),
      (0.36, const Color(0xFF576690)),
      (0.64, const Color(0xFFDB7D74)),
      (0.88, const Color(0xFF7252C0)),
    ];
    for (final (yRatio, color) in bands) {
      final y = size.height * yRatio;
      final path = Path()
        ..moveTo(0, y - 24)
        ..lineTo(size.width, y - 54)
        ..lineTo(size.width, y + 18)
        ..lineTo(0, y + 48)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(covariant _SoftRibbonPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

Widget _specimenFrame({
  required BuildContext context,
  required String title,
  required String badge,
  required Widget child,
  double height = 340,
}) {
  final colors = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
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
              Expanded(child: Text(title, style: text.titleSmall)),
              Text(
                badge,
                style: text.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppShape.clip(
            AppTokens.controlRadius,
            SizedBox(height: height, child: child),
          ),
        ],
      ),
    ),
  );
}

Widget _inlineMiniSpecimen(Brightness brightness) {
  final track = fixtureSongs.first;
  final dark = brightness == Brightness.dark;
  final ink = dark ? AppTokens.textDark : AppTokens.textLight;
  return DecoratedBox(
    decoration: ShapeDecoration(
      gradient: LinearGradient(
        colors: [
          AppTheme.dianaPink.withValues(alpha: dark ? .42 : .38),
          (dark ? const Color(0xFF222225) : Colors.white).withValues(
            alpha: dark ? .72 : .80,
          ),
        ],
      ),
      shape: AppShape.pill,
      shadows: [
        if (!dark)
          const BoxShadow(
            color: Color(0x12000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
      ],
    ),
    child: SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 8, 0),
        child: Row(
          children: [
            DecoratedBox(
              decoration: const ShapeDecoration(
                color: AppTheme.dianaPink,
                shape: CircleBorder(),
              ),
              child: const SizedBox.square(
                dimension: 34,
                child: Icon(AppIcons.music, size: 16, color: Colors.white),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: 0.42,
                      minHeight: 2,
                      backgroundColor: ink.withValues(alpha: .16),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: dark ? AppTheme.dianaPink : AppTheme.deepRose,
                shape: const CircleBorder(),
              ),
              child: SizedBox.square(
                dimension: 30,
                child: Icon(
                  AppIcons.pause,
                  size: 17,
                  color: dark ? AppTheme.ink : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _wideOverview({
  required GlassRuntime runtime,
  required Brightness brightness,
  required ScrollController scrolledRootController,
}) {
  return Builder(
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            '1. 浮动玻璃顶栏 AppPageBar / AppPageBar.root 与大标题过渡',
            '44 胶囊 · 36 槽 · 最多 3 组 · 平台返回图标',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: '根页面初始态 (Offset = 0)',
                  badge: '大标题在列 · 顶栏标题隐藏',
                  child: _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: Scaffold(
                      extendBodyBehindAppBar: true,
                      appBar: AppPageBar.root(
                        floatingGlass: true,
                        title: const Text('今日'),
                        actions: [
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
                      body: _FeedBackdrop(
                        brightness: brightness,
                        withHeading: true,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: '根页面滚动后 (Offset > 36)',
                  badge: '17/w600 小标题居中 + 渐进模糊',
                  child: _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: Scaffold(
                      extendBodyBehindAppBar: true,
                      appBar: AppPageBar.root(
                        floatingGlass: true,
                        title: const Text('9月26日'),
                        actions: [
                          AppGlassButton.icon(
                            onPressed: () {},
                            icon: const Icon(AppIcons.search),
                            tooltip: '搜索',
                          ),
                          AppGlassButton.icon(
                            onPressed: () {},
                            icon: const Icon(AppIcons.updates),
                            tooltip: '更新',
                          ),
                          AppGlassButton.icon(
                            onPressed: () {},
                            icon: const Icon(AppIcons.refresh),
                            tooltip: '刷新',
                          ),
                        ],
                      ),
                      body: _FeedBackdrop(
                        brightness: brightness,
                        controller: scrolledRootController,
                        withHeading: true,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: '子页详情顶栏 (iOS vs 实色退化)',
                  badge: '返回圆钮 + 图标胶囊 + 主操作',
                  child: Column(
                    children: [
                      Expanded(
                        child: _tierScope(
                          runtime: runtime,
                          tier: GlassTier.premium,
                          platform: TargetPlatform.iOS,
                          brightness: brightness,
                          child: Navigator(
                            onGenerateInitialRoutes: (_, _) => [
                              MaterialPageRoute<void>(
                                builder: (_) => const SizedBox.shrink(),
                              ),
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  extendBodyBehindAppBar: true,
                                  appBar: AppPageBar(
                                    floatingGlass: true,
                                    collapseOnScroll: false,
                                    title: const Text('歌单详情'),
                                    actions: [
                                      AppButton.icon(
                                        tooltip: '搜索',
                                        icon: const Icon(AppIcons.search),
                                        onPressed: () {},
                                      ),
                                      AppButton.icon(
                                        tooltip: '更多',
                                        icon: const Icon(AppIcons.more),
                                        onPressed: () {},
                                      ),
                                    ],
                                    primaryAction: AppButton(
                                      primary: true,
                                      onPressed: () {},
                                      child: const Text('播放'),
                                    ),
                                  ),
                                  body: _FeedBackdrop(
                                    brightness: brightness,
                                    topPadding: 66,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _tierScope(
                          runtime: runtime,
                          tier: GlassTier.solid,
                          platform: TargetPlatform.android,
                          brightness: brightness,
                          child: Navigator(
                            onGenerateInitialRoutes: (_, _) => [
                              MaterialPageRoute<void>(
                                builder: (_) => const SizedBox.shrink(),
                              ),
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  extendBodyBehindAppBar: true,
                                  appBar: AppPageBar(
                                    floatingGlass: true,
                                    collapseOnScroll: false,
                                    title: const Text('实色退化 · Android 箭头'),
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
                                    ],
                                  ),
                                  body: _FeedBackdrop(
                                    brightness: brightness,
                                    topPadding: 66,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionHeader(
            context,
            '2. D5 手机底栏滚动收起 AppGlassNavigation 与同行迷你播放器',
            '展开五栏胶囊 vs 收起单圆钮 + 同行迷你播放器 + 工具圆钮',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: '展开态 (5 栏胶囊 + 工具圆钮)',
                  badge: 'Premium 玻璃档',
                  height: 280,
                  child: _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _FeedBackdrop(brightness: brightness, topPadding: 16),
                        const Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: AppScrollEdge(
                            side: AppScrollEdgeSide.bottom,
                            extent: 112,
                            progressiveBlur: true,
                          ),
                        ),
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 12,
                          child: AppGlassNavigation(
                            selected: 2,
                            onSelect: (_) {},
                            onTools: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: 'D5 收起态 · 播放中 (同行三段式)',
                  badge: '当前栏目圆钮 + 迷你播放器 + 工具圆钮',
                  height: 280,
                  child: _tierScope(
                    runtime: runtime,
                    tier: GlassTier.premium,
                    brightness: brightness,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _FeedBackdrop(brightness: brightness, topPadding: 16),
                        const Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: AppScrollEdge(
                            side: AppScrollEdgeSide.bottom,
                            extent: 104,
                            progressiveBlur: true,
                          ),
                        ),
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 12,
                          child: AppGlassNavigation(
                            selected: 2,
                            collapsed: true,
                            onSelect: (_) {},
                            onExpand: () {},
                            onTools: () {},
                            inlineAccessory: _inlineMiniSpecimen(brightness),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _specimenFrame(
                  context: context,
                  title: 'D5 收起态 · 无播放 & 实色退化对照',
                  badge: '中部留空视野 / Solid 0 采样',
                  height: 280,
                  child: Column(
                    children: [
                      Expanded(
                        child: _tierScope(
                          runtime: runtime,
                          tier: GlassTier.premium,
                          brightness: brightness,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _FeedBackdrop(
                                brightness: brightness,
                                topPadding: 10,
                              ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 10,
                                child: AppGlassNavigation(
                                  selected: 1,
                                  collapsed: true,
                                  onSelect: (_) {},
                                  onExpand: () {},
                                  onTools: () {},
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _tierScope(
                          runtime: runtime,
                          tier: GlassTier.solid,
                          brightness: brightness,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _FeedBackdrop(
                                brightness: brightness,
                                topPadding: 10,
                              ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 10,
                                child: AppGlassNavigation(
                                  selected: 0,
                                  collapsed: true,
                                  onSelect: (_) {},
                                  onExpand: () {},
                                  onTools: () {},
                                  inlineAccessory: _inlineMiniSpecimen(
                                    brightness,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

GoRouter _buildFullPhoneGalleryRouter({required Brightness brightness}) {
  Widget rootShellPage(String keyName, String compactTitle) => Scaffold(
    extendBodyBehindAppBar: true,
    backgroundColor: Colors.transparent,
    appBar: AppPageBar.root(
      floatingGlass: true,
      title: Text(compactTitle),
      actions: [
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
    body: Builder(
      builder: (context) => _FeedBackdrop(
        key: ValueKey('feed-$keyName'),
        brightness: brightness,
        withHeading: true,
        topPadding: MediaQuery.paddingOf(context).top + 8,
        bottomPadding: MediaQuery.paddingOf(context).bottom + 24,
      ),
    ),
  );

  return GoRouter(
    initialLocation: '/today',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            FadeThroughBranches(
              currentIndex: shell.currentIndex,
              children: children,
            ),
        builder: (context, state, navigationShell) => AppShell(
          navigationShell: navigationShell,
          isTabRoot: true,
          enableDockCollapse: true,
        ),
        branches: [
          for (final (slug, title) in const [
            ('today', '9月26日'),
            ('content', '内容'),
            ('music', '音乐'),
            ('calendar', '日历'),
            ('mine', '我的'),
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/$slug',
                  builder: (_, _) => rootShellPage(slug, title),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

void main() {
  setUpAll(Visual.setUp);

  const wideView = VisualView('1280', Size(1280, 960), pixelRatio: 2);
  final phoneView = VisualView.phone.withSystemBars;

  for (final view in [wideView, wideView.dark]) {
    testVisual('f6 gallery overview ${view.name}', (tester) async {
      view.apply(tester);
      final runtime = await _prepareGalleryRuntime(tester);
      addTearDown(runtime.dispose);
      final scrolledController = ScrollController(initialScrollOffset: 92);
      addTearDown(scrolledController.dispose);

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
              body: _wideOverview(
                runtime: runtime,
                brightness: view.brightness,
                scrolledRootController: scrolledController,
              ),
            ),
          ),
        ),
      );
      await settleVisual(tester, rounds: 4);
      // Dispatch a scroll notification on the pre-scrolled specimen so its
      // AppPageBar.root and RootHeading cross-fade into the scrolled state.
      final pos = scrolledController.position;
      final notifCtx = pos.context.notificationContext!;
      ScrollUpdateNotification(
        metrics: pos,
        context: notifCtx,
        scrollDelta: 48,
      ).dispatch(notifCtx);
      await settleVisual(tester, rounds: 3);

      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f6-overview',
        view,
        material: ui.ImageFilter.isShaderFilterSupported
            ? 'solid+premium'
            : 'solid',
        notes:
            'F6 floating glass top bar, root title scroll transition, and D5 collapsible phone dock with inline mini-player',
      );
    });
  }

  for (final view in [phoneView, phoneView.dark]) {
    testVisual('f6 mobile shell expanded and collapsed ${view.name}', (
      tester,
    ) async {
      view.apply(tester);
      final runtime = await _prepareGalleryRuntime(tester);
      addTearDown(runtime.dispose);
      final audio = _GalleryAudioHandler(withSong: true);
      final router = _buildFullPhoneGalleryRouter(brightness: view.brightness);
      addTearDown(router.dispose);

      final theme = AppTheme.resolve(
        view.brightness,
      ).copyWith(platform: TargetPlatform.iOS);

      await tester.pumpWidget(
        visualRoot(
          ProviderScope(
            overrides: [
              ...visualOverrides(),
              musicAudioHandlerProvider.overrideWith((ref) => audio),
            ],
            child: AppGlassScope(
              runtime: runtime,
              mode: GlassMaterialMode.liquid,
              detail: GlassDetail.full,
              transparencyOverride: SystemTransparency.allowed,
              child: MaterialApp.router(
                debugShowCheckedModeBanner: false,
                theme: theme,
                darkTheme: theme,
                themeMode: view.brightness == Brightness.dark
                    ? ThemeMode.dark
                    : ThemeMode.light,
                routerConfig: router,
              ),
            ),
          ),
        ),
      );
      await settleVisual(tester, rounds: 5);
      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f6-mobile-expanded',
        view,
        material: ui.ImageFilter.isShaderFilterSupported ? 'premium' : 'solid',
        notes:
            'Full phone shell at rest: RootHeading visible, floating 3-icon AppGlassGroup, stacked MusicMiniPlayer + 5-tab AppGlassNavigation',
      );

      // Scroll downward past 36px threshold so AppPageBar.root fades in the
      // compact title and AppShell collapses the D5 dock + inline mini-player.
      final listFinder = find.descendant(
        of: find.byKey(const ValueKey('feed-today')),
        matching: find.byType(Scrollable),
      );
      await tester.drag(listFinder, const Offset(0, -140));
      await settleVisual(tester, rounds: 6);
      expect(tester.takeException(), isNull);
      await shoot(
        tester,
        'f6-mobile-collapsed',
        view,
        material: ui.ImageFilter.isShaderFilterSupported ? 'premium' : 'solid',
        notes:
            'Full phone shell scrolled: compact 17/w600 root title over progressive AppScrollEdge and D5 single-row collapsed dock with inline mini-player',
      );
    });
  }
}
