import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_fields.dart';
import 'package:asasfans_next/shared/widgets/app_list.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:asasfans_next/shared/widgets/member_tone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_harness.dart';

const _halfSwipeKey = ValueKey('f5-half-swipe-row');
const _fullSwipeKey = ValueKey('f5-full-swipe-row');

Widget _galleryHeader(BuildContext context, String title, String tag) {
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

Widget _groupedListSpecimen(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  return AppSection(
    header: '分组列表 · AppSection & AppRow',
    headerTrailing: Text(
      '分隔线对齐标题起点',
      style: theme.textTheme.labelSmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    children: [
      AppRow(
        leading: const ToneBadge(icon: AppIcons.music, member: '嘉然'),
        title: const Text('收藏的歌'),
        subtitle: const Text('32px ToneBadge · 分隔线缩进 60'),
        value: Text(
          '128 首',
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontFeatures: AppTheme.tabular,
          ),
        ),
        showChevron: true,
        onTap: () {},
      ),
      AppRow(
        leading: const Icon(AppIcons.loudness),
        title: const Text('响度均衡'),
        subtitle: const Text('24px 图标 · 分隔线缩进 52'),
        trailing: AppSwitch(
          value: true,
          label: '响度均衡',
          capsuleStyle: true,
          onChanged: (_) {},
        ),
        onTap: () {},
      ),
      AppRow(
        title: const Text('无前导图标行'),
        value: Text(
          '缩进 16',
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.w600,
            fontFeatures: AppTheme.tabular,
          ),
        ),
        showChevron: true,
        onTap: () {},
      ),
      AppRow(
        leadingWidth: 68,
        leading: DecoratedBox(
          decoration: ShapeDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.memberColors['乃琳']!.withValues(alpha: .85),
                AppTheme.dianaPink.withValues(alpha: .85),
              ],
            ),
            shape: AppShape.small,
          ),
          child: const SizedBox(
            width: 68,
            height: 44,
            child: Icon(AppIcons.video, color: Colors.white, size: 22),
          ),
        ),
        title: const Text('【歌回切片】深夜电台全曲回顾'),
        subtitle: const Text('乃琳 · 68px 缩略图 · 分隔线缩进 96'),
        showChevron: true,
        onTap: () {},
      ),
      AppRow(
        leading: const Icon(AppIcons.nowPlaying),
        title: const Text('正在播放：红色高跟鞋'),
        value: const Text('03:42'),
        selected: true,
        onTap: () {},
      ),
      const AppRow(
        leading: Icon(AppIcons.block),
        title: Text('已禁用设置项（无 Opacity 图层）'),
        value: Text('不可用'),
        enabled: false,
      ),
    ],
  );
}

Widget _swipeSpecimen(BuildContext context) {
  final theme = Theme.of(context);
  return AppSection(
    header: '滑动操作 · AppSwipeActions',
    headerTrailing: Text(
      '无障碍 CustomSemanticsAction',
      style: theme.textTheme.labelSmall,
    ),
    children: [
      AppSwipeActions(
        actions: [
          AppSwipeAction(
            label: '已处理',
            icon: AppIcons.check,
            onTrigger: () {},
          ),
          AppSwipeAction(
            label: '移出',
            icon: AppIcons.delete,
            destructive: true,
            onTrigger: () {},
          ),
        ],
        child: AppRow(
          leading: const ToneBadge(icon: AppIcons.watchLater, member: '心宜'),
          title: const Text('静止态 · 支持左滑与键盘语义动作'),
          subtitle: const Text('心宜 · 歌回单曲'),
          showChevron: true,
          onTap: () {},
        ),
      ),
      AppSwipeActions(
        key: _halfSwipeKey,
        actions: [
          AppSwipeAction(
            label: '已读',
            icon: AppIcons.markRead,
            color: AppTheme.memberColors['乃琳'],
            onTrigger: () {},
          ),
          AppSwipeAction(
            label: '移出',
            icon: AppIcons.delete,
            destructive: true,
            onTrigger: () {},
          ),
        ],
        child: AppRow(
          leading: const ToneBadge(icon: AppIcons.history, member: '乃琳'),
          title: const Text('半展开态 · 露出两枚胶囊按钮'),
          subtitle: const Text('松手按 AppSprings.snappy 归位'),
          onTap: () {},
        ),
      ),
      AppSwipeActions(
        key: _fullSwipeKey,
        actions: [
          AppSwipeAction(
            label: '归档',
            icon: AppIcons.archive,
            onTrigger: () {},
          ),
          AppSwipeAction(
            label: '删除',
            icon: AppIcons.delete,
            destructive: true,
            onTrigger: () {},
          ),
        ],
        child: AppRow(
          leading: const ToneBadge(icon: AppIcons.playlists, member: '贝拉'),
          title: const Text('越过全滑阈值 · 触感 + 拉伸最右胶囊'),
          subtitle: const Text('松手直接执行最右侧删除动作'),
          onTap: () {},
        ),
      ),
    ],
  );
}

