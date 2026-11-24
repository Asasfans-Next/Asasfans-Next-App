import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../../../shared/widgets/feed_offset_memory.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../../shared/widgets/media_card_surface.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/query_summary.dart';
import '../../../shared/widgets/sliver_content_masonry.dart';
import '../../content/application/fanart_feed_controller.dart' show FeedStatus;
import '../../content/presentation/content_images.dart';
import '../../content/presentation/content_search_control.dart';
import '../../content/presentation/feed_status_footer.dart';
import '../application/novel_feed_controller.dart';
import '../application/novel_providers.dart';
import '../domain/novel_repository.dart';
import 'novel_reader_page.dart';

/// Read-only novels from the dynamics archive.
class NovelFeedView extends ConsumerStatefulWidget {
  const NovelFeedView({super.key});

  @override
  ConsumerState<NovelFeedView> createState() => _NovelFeedViewState();
}

class _NovelFeedViewState extends ConsumerState<NovelFeedView>
    with FeedOffsetMemory {
  @override
  String get offsetStorageId => 'feed-offset-novels';

  ScrollController get _scrollController => feedScrollController();
  late final NovelFeedController _controller = ref.read(
    novelFeedControllerProvider,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.loadInitial();
    });
  }

  void _applyQuery(NovelQuery query) {
    _controller.applyQuery(query);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final state = _controller.state;
      return AutoFillViewport(
        controller: _scrollController,
        resetKey: _controller.generation,
        scrollResetKey: state.query,
        canLoadMore: state.status == FeedStatus.ready,
        onLoadMore: () => _controller.loadMore(automatic: true),
        child: _buildBody(state),
      );
    },
  );

  Widget _buildBody(NovelFeedState state) => LayoutBuilder(
    builder: (context, constraints) {
      final placeholder = state.items.isNotEmpty
          ? null
          : switch (state.status) {
              FeedStatus.failed => AppError(
                message: state.failure?.message ?? '内容加载失败',
                failure: state.failure,
                onRetry: _controller.refresh,
              ),
              FeedStatus.idle || FeedStatus.loadingFirstPage => _NovelSkeleton(
                width: constraints.maxWidth,
              ),
              FeedStatus.endOfList => AppEmpty.filtered(
                noun: '小说',
                filtered: state.query != const NovelQuery(),
                onClear: () => _applyQuery(const NovelQuery()),
                onRefresh: _controller.refresh,
              ),
              _ => null,
            };
      return FeedScrollView(
        storageKey: const PageStorageKey('novel-feed'),
        controller: _scrollController,
        onRefresh: _controller.refresh,
        header: [
          if (state.status == FeedStatus.failed && state.items.isNotEmpty)
            FeedStaleNotice(
              failure: state.failure,
              onRetry: _controller.refresh,
            ),
          // The controls sit over the cards they filter, from the same edge.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTokens.readingWidth + 32,
              ),
              child: _NovelFilters(
                query: state.query,
                total: state.total,
                onChanged: _applyQuery,
              ),
            ),
          ),
        ],
        placeholder: placeholder,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            // Cards of their own height: tags and a two-line title add to
            // some. One column on a phone, more as the window widens.
            sliver: SliverContentMasonry(
              itemCount: state.items.length,
              minColumnWidth: _columnWidth,
              wideMinColumnWidth: _columnWidth,
              maxColumns: _maxColumns,
              itemBuilder: (context, index) => _NovelCard(
                key: ValueKey(state.items[index].identity),
                item: state.items[index],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: FeedStatusFooter(
              status: state.status,
              failure: state.failure,
              onRetry: _controller.loadMore,
              onRefresh: _controller.refresh,
            ),
          ),
        ],
      );
    },
  );
}

const _columnWidth = 280.0;
const _maxColumns = 4;

/// Cards in the feed's own columns while the first page loads, on a page
/// [width] wide.
class _NovelSkeleton extends StatelessWidget {
  const _NovelSkeleton({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    final gutter = AppTokens.gutter(MediaQuery.sizeOf(context).width);
    final available = width - 2 * gutter;
    final columns = SliverContentMasonry.columnsFor(
      available,
      MediaQuery.textScalerOf(context),
      minColumnWidth: _columnWidth,
      wideMinColumnWidth: _columnWidth,
      maxColumns: _maxColumns,
    );
    return Semantics(
      label: '正在加载',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SliverContentMasonry.spacingFor(available),
          children: [
            for (var column = 0; column < columns; column++)
              const Expanded(child: AppLoading.cards(itemCount: 3)),
          ],
        ),
      ),
    );
  }
}

class _NovelFilters extends ConsumerWidget {
  const _NovelFilters({
    required this.query,
    required this.total,
    required this.onChanged,
  });
  final NovelQuery query;
  final int? total;
  final ValueChanged<NovelQuery> onChanged;

