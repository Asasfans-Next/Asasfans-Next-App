import 'dart:async';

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
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../../shared/widgets/retry_button.dart';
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
import '../../library/application/content_snapshots.dart';
import '../../library/presentation/content_actions.dart';
import '../../library/presentation/library_pages.dart';
import '../../music/application/music_providers.dart';
import '../../music/presentation/music_widgets.dart';
import '../../novels/application/novel_providers.dart';
import '../../novels/domain/novel_repository.dart';
import '../../novels/presentation/novel_reader_page.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/presentation/rule_filter_scope.dart';
import '../application/search_providers.dart';

/// One field over 二创, 动态, 小说, 歌回 and 日程: the first results of each,
/// in that order, each with a way on to its own channel. Videos are left
/// out: their index cannot search titles.
class GlobalSearchPage extends ConsumerStatefulWidget {
  const GlobalSearchPage({super.key});
  @override
  ConsumerState<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends ConsumerState<GlobalSearchPage> {
  final _field = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _field.dispose();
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
      ]) {
        // Only a group already read: reading one would start its search.
        if (ref.exists(provider) && ref.read(provider).hasError) {
          ref.invalidate(provider);
        }
      }
      // 歌回 reads the song list; its retry reads that again too.
      if (ref.exists(musicCatalogProvider) &&
          ref.read(musicCatalogProvider).hasError) {
        ref.invalidate(musicCatalogProvider);
      }
    }
    _field.text = keyword;
    // The search goes ahead even when the history cannot be saved.
    unawaited(
      ref
          .read(recentSearchesProvider.notifier)
          .add(keyword)
          .catchError((Object _) {}),
    );
    setState(() => _keyword = keyword);
  }

  Future<void> _clearRecent() async {
    try {
      await ref.read(recentSearchesProvider.notifier).clear();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('最近搜索清除失败')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentSearchesProvider);
    final theme = Theme.of(context);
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
        appBar: const AppPageBar(title: Text('搜索')),
        body: Builder(
          builder: (context) => ListView(
            padding: pageInsets(context, top: 12, bottom: 32),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: TextField(
                    controller: _field,
                    autofocus: true,
                    maxLength: 200,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: '搜索二创、动态、小说、歌回和日程',
                      filled: true,
                      counterText: '',
                      prefixIcon: const Icon(AppIcons.search, size: 20),
                      suffixIcon: _field.text.isEmpty
                          ? null
                          : AppButton.icon(
                              tooltip: '清除搜索',
                              icon: const Icon(AppIcons.close, size: 18),
                              onPressed: () => setState(() {
                                _field.clear();
                                _keyword = '';
                              }),
                            ),
                      // A pill, as every search field is.
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(999),
                        ),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_keyword.isEmpty && recent.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text('最近搜索', style: theme.textTheme.titleSmall),
                    ),
                    AppButton(onPressed: _clearRecent, child: const Text('清除')),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in recent)
                      AppChoice(
                        label: Text(item),
                        selected: false,
                        onSelected: (_) => _search(item),
                      ),
                  ],
                ),
              ],
              if (_keyword.isNotEmpty) ...[
                _CollectedResults(keyword: _keyword),
                _FanartResults(keyword: _keyword),
                _DynamicResults(keyword: _keyword),
                _NovelResults(keyword: _keyword),
                _SongResults(keyword: _keyword),
                _EventResults(keyword: _keyword),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A source's heading, how many it found and the way on, over its results.
class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.value,
    required this.builder,
    required this.onRetry,
    this.count,
    this.countLabel,
    this.onAll,
  });
  final String title;
  final AsyncValue<Object?> value;
  final Widget Function() builder;
  final VoidCallback onRetry;
  final int? count;

  /// In place of [count], when what was found is only the first of more.
  final String? countLabel;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            title: title,
            caption: countLabel ?? (count == null ? null : '$count'),
            action: onAll == null ? null : '查看全部',
            onAction: onAll,
          ),
          AppFadeSwitcher(
            phase: asyncPhase(value),
            child: switch (value) {
              AsyncValue(hasValue: true) => builder(),
              AsyncValue(:final error?) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        error is ApiFailure ? error.message : '暂时无法搜索',
                        style: muted,
                      ),
                    ),
                    RetryButton(
                      failure: error is ApiFailure ? error : null,
                      onRetry: onRetry,
                    ),
                  ],
                ),
              ),
              _ => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      '没有找到',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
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
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final gap = SliverContentMasonry.spacingFor(width);
              final columns = SliverContentMasonry.columnsFor(
                width,
                MediaQuery.textScalerOf(context),
                maxColumns: 6,
              );
              final tile = (width - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap + 4,
                children: [
                  for (final item in visible.items.take(columns * 2))
                    SizedBox(
                      width: tile,
                      child: FanartCard(
                        key: ValueKey(item.identity),
                        item: item,
                        uniform: true,
                        onLongPress: () => showContentActions(
                          context,
                          ContentSnapshots.fanart(item),
                        ),
                        onTap: () => openFanart(context, ref, item),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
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
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final post in visible.items.take(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DynamicCard(
                        key: ValueKey(post.identity),
                        post: post,
                        returnTo: ReturnTarget.today,
                      ),
                    ),
                ],
              ),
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
        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final item in items.take(5))
                    ListTile(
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
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SongResults extends ConsumerWidget {
  const _SongResults({required this.keyword});
  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(searchSongsProvider(keyword));
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    return _Group(
      title: '歌回',
      value: songs,
      count: songs.valueOrNull?.length,
      onRetry: () => ref.invalidate(musicCatalogProvider),
      onAll: () {
        ref.read(musicKeywordRequestProvider.notifier).state = keyword;
        context.go('/music');
      },
      builder: () {
        final tracks = songs.requireValue;
        if (tracks.isEmpty) return const _Nothing();
        final shown = tracks.take(5).toList();
        return musicSongGroup([
          for (final (index, track) in shown.indexed)
            MusicSongTile(
              track: track,
              keyword: keyword,
              selected: track.id == currentId,
              // On through every match, as the music page plays.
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
      count: found,
      countLabel: found == searchEventLimit ? '$found+' : null,
      onRetry: () => ref.invalidate(searchEventsProvider(widget.keyword)),
      builder: () {
        final list = events.requireValue;
        if (list.isEmpty) return const _Nothing();
        final now = ref.watch(currentTimeProvider)();
        final today = ref.watch(localDateProvider);
        final shown = _all ? list : list.take(_few).toList();
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTokens.readingWidth),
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
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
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
      count: found.valueOrNull?.length,
      onRetry: () => ref.invalidate(searchCollectedProvider(widget.keyword)),
      builder: () {
        final list = found.requireValue;
        final shown = _all ? list : list.take(_few).toList();
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTokens.readingWidth),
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
          ),
        );
      },
    );
  }
}
