import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../../core/domain/content_identity.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/presentation/fanart_image_viewer.dart';
import '../../handoff/application/handoff_providers.dart';
import '../../handoff/domain/return_context.dart';
import '../../library/domain/library_models.dart';
import '../../library/presentation/library_common.dart';
import '../data/collection_repository.dart';
import '../domain/fanart_collection.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';

class FanartCollectionPage extends ConsumerStatefulWidget {
  const FanartCollectionPage({required this.collectionId, super.key});
  final String collectionId;

  @override
  ConsumerState<FanartCollectionPage> createState() =>
      _FanartCollectionPageState();
}

class _FanartCollectionPageState extends ConsumerState<FanartCollectionPage> {
  String _group = '';
  String _query = '';
  // Kept here: a failed refresh replaces the list, field included, and the
  // words must come back with it.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh(BuildContext context) async {
    final toast = captureAppToast(context);
    final provider = collectionProvider(widget.collectionId);
    ref.invalidate(provider);
    try {
      await ref.read(provider.future);
    } on Object {
      if (!context.mounted) return;
      toast('专题刷新失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(collectionProvider(widget.collectionId));
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('活动专题')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final padding = pageInsets(
            context,
            horizontal: AppTokens.gutter(constraints.maxWidth),
          );
          return state.when(
            // A failed refresh keeps what was loaded, as the feeds do.
            skipError: true,
            loading: () => SingleChildScrollView(
              padding: padding,
              child: const AppLoading.cards(),
            ),
            error: (error, _) => AppError(
              message: error is ApiFailure ? error.message : '专题加载失败',
              failure: error is ApiFailure ? error : null,
              onRetry: () =>
                  ref.invalidate(collectionProvider(widget.collectionId)),
            ),
            data: (collection) => _content(
              context,
              collection,
              padding,
              constraints.maxWidth - padding.horizontal,
            ),
          );
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    FanartCollection collection,
    EdgeInsets padding,
    double width,
  ) {
    final theme = Theme.of(context);
    final columns = width >= AppTokens.expanded
        ? 3
        : width >= AppTokens.medium
        ? 2
        : 1;
    final entries = collection.filteredEntries(group: _group, query: _query);
    Widget reading(Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppTokens.readingWidth),
      child: child,
    );
    return RefreshIndicator(
      edgeOffset: padding.top,
      onRefresh: () => _refresh(context),
      child: CustomScrollView(
        key: PageStorageKey('collection-${collection.id}'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: padding.copyWith(bottom: AppTokens.itemGap),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(collection.title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  reading(
                    _CollectionInfo(
                      collection: collection,
                      onOpenSource: () => _openCollectionLink(
                        context,
                        ref,
                        collection.id,
                        collection.sourceUrl,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final group in ['', ...collection.groups])
                        AppChoice(
                          label: Text(group.isEmpty ? '全部' : group),
                          selected: _group == group,
                          onSelected: (_) => setState(() => _group = group),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  reading(
                    AppSearchField(
                      controller: _search,
                      hintText: '搜索物料或作者',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '物料 ${entries.length}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (entries.isEmpty)
            SliverPadding(
              padding: EdgeInsets.only(bottom: padding.bottom),
              sliver: const SliverToBoxAdapter(
                child: AppEmpty(icon: AppIcons.noResults, title: '没有找到相关物料'),
              ),
            )
          else
            SliverPadding(
              padding: padding.copyWith(top: 0),
              sliver: SliverMasonryGrid.count(
                crossAxisCount: columns,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childCount: entries.length,
                itemBuilder: (context, index) => _CollectionCard(
                  key: ValueKey('${entries[index].id}:$_group'),
                  collectionId: collection.id,
                  entry: entries[index],
                  group: _group,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// When and where, and whose post the works were gathered from.
class _CollectionInfo extends StatelessWidget {
  const _CollectionInfo({required this.collection, required this.onOpenSource});
  final FanartCollection collection;
  final VoidCallback onOpenSource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTokens.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  collection.dates,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
                Text(collection.venue, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          const Divider(height: 1, indent: AppTokens.cardPadding),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                const ToneBadge(
                  icon: AppIcons.collectionCover,
                  member: '嘉然',
                  size: 40,
                ),
                const SizedBox(width: AppTokens.rowLeadingGap),
                Expanded(
                  child: Text(
                    collection.sourceAuthor,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                AppButton.withIcon(
                  tonal: true,
                  onPressed: onOpenSource,
                  icon: const Icon(AppIcons.externalLink, size: 18),
                  label: const Text('查看原帖'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectionCard extends ConsumerStatefulWidget {
  const _CollectionCard({
    required this.collectionId,
    required this.entry,
    required this.group,
    super.key,
  });

  final String collectionId;
  final FanartCollectionEntry entry;
  final String group;

  @override
  ConsumerState<_CollectionCard> createState() => _CollectionCardState();
}

class _CollectionCardState extends ConsumerState<_CollectionCard> {
  int _selected = 0;

  @override
  void didUpdateWidget(_CollectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry != oldWidget.entry) _selected = 0;
  }

  void _openImages(List<Uri> images, {ImageProvider? shown}) {
    pushRootPage<void>(
      context,
      FanartImageViewer(
        images: images,
        initial: _selected,
        preview: shown,
        onOpenOriginal: (url) =>
            _openCollectionLink(context, ref, widget.collectionId, url),
      ),
      transition: AppRootTransition.viewer,
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final images = entry.galleryImages(widget.group);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Concentric with the card's corners.
    final inner = AppShape.inner(AppTokens.cardRadius, AppTokens.cardPadding);
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.cardPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  entry.groups.join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                  ),
                ),
                Text(entry.title, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          if (images.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.cardPadding,
              ),
              child: _picture(context, images, inner),
            ),
            if (images.length > 1) _thumbs(context, images),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.cardPadding,
              12,
              AppTokens.cardPadding,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.summary.isNotEmpty) ...[
                  Text(entry.summary),
                  const SizedBox(height: 12),
                ],
                if (entry.authorUid == null)
                  Text(
                    entry.author,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  AppButton(
                    tonal: true,
                    onPressed: () => _openCollectionLink(
                      context,
                      ref,
                      widget.collectionId,
                      Uri.https('space.bilibili.com', '/${entry.authorUid}'),
                    ),
                    child: Text(entry.author),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (images.isNotEmpty)
                      AppButton.withIcon(
                        tonal: true,
                        onPressed: () => _openImages(images),
                        icon: const Icon(AppIcons.enlargeImage),
                        label: const Text('查看大图'),
                      ),
                    AppButton.withIcon(
                      tonal: true,
                      onPressed: () => openContentSource(
                        context,
                        ref,
                        ContentSnapshot(
                          identity: ContentIdentity(
                            source: entry.isVideo
                                ? ContentSource.bilibiliVideo
                                : ContentSource.bilibiliDynamic,
                            value: entry.id,
                          ),
                          title: entry.title,
                          body: entry.summary,
                          authorName: entry.author,
                          authorId: entry.authorUid ?? '',
                          images: entry.images,
                          kind: entry.isVideo
                              ? LibraryMediaKind.video
                              : LibraryMediaKind.image,
                        ),
                        url: entry.sourceUrl,
                        returnTo: ReturnTarget.contentChannel,
                        channel: 'fanart',
                        query: {'collectionId': widget.collectionId},
                      ),
                      icon: const Icon(AppIcons.externalLink),
                      label: Text(entry.isVideo ? '看原视频' : '看原动态'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context, List<Uri> images, double radius) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final shown = MediaImagePolicy.preview(
          images[_selected],
          logicalWidth: constraints.maxWidth - 24,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
        return AppPressable(
          radius: radius,
          onTap: () => _openImages(images, shown: shown),
          child: Semantics(
            button: true,
            label: '放大查看${widget.entry.title}，第 ${_selected + 1} 张',
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: AppShape.clip(
                radius,
                ColoredBox(
                  color: colors.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Image(
                      image: shown,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Center(child: Text('图片加载失败')),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _thumbs(BuildContext context, List<Uri> images) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppTokens.cardPadding,
          12,
          AppTokens.cardPadding,
          4,
        ),
        itemCount: images.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => Semantics(
          selected: index == _selected,
          button: true,
          label: '第 ${index + 1} 张',
          child: AppPressable(
            radius: AppTokens.smallRadius,
            onTap: () => setState(() => _selected = index),
            child: Container(
              width: 56,
              padding: const EdgeInsets.all(3),
              decoration: ShapeDecoration(
                shape: AppShape.border(
                  AppTokens.smallRadius,
                  side: BorderSide(
                    color: index == _selected
                        ? colors.primary
                        : colors.outlineVariant,
                    width: 2,
                  ),
                ),
              ),
              child: Image(
                image: MediaImagePolicy.preview(
                  images[index],
                  logicalWidth: 46,
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                ),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Icon(AppIcons.imageError, size: 20),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openCollectionLink(
  BuildContext context,
  WidgetRef ref,
  String collectionId,
  Uri url,
) async {
  final toast = captureAppToast(context);
  final result = await ref
      .read(handoffCoordinatorProvider)
      .open(
        url: url,
        target: ReturnTarget.contentChannel,
        channel: 'fanart',
        query: {'collectionId': collectionId},
      );
  if (!result.accepted && result.outcome != HandoffOutcome.duplicate) {
    toast('无法打开链接');
  }
}