  /// What the panel's three groups and its bars take at the default text
  /// size; the panel is no taller than that, and scrolls past it.
  static double _panelExtent(BuildContext context) =>
      AppTokens.touch(context) ? 560 : 440;

  /// Opens over the feed instead of pushing it down: beside the button on a
  /// wide window, a sheet on a phone.
  Future<void> _filter(
    BuildContext context,
    BuildContext button,
    WidgetRef ref,
  ) async {
    final feed = ref.read(novelFeedControllerProvider);
    final next = await showAppSheet<NovelQuery>(
      context,
      anchorContext: button,
      detents: [
        math.min(
          .9,
          MediaQuery.textScalerOf(context).scale(_panelExtent(context)) /
              MediaQuery.sizeOf(context).height,
        ),
      ],
      // A query applied from elsewhere replaces the draft being edited.
      builder: (sheet) => ListenableBuilder(
        listenable: feed,
        builder: (_, _) => _NovelFilterPanel(
          key: ValueKey(feed.state.query),
          query: feed.state.query,
          onApply: (next) => Navigator.pop(sheet, next),
          onClose: () => Navigator.pop(sheet),
        ),
      ),
    );
    if (next != null && context.mounted) onChanged(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // What the panel sets; the keyword has its own field.
    final count =
        query.characters.length +
        (query.scope == NovelSearchScope.all ? 0 : 1) +
        (query.sort == NovelSort.newest ? 0 : 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ContentSearchControl.rowWidth,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ContentSearchControl(
                      value: query.keyword,
                      hint: query.scope == NovelSearchScope.all
                          ? '搜索标题、作者或正文'
                          : '搜索${query.scope.label}',
                      expanded: true,
                      onSubmitted: (keyword) =>
                          onChanged(query.copyWith(keyword: keyword)),
                      filter: Builder(
                        builder: (button) => AppButton.icon(
                          tooltip: '筛选与排序',
                          selected: count > 0,
                          icon: Badge(
                            isLabelVisible: count > 0,
                            label: Text('$count'),
                            child: const Icon(AppIcons.filter),
                          ),
                          onPressed: () => _filter(context, button, ref),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          QuerySummary(
            padding: EdgeInsets.zero,
            clearTooltip: '清除小说筛选',
            status: total == null ? null : '$total 部',
            onClear: () => onChanged(const NovelQuery()),
            applied: [
              if (query.keyword.isNotEmpty)
                (
                  label: '“${query.keyword}”',
                  remove: () => onChanged(query.copyWith(keyword: '')),
                ),
              if (query.scope != NovelSearchScope.all)
                (
                  label: '只搜${query.scope.label}',
                  remove: () =>
                      onChanged(query.copyWith(scope: NovelSearchScope.all)),
                ),
              for (final character in query.characters)
                (
                  label: character.wire,
                  remove: () => onChanged(
                    query.copyWith(
                      characters: query.characters.difference({character}),
                    ),
                  ),
                ),
              if (query.sort != NovelSort.newest)
                (
                  label: query.sort.label,
                  remove: () =>
                      onChanged(query.copyWith(sort: NovelSort.newest)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NovelFilterPanel extends ConsumerStatefulWidget {
  const _NovelFilterPanel({
    super.key,
    required this.query,
    required this.onApply,
    required this.onClose,
  });
  final NovelQuery query;
  final ValueChanged<NovelQuery> onApply;
  final VoidCallback onClose;
  @override
  ConsumerState<_NovelFilterPanel> createState() => _NovelFilterPanelState();
}

class _NovelFilterPanelState extends ConsumerState<_NovelFilterPanel> {
  late NovelQuery _draft = widget.query;

  void _change(NovelQuery next) {
    setState(() => _draft = next);
  }

  @override
  Widget build(BuildContext context) {
    return AppFilterPanel(
      title: '筛选小说',
      onReset: () => _change(const NovelQuery()),
      onApply: () => widget.onApply(_draft),
      onClose: widget.onClose,
      sections: [
        AppFilterSection(
          title: '角色',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppChoice(
                    selected: _draft.characters.isEmpty,
                    onSelected: (_) => _change(_draft.copyWith(characters: {})),
                    label: const Text('全部角色'),
                  ),
                  for (final character in NovelCharacter.values)
                    MemberChoiceButton(
                      label: character.wire,
                      members: [character.wire],
                      selected: _draft.characters.contains(character),
                      onPressed: () => _change(
                        _draft.copyWith(
                          characters: _draft.characters.contains(character)
                              ? ({..._draft.characters}..remove(character))
                              : {..._draft.characters, character},
                        ),
                      ),
                    ),
                ],
              ),
              if (_draft.characters.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '同时包含所选角色',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        AppFilterSection(
          title: '搜索范围',
          child: AppSegments<NovelSearchScope>(
            values: NovelSearchScope.values,
            selected: _draft.scope,
            labelOf: (value) => value.label,
            onChanged: (value) => _change(_draft.copyWith(scope: value)),
          ),
        ),
        AppFilterSection(
          title: '排序',
          child: AppSegments<NovelSort>(
            values: NovelSort.values,
            selected: _draft.sort,
            labelOf: (value) => value.label,
            onChanged: (value) => _change(_draft.copyWith(sort: value)),
          ),
        ),
      ],
    );
  }
}

/// A novel as a card, after the archive site: who wrote it and when, who
/// it is about, a few lines of the text in an inset box, then the title
/// and its length. The box keeps one height, so a row of cards lines up.
class _NovelCard extends ConsumerWidget {
  const _NovelCard({super.key, required this.item});
  final NovelSummary item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final author = item.authorName.isEmpty ? '匿名作者' : item.authorName;
    final excerpt = theme.textTheme.bodyMedium?.copyWith(
      fontFamily: 'serif',
      fontFamilyFallback: const ['Songti SC', 'Noto Serif CJK SC'],
      height: 1.6,
      color: colors.onSurface.withValues(alpha: .8),
    );
    // Four lines of the excerpt, at the reader's text size.
    final box =
        MediaQuery.textScalerOf(context).scale(excerpt?.fontSize ?? 14) *
            1.6 *
            4 +
        24;
    return MediaCardSurface(
      onTap: () => openNovel(context, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.cardPadding,
              AppTokens.cardPadding,
              AppTokens.cardPadding,
              10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ContentAvatar(
                      name: item.authorName,
                      size: MediaQuery.textScalerOf(context).scale(32),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            item.createdAt == null
                                ? '豆瓣同人'
                                : formatNovelDate(
                                    item.createdAt!,
                                    includeTime: true,
                                  ),
                            style: muted,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (item.characters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  NovelCharacterTags(characters: item.characters),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.cardPadding,
            ),
            child: AppShape.clip(
              AppShape.inner(AppTokens.cardRadius, AppTokens.cardPadding),
              ColoredBox(
                color: colors.surfaceContainerHighest.withValues(alpha: .6),
                child: SizedBox(
                  height: box,
                  child: item.isR18
                      ? const _HiddenText()
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (item.images.isNotEmpty)
                              _Thumbnails(images: item.images.take(2)),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  item.excerpt.isEmpty
                                      ? '暂无预览文本'
                                      : item.excerpt.trim(),
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: excerpt,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.cardPadding,
              12,
              AppTokens.cardPadding,
              4,
            ),
            child: Text(
              item.title.isEmpty ? '无题' : item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          const Divider(
            height: 13,
            indent: AppTokens.cardPadding,
            endIndent: AppTokens.cardPadding,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.cardPadding,
              0,
              AppTokens.cardPadding - 8,
              8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    formatNovelCharCount(item.charCount),
                    style: muted,
                  ),
                ),
                // The whole card opens the novel; only the original post,
                // a different place, is a button of its own.
                if (item.isR18 && item.sourceUrl != null)
                  AppButton(
                    onPressed: () =>
                        openNovelSource(context, ref, item.sourceUrl!),
                    child: Text(
                      '查看原帖 ↗',
                      style: muted?.copyWith(color: colors.primary),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                    child: Text(
                      item.isR18 ? '作品信息 →' : '阅读全文 →',
                      style: muted?.copyWith(color: colors.primary),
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

/// Up to two pictures from the post, stacked down the box's leading edge.
/// Decorative: the card opens the novel, whose page shows them in full.
class _Thumbnails extends StatelessWidget {
  const _Thumbnails({required this.images});
  final Iterable<Uri> images;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        width: 88,
        child: Column(
          spacing: 1,
          children: [
            for (final uri in images)
              Expanded(
                child: Image(
                  image: MediaImagePolicy.preview(
                    uri,
                    logicalWidth: 88,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                  ),
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      ColoredBox(color: colors.surfaceContainerHigh),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where an R18 work's excerpt would be: the archive never serves its text,
/// so the box holds shapes of lines under a label, not words.
class _HiddenText extends StatelessWidget {
  const _HiddenText();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const widths = [.94, .8, .97, .62];
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final width in widths)
                FractionallySizedBox(
                  widthFactor: width,
                  child: Container(
                    height: 8,
                    decoration: ShapeDecoration(
                      color: colors.onSurfaceVariant.withValues(alpha: .14),
                      shape: AppShape.pill,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.surface.withValues(alpha: .9),
                shape: AppShape.pill,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Text(
                  '正文已遮挡',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
