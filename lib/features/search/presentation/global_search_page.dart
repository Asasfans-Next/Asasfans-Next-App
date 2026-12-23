import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_scroll_edge.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../../shared/widgets/sliver_content_masonry.dart';
import '../../content/application/content_providers.dart';
import '../../content/domain/dynamic_repository.dart';
import '../../content/domain/fanart_repository.dart';
import '../../content/presentation/dynamic_card.dart';
import '../../content/presentation/fanart_card.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../../core/time/calendar_time.dart';
import '../../calendar/presentation/calendar_event_widgets.dart';
import '../../content/presentation/fanart_detail_page.dart';
import '../../handoff/domain/return_context.dart';
import '../../library/presentation/library_pages.dart';
import '../../music/application/music_browse.dart';
import '../../music/application/music_providers.dart';
import '../../music/data/asfm_api.dart';
import '../../music/domain/music_track.dart';
import '../../music/presentation/music_browse_views.dart';
import '../../music/presentation/music_widgets.dart';
import '../../novels/application/novel_providers.dart';
import '../../novels/domain/novel_repository.dart';
import '../../novels/presentation/novel_reader_page.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/presentation/rule_filter_scope.dart';
import '../application/search_providers.dart';

/// One field over 二创, 动态, 小说, 曲库 and 日程: the first results of each,
/// in that order, each with a way on to its own channel. Videos are left
/// out: their index cannot search titles.
class GlobalSearchPage extends ConsumerStatefulWidget {
  const GlobalSearchPage({super.key});
  @override
  ConsumerState<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends ConsumerState<GlobalSearchPage> {
  final _field = TextEditingController();
  final _focus = FocusNode();

  /// Moves the one field between the top bar and the foot of the page as the
  /// window changes width, with its input and focus.
  final _fieldKey = GlobalKey();
  String _keyword = '';

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _search(String value) {
    final keyword = value.trim();
    if (keyword.isEmpty) return;
    if (keyword == _keyword) {
      // The same words again are a retry for each group that failed.
      for (final provider in <ProviderBase<AsyncValue<Object?>>>[
        searchCollectedProvider(keyword),
        searchFanartProvider(keyword),
        searchDynamicsProvider(keyword),
        searchNovelsProvider(keyword),
        searchEventsProvider(keyword),
        searchSongsProvider(keyword),
      ]) {
        // Only a group already read: reading one would start its search.
        if (ref.exists(provider) && ref.read(provider).hasError) {
          ref.invalidate(provider);
        }
      }
    }
    _field.text = keyword;
    // A recent search is tapped with the keyboard still up.
    _focus.unfocus();
    // The search goes ahead even when the history cannot be saved.
    unawaited(
      ref
          .read(recentSearchesProvider.notifier)
          .add(keyword)
          .catchError((Object _) {}),
    );
    setState(() => _keyword = keyword);
  }

  Future<void> _changeRecent(
    Future<void> Function(RecentSearches recent) change,
    String failure,
  ) async {
    final toast = captureAppToast(context);
    try {
      await change(ref.read(recentSearchesProvider.notifier));
    } on Object {
      toast(failure);
    }
  }

  void _clearRecent() =>
      unawaited(_changeRecent((recent) => recent.clear(), '最近搜索清空失败'));

  void _removeRecent(String keyword) =>
      unawaited(_changeRecent((recent) => recent.remove(keyword), '最近搜索删除失败'));

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentSearchesProvider);
    // Keep this page of songs while the group scrolls out of view.
    final songs = _keyword.isEmpty
        ? null
        : ref.watch(searchSongsProvider(_keyword));
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= AppTokens.expanded;
    final gutter = AppTokens.gutter(width);
    final field = AppSearchField(
      key: _fieldKey,
      controller: _field,
      focusNode: _focus,
      autofocus: true,
      hintText: '搜索二创、动态、小说、曲库和日程',
      onSubmitted: _search,
      onClear: () => setState(() => _keyword = ''),
    );
    // Esc leaves, as ⌘F / Ctrl+F came in, even from the search field;
    // while an input method is still composing, Esc is its own.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent ||
            event.logicalKey != LogicalKeyboardKey.escape ||
            _field.value.composing.isValid) {
          return KeyEventResult.ignored;
        }
        unawaited(Navigator.of(context).maybePop());
        return KeyEventResult.handled;
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: wide
            ? AppPageBar(
                titleIsControl: true,
                collapseOnScroll: false,
                controlExtent: math.max(
                  AppPageBar.controlHeight,
                  AppSegments.heightFor(context),
                ),
                title: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: field,
                  ),
                ),
              )
            : const AppPageBar(title: Text('搜索')),
        // Inside the body, so MediaQuery carries the page bar height.
        body: Builder(
          builder: (context) => Column(
            children: [
              // The list ends where the field below it begins, so nothing in
              // it is behind the field or the keyboard.
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaQuery.removePadding(
                      context: context,
                      removeBottom: !wide,
                      child: Builder(
                        builder: (context) => ListView(
                          padding: pageInsets(context, horizontal: gutter),
                          children: [
                            if (_keyword.isEmpty && recent.isNotEmpty)
                              _recent(context, recent),
                            if (_keyword.isNotEmpty) ...[
                              _CollectedResults(keyword: _keyword),
                              _FanartResults(keyword: _keyword),
                              _DynamicResults(keyword: _keyword),
                              _NovelResults(keyword: _keyword),
                              _SongResults(keyword: _keyword, songs: songs!),
                              _EventResults(keyword: _keyword),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (!wide)
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: AppScrollEdge(
                          side: AppScrollEdgeSide.bottom,
                          extent: 24,
                        ),
                      ),
                  ],
                ),
              ),
              if (!wide)
                AppToastKeepout(
                  child: SafeArea(
                    top: false,
                    minimum: EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
                    child: field,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recent(BuildContext context, List<String> recent) => _Reading(
    child: AppSection(
      header: '最近搜索',
      // Ends with the card, as a section's link does.
      headerTrailing: Transform.translate(
        offset: const Offset(14, 0),
        child: AppButton(onPressed: _clearRecent, child: const Text('清空')),
      ),
      children: [
        for (final item in recent)
          AppSwipeActions(
            key: ValueKey(item),
            enabled: AppTokens.touch(context),
            actions: [
              AppSwipeAction(
                label: '删除',
                icon: AppIcons.delete,
                destructive: true,
                onTrigger: () => _removeRecent(item),
              ),
            ],
            child: AppRow(
              leading: const Icon(AppIcons.history),
              title: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: AppButton.icon(
                tooltip: '删除 $item',
                onPressed: () => _removeRecent(item),
                icon: const Icon(AppIcons.close, size: 18),
              ),
              onTap: () => _search(item),
            ),
          ),
      ],
    ),
  );
}

/// Rows and text keep to a readable width, from the page's start.
class _Reading extends StatelessWidget {
  const _Reading({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppTokens.readingWidth),
      child: child,
    ),
  );
}

/// A source's heading, how many it found and the way on, over its results.
class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.value,
    required this.loading,
    required this.builder,
    required this.onRetry,
    this.count,
    this.countLabel,
    this.onAll,
  });
  final String title;
  final AsyncValue<Object?> value;

  /// Stands in the shape of the results until they arrive.
  final Widget loading;
  final Widget Function() builder;
  final VoidCallback onRetry;
  final int? count;

  /// In place of [count], when what was found is only the first of more.
  final String? countLabel;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: title,
          caption: countLabel ?? (count == null ? null : '$count'),
          action: onAll == null ? null : '查看全部',
          onAction: onAll,
        ),
        const SizedBox(height: 4),
        AppFadeSwitcher(
          phase: asyncPhase(value),
          child: switch (value) {
            AsyncValue(hasValue: true) => builder(),
            AsyncValue(:final error?) => _Reading(
              child: AppCard(
                padding: EdgeInsets.zero,
                child: AppError(
                  compact: true,
                  message: error is ApiFailure ? error.message : '暂时无法搜索',
                  failure: error is ApiFailure ? error : null,
                  onRetry: onRetry,
                ),
              ),
            ),
            _ => loading,
          },
        ),
      ],
    ),
  );
}