Widget _searchSpecimen(BuildContext context, FocusNode focusedSearchNode) {
  final text = Theme.of(context).textTheme;
  return AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('胶囊搜索框 · AppSearchField', style: text.titleMedium),
        const SizedBox(height: 12),
        const AppSearchField(
          hintText: '搜索歌名、演唱者或日期',
        ),
        const SizedBox(height: 10),
        AppSearchField(
          focusNode: focusedSearchNode,
          value: '嘉然 红色高跟鞋',
          hintText: '搜索二创、动态、小说、歌回和日程',
          onChanged: (_) {},
          onSubmitted: (_) {},
        ),
        const SizedBox(height: 10),
        const AppSearchField(
          value: '离线锁定态',
          hintText: '已禁用搜索框',
          enabled: false,
        ),
      ],
    ),
  );
}

Widget _skeletonsSpecimen(BuildContext context, {required int masonryCount}) {
  final text = Theme.of(context).textTheme;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text('骨架屏加载态 · AppLoading', style: text.titleLarge),
          ),
          const AppButton(
            tonal: true,
            onPressed: null,
            leading: AppLoading.inline(size: 14),
            child: Text('加载中'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const AppLoading.list(itemCount: 3),
      const SizedBox(height: 12),
      AppLoading.masonry(itemCount: masonryCount),
    ],
  );
}

Widget _emptyAndErrorSpecimen(BuildContext context, {required bool stacked}) {
  final emptyCard = AppCard(
    padding: EdgeInsets.zero,
    child: AppEmpty.filtered(
      noun: '歌回曲目',
      filtered: true,
      onClear: () {},
      onRefresh: () {},
    ),
  );
  final errorCard = AppCard(
    padding: EdgeInsets.zero,
    child: AppError(
      message: '歌曲目录暂时无法读取',
      onRetry: () {},
    ),
  );
  final compactCard = AppCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        AppEmpty(
          icon: AppIcons.calendarFollows,
          title: '今天暂时没有直播安排',
          actionLabel: '看整月',
          onAction: () {},
          compact: true,
        ),
        Divider(height: 1, indent: 64, color: Theme.of(context).colorScheme.outlineVariant),
        AppError(
          message: '日程刷新失败',
          onRetry: () {},
          compact: true,
        ),
      ],
    ),
  );

  if (stacked) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '空状态与失败状态 · AppEmpty & AppError',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        emptyCard,
        const SizedBox(height: 12),
        errorCard,
        const SizedBox(height: 12),
        compactCard,
      ],
    );
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '空状态与失败状态 · AppEmpty & AppError',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: emptyCard),
            const SizedBox(width: 12),
            Expanded(child: errorCard),
          ],
        ),
      ),
      const SizedBox(height: 12),
      compactCard,
    ],
  );
}