class _Nothing extends StatelessWidget {
  const _Nothing();
  @override
  Widget build(BuildContext context) => const _Reading(
    child: AppCard(
      padding: EdgeInsets.zero,
      child: AppEmpty(compact: true, icon: AppIcons.noResults, title: '没有找到'),
    ),
  );
}

class _FanartResults extends ConsumerWidget {
  const _FanartResults({required this.keyword});
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(searchFanartProvider(keyword));
    return _Group(
      title: '二创',
      value: page,
      loading: _WorkTiles(
        builder: (columns) => [
          for (var i = 0; i < columns; i++)
            const AspectRatio(
              aspectRatio: AppTokens.artworkRatio,
              child: AppLoading.box(
                height: double.infinity,
                radius: AppTokens.cardRadius,
              ),
            ),
        ],
      ),
      count: page.valueOrNull?.total,
      onRetry: () => ref.invalidate(searchFanartProvider(keyword)),
      onAll: () {
        unawaited(
          ref
              .read(fanartFeedControllerProvider(ContentChannel.fanart))
              .applyQuery(FanartQuery(keyword: keyword)),
        );
        context.go('/content/${ContentChannel.fanart.slug}');
      },
      builder: () => RuleFilterScope(
        items: page.requireValue.items,
        subjectOf: RuleSubjects.fanart,
        builder: (visible) {
          if (visible.items.isEmpty) return const _Nothing();
          return _WorkTiles(
            builder: (columns) => [
              for (final item in visible.items.take(columns * 2))
                FanartCard(
                  key: ValueKey(item.identity),
                  item: item,
                  uniform: true,
                  onTap: () => openFanart(context, ref, item),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Equal tiles, as many columns as the width holds.
class _WorkTiles extends StatelessWidget {
  const _WorkTiles({required this.builder});
  final List<Widget> Function(int columns) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final gap = SliverContentMasonry.spacingFor(width);
      final columns = SliverContentMasonry.columnsFor(
        width,
        MediaQuery.textScalerOf(context),
        maxColumns: 6,
      );
      // The full width, so a few results still start at the page's edge.
      return SizedBox(
        width: width,
        child: Wrap(
          spacing: gap,
          runSpacing: gap + 4,
          children: [
            for (final tile in builder(columns))
              SizedBox(
                width: (width - gap * (columns - 1)) / columns,
                child: tile,
              ),
          ],
        ),
      );
    },
  );
}

class _DynamicResults extends ConsumerWidget {
  const _DynamicResults({required this.keyword});
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(searchDynamicsProvider(keyword));
    return _Group(
      title: '动态',
      value: page,
      loading: const _Reading(child: AppLoading.cards(itemCount: 2)),
      count: page.valueOrNull?.total,
      onRetry: () => ref.invalidate(searchDynamicsProvider(keyword)),
      onAll: () {
        unawaited(
          ref
              .read(dynamicFeedControllerProvider)
              .applyQuery(DynamicQuery(keyword: keyword)),
        );
        context.go('/content/${ContentChannel.dynamics.slug}');
      },
      builder: () => RuleFilterScope(
        items: page.requireValue.items,
        subjectOf: RuleSubjects.dynamic,
        builder: (visible) {
          if (visible.items.isEmpty) return const _Nothing();
          return _Reading(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppTokens.itemGap,
              children: [
                for (final post in visible.items.take(3))
                  DynamicCard(
                    key: ValueKey(post.identity),
                    post: post,
                    returnTo: ReturnTarget.today,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NovelResults extends ConsumerWidget {
  const _NovelResults({required this.keyword});
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(searchNovelsProvider(keyword));
    final theme = Theme.of(context);
    return _Group(
      title: '小说',
      value: page,
      loading: const _Reading(child: AppLoading.list(itemCount: 3)),
      count: page.valueOrNull?.total,
      onRetry: () => ref.invalidate(searchNovelsProvider(keyword)),
      onAll: () {
        unawaited(
          ref
              .read(novelFeedControllerProvider)
              .applyQuery(NovelQuery(keyword: keyword)),
        );
        context.go('/content/${ContentChannel.novels.slug}');
      },
      builder: () {
        final items = page.requireValue.items;
        if (items.isEmpty) return const _Nothing();
        return _Reading(
          child: AppSection(
            children: [
              for (final item in items.take(5))
                AppRow(
                  onTap: () => openNovel(context, item),
                  title: Text.rich(
                    keywordMarks(
                      item.title.isEmpty ? '无题' : item.title,
                      keyword,
                      TextStyle(color: theme.colorScheme.primary),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      item.authorName.isEmpty ? '匿名作者' : item.authorName,
                      if (item.charCount > 0)
                        formatNovelCharCount(item.charCount),
                      if (item.characters.isNotEmpty)
                        item.characters.map((c) => c.wire).join('、'),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                  showChevron: true,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SongResults extends ConsumerWidget {
  const _SongResults({required this.keyword, required this.songs});
  final AsyncValue<FmPage<MusicTrack>> songs;
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    return _Group(
      title: '曲库',
      value: songs,
      loading: const AppLoading.list(itemCount: 3),
      count: songs.valueOrNull?.total,
      onRetry: () => ref.invalidate(searchSongsProvider(keyword)),
      onAll: () => openMusicSection(
        context,
        ref,
        MusicSection.songs,
        songs: (
          q: keyword,
          scope: 'all',
          allMembers: false,
          members: '',
          year: null,
          sort: 'newest',
          graduated: true,
          versionType: null,
          language: null,
          genre: null,
          mood: null,
          singing: null,
          source: null,
          playableOnly: false,
          biliOnly: false,
          lyricsOnly: false,
          studioOnly: false,
          sungOnly: false,
        ),
      ),
      builder: () {
        final tracks = songs.requireValue.items;
        if (tracks.isEmpty) return const _Nothing();
        return musicSongGroup([
          for (final (index, track) in tracks.indexed)
            MusicSongTile(
              track: track,
              keyword: keyword,
              selected: track.id == currentId,
              onPlay: () => unawaited(
                ref
                    .read(musicAudioHandlerProvider)
                    .playTracks(tracks, start: index),
              ),
            ),
        ]);
      },
    );
  }
}

/// Calendar events kept on the device, latest first: a few, then all of
/// what was found on request.
class _EventResults extends ConsumerStatefulWidget {
  const _EventResults({required this.keyword});
  final String keyword;
  @override
  ConsumerState<_EventResults> createState() => _EventResultsState();
}

class _EventResultsState extends ConsumerState<_EventResults> {
  static const _few = 6;
  bool _all = false;

  static int _year(CalendarEvent event) =>
      CalendarTime.dayOf(event.start, allDay: event.allDay).year;

  @override
  void didUpdateWidget(_EventResults old) {
    super.didUpdateWidget(old);
    if (old.keyword != widget.keyword) _all = false;
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(searchEventsProvider(widget.keyword));
    final found = events.valueOrNull?.length;
    return _Group(
      title: '日程',
      value: events,
      loading: const _Reading(child: AppLoading.list(itemCount: 3)),
      count: found,
      countLabel: found == searchEventLimit ? '$found+' : null,
      onRetry: () => ref.invalidate(searchEventsProvider(widget.keyword)),
      builder: () {
        final list = events.requireValue;
        if (list.isEmpty) return const _Nothing();
        final now = ref.watch(currentTimeProvider)();
        final today = ref.watch(localDateProvider);
        final shown = _all ? list : list.take(_few).toList();
        return _Reading(
          child: AppCard(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Another year than this one is named once, over its
                // events, so every row keeps the same short date.
                for (final (index, event) in shown.indexed) ...[
                  if (_year(event) case final year
                      when index == 0
                          ? year != today.year
                          : year != _year(shown[index - 1]))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
                      child: Text(
                        '$year 年',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ),
                  CalendarAgendaRow(
                    event: event,
                    keyword: widget.keyword,
                    showDay: true,
                    today: today,
                    now: now,
                  ),
                ],
                if (shown.length < list.length)
                  AppButton(
                    onPressed: () => setState(() => _all = true),
                    child: Text('显示全部 ${list.length} 场'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// What the user kept that matches, first, as it is on the device; nothing
/// at all when nothing kept matches.
class _CollectedResults extends ConsumerStatefulWidget {
  const _CollectedResults({required this.keyword});
  final String keyword;
  @override
  ConsumerState<_CollectedResults> createState() => _CollectedResultsState();
}

class _CollectedResultsState extends ConsumerState<_CollectedResults> {
  static const _few = 4;
  bool _all = false;

  @override
  void didUpdateWidget(_CollectedResults old) {
    super.didUpdateWidget(old);
    if (old.keyword != widget.keyword) _all = false;
  }

  @override
  Widget build(BuildContext context) {
    final found = ref.watch(searchCollectedProvider(widget.keyword));
    if (found.valueOrNull?.isEmpty ?? found.isLoading) {
      return const SizedBox.shrink();
    }
    return _Group(
      title: '我的收藏',
      value: found,
      // Nothing is shown until something kept is known to match.
      loading: const SizedBox.shrink(),
      count: found.valueOrNull?.length,
      onRetry: () => ref.invalidate(searchCollectedProvider(widget.keyword)),
      builder: () {
        final list = found.requireValue;
        final shown = _all ? list : list.take(_few).toList();
        return _Reading(
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (:record, :folder) in shown)
                  LibraryRecordTile(
                    entry: record,
                    detail: folder,
                    keyword: widget.keyword,
                  ),
                if (shown.length < list.length)
                  AppButton(
                    onPressed: () => setState(() => _all = true),
                    child: Text('显示全部 ${list.length} 条'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