Widget _buildWideBody(BuildContext context, FocusNode focusedSearchNode) {
  return SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _galleryHeader(
          context,
          'F5 分组列表、滑动操作、骨架加载与胶囊搜索框画廊',
          'AppSection · AppRow · AppSwipeActions · AppLoading · AppEmpty · AppError · AppSearchField',
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _groupedListSpecimen(context),
                  const SizedBox(height: 16),
                  _swipeSpecimen(context),
                  const SizedBox(height: 16),
                  _searchSpecimen(context, focusedSearchNode),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _skeletonsSpecimen(context, masonryCount: 3),
                  const SizedBox(height: 16),
                  _emptyAndErrorSpecimen(context, stacked: false),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _buildMobileBody(BuildContext context, FocusNode focusedSearchNode) {
  return SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _galleryHeader(context, 'F5 列表、状态与搜索画廊', '390 宽'),
        const SizedBox(height: 12),
        _searchSpecimen(context, focusedSearchNode),
        const SizedBox(height: 14),
        _groupedListSpecimen(context),
        const SizedBox(height: 14),
        _swipeSpecimen(context),
        const SizedBox(height: 14),
        _skeletonsSpecimen(context, masonryCount: 2),
        const SizedBox(height: 14),
        _emptyAndErrorSpecimen(context, stacked: true),
      ],
    ),
  );
}

Future<List<TestGesture>> _stageInteractiveStates(
  WidgetTester tester,
  FocusNode focusedSearchNode,
) async {
  final activeGestures = <TestGesture>[];

  // Settle row 2 into half-open state showing both action pills.
  final halfRect = tester.getRect(find.byKey(_halfSwipeKey));
  final halfDrag = await tester.startGesture(
    Offset(halfRect.right - 28, halfRect.center.dy),
  );
  await tester.pump(const Duration(milliseconds: 16));
  for (var i = 0; i < 5; i++) {
    await halfDrag.moveBy(const Offset(-28, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await halfDrag.up();
  await tester.pump(const Duration(milliseconds: 420));

  // Hold row 3 past full-swipe threshold so rightmost destructive pill stretches.
  final fullRect = tester.getRect(find.byKey(_fullSwipeKey));
  final fullDrag = await tester.startGesture(
    Offset(fullRect.right - 28, fullRect.center.dy),
  );
  activeGestures.add(fullDrag);
  await tester.pump(const Duration(milliseconds: 16));
  final stepDx = -(fullRect.width * 0.66) / 6;
  for (var i = 0; i < 6; i++) {
    await fullDrag.moveBy(Offset(stepDx, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }

  // Focus search field after swipe staging so its primary focus border and
  // clear button show cleanly without Android drag-selection handles.
  focusedSearchNode.requestFocus();
  // Advance shimmer phase to mid-card so the sweep highlight is clearly visible.
  await tester.pump(const Duration(milliseconds: 520));

  return activeGestures;
}

void main() {
  setUpAll(Visual.setUp);

  const wideView = VisualView('1280', Size(1280, 1080), pixelRatio: 2);
  const mobileView = VisualView('390', Size(390, 2180), pixelRatio: 2);

  Future<void> pumpGallery(
    WidgetTester tester,
    VisualView view, {
    required bool mobile,
  }) async {
    view.apply(tester);
    final runtime = GlassRuntime.device();
    addTearDown(runtime.dispose);
    final focusedSearchNode = FocusNode();
    addTearDown(focusedSearchNode.dispose);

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
              builder: (context) => mobile
                  ? _buildMobileBody(context, focusedSearchNode)
                  : _buildWideBody(context, focusedSearchNode),
            ),
          ),
        ),
      ),
    );

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      final tier = AppGlassScope.of(
        tester.element(find.byType(Scaffold)),
      ).tier;
      if (!ui.ImageFilter.isShaderFilterSupported ||
          tier == GlassTier.premium) {
        break;
      }
    }

    final gestures = await _stageInteractiveStates(tester, focusedSearchNode);
    expect(tester.takeException(), isNull);

    await shoot(
      tester,
      mobile ? 'f5-mobile' : 'f5-overview',
      view,
      notes:
          'F5 AppSection/AppRow hairline indents, AppSwipeActions open and full-swipe primed, '
          'AppLoading shimmer skeletons, AppEmpty/AppError concise states, AppSearchField capsule',
    );

    for (final g in gestures) {
      await g.cancel();
    }
    await tester.pump(const Duration(milliseconds: 450));
  }

  for (final view in [wideView, wideView.dark]) {
    testVisual('f5 gallery overview ${view.name}', (tester) async {
      await pumpGallery(tester, view, mobile: false);
    });
  }

  for (final view in [mobileView, mobileView.dark]) {
    testVisual('f5 gallery mobile ${view.name}', (tester) async {
      await pumpGallery(tester, view, mobile: true);
    });
  }
}
