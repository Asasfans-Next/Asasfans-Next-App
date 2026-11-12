import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../content/presentation/content_images.dart';
import '../../content/presentation/content_search_control.dart';
import '../../library/application/library_providers.dart';
import '../application/music_providers.dart';
import '../data/music_catalog_repository.dart';
import '../domain/music_track.dart';
import 'music_widgets.dart';

/// What the catalogue is narrowed to: singers together, a year, a title.
class MusicQuery {
  const MusicQuery({
    this.keyword = '',
    this.members = const {},
    this.year,
    this.oldest = false,
    this.ranked = false,
  });
  final String keyword;
  final Set<String> members;
  final int? year;
  final bool oldest;

  /// Songs merged by title, the most often sung first.
  final bool ranked;

  MusicQuery copyWith({
    String? keyword,
    Set<String>? members,
    int? year,
    bool clearYear = false,
    bool? oldest,
    bool? ranked,
  }) => MusicQuery(
    keyword: keyword ?? this.keyword,
    members: members ?? this.members,
    year: clearYear ? null : year ?? this.year,
    oldest: oldest ?? this.oldest,
    ranked: ranked ?? this.ranked,
  );

  bool matches(MusicTrack track) =>
      (keyword.isEmpty ||
          track.title.toLowerCase().contains(keyword.toLowerCase())) &&
      members.every(track.members.contains) &&
      (year == null || track.date.year == year);
}

/// Members as the dynamics filter lists them. Those who have left wait
/// behind 更多成员, including their songs.
const _members = ['嘉然', '贝拉', '乃琳', '心宜', '思诺'];
const _moreMembers = ['向晚', '珈乐'];

class MusicPage extends ConsumerStatefulWidget {
  const MusicPage({super.key});
  @override
  ConsumerState<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends ConsumerState<MusicPage> {
  var _query = const MusicQuery();
  bool get _moreOpen => ref.read(musicMoreMembersProvider);
  bool? _shownMore;

  /// Filtering 5,000 songs is cheap, but not on every rebuild.
  MusicCatalog? _catalog;
  MusicQuery? _shownQuery;
  List<MusicTrack> _shown = const [];
  List<MusicTitle> _titles = const [];
  MusicTally? _tally;

  void _apply(MusicQuery query) => setState(() => _query = query);

  /// A title left by a global search's 查看全部, taken up once.
  void _takeKeyword(String? keyword) {
    if (keyword == null) return;
    _query = MusicQuery(keyword: keyword);
    Future.microtask(
      () => ref.read(musicKeywordRequestProvider.notifier).state = null,
    );
  }

  @override
  void initState() {
    super.initState();
    _takeKeyword(ref.read(musicKeywordRequestProvider));
  }

  void _filter(MusicCatalog catalog) {
    if (identical(catalog, _catalog) &&
        identical(_query, _shownQuery) &&
        _shownMore == _moreOpen) {
      return;
    }
    _catalog = catalog;
    _shownQuery = _query;
    _shownMore = _moreOpen;
    // Newest day first; within a day, the catalogue's own order.
    _shown = [
      for (final session in musicSessions(
        catalog.tracks.where(
          (track) =>
              (_moreOpen || !track.hasMoreMembers) && _query.matches(track),
        ),
        oldest: _query.oldest,
      ))
        ...session.tracks,
    ];
    _titles = _query.ranked ? musicTitles(_shown) : const [];
    _tally = _query.ranked ? musicTally(_shown) : null;
  }

  Future<void> _toggleMore() async {
    if (!_moreOpen && !await confirmMoreMembers(context)) return;
    if (!mounted) return;
    setState(() {
      ref.read(musicMoreMembersProvider.notifier).state = !_moreOpen;
      if (!_moreOpen) {
        _query = _query.copyWith(
          members: _query.members.difference(_moreMembers.toSet()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      musicKeywordRequestProvider,
      (_, keyword) => setState(() => _takeKeyword(keyword)),
    );
    final catalog = ref.watch(musicCatalogProvider);
    ref.watch(musicMoreMembersProvider);
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final kept = ref.watch(musicFavoriteIdsProvider).valueOrNull?.length;
    final downloaded = ref.watch(
      musicDownloadsProvider.select((d) => d.loaded ? d.items.length : null),
    );
    final theme = Theme.of(context);
    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = AppTokens.gutter(constraints.maxWidth);
          final narrow = constraints.maxWidth < 600;
          final value = catalog.valueOrNull;
          if (value != null) _filter(value);
          final header = Padding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              MediaQuery.paddingOf(context).top + 16,
              gutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RootHeading(
                  title: '音乐',
                  actions: [
                    AppButton.withIcon(
                      onPressed: () => context.go('/music/favorites'),
                      icon: const Icon(Icons.favorite_rounded, size: 18),
                      label: Text(
                        [narrow ? '收藏' : '收藏的歌', ?kept?.toString()].join(' '),
                      ),
                    ),
                    if (narrow)
                      AppButton.icon(
                        tooltip: '最近播放',
                        onPressed: () => context.go('/music/recent'),
                        icon: const Icon(Icons.history_rounded),
                      )
                    else
                      AppButton.withIcon(
                        onPressed: () => context.go('/music/recent'),
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: const Text('最近播放'),
                      ),
                    if (narrow)
                      AppButton.icon(
                        tooltip: '已下载',
                        onPressed: () => context.go('/music/downloads'),
                        icon: const Icon(Icons.download_done_rounded),
                      )
                    else
                      AppButton.withIcon(
                        onPressed: () => context.go('/music/downloads'),
                        icon: const Icon(Icons.download_done_rounded, size: 18),
                        label: Text(['已下载', ?downloaded?.toString()].join(' ')),
                      ),
                    MusicStudioButton(compact: narrow),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: ContentSearchControl.rowWidth,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: ContentSearchControl(
                        value: _query.keyword,
                        hint: '搜索歌名',
                        expanded: true,
                        onSubmitted: (keyword) =>
                            _apply(_query.copyWith(keyword: keyword)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
          bool sang(String member) =>
              value?.tracks.any((t) => t.members.contains(member)) ?? true;
          final hidden = _moreMembers.where(sang).toList();
          Widget member(String name) => MemberChoiceButton(
            label: name,
            members: [name],
            selected: _query.members.contains(name),
            onPressed: () => _apply(
              _query.copyWith(
                members: _query.members.contains(name)
                    ? ({..._query.members}..remove(name))
                    : {..._query.members, name},
              ),
            ),
          );
          final members = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: Row(
              spacing: 8,
              children: [
                for (final name in _members.where(sang)) member(name),
                if (_moreOpen)
                  for (final name in hidden) member(name),
                if (hidden.isNotEmpty)
                  AppButton(
                    onPressed: _toggleMore,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_moreOpen ? '收起' : '更多成员'),
                        const SizedBox(width: 2),
                        AnimatedRotation(
                          turns: _moreOpen ? .5 : 0,
                          duration: appMotion(context, AppTokens.controlMotion),
                          child: const Icon(Icons.expand_more_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
          final years = _years(value);
          final sectionHeader = Padding(
            padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The year and order stay beside the title while they fit;
                // large text moves them under it rather than hiding it.
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: _query.keyword.isEmpty ? '歌曲' : '搜索结果',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            if (value != null)
                              TextSpan(
                                text: _query.ranked
                                    ? '  ${_titles.length} 首歌'
                                    : '  ${_shown.length} 首',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: AppTheme.tabular,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Wrap(
                        children: [
                          MenuAnchor(
                            menuChildren: [
                              for (final year in [null, ...years])
                                MenuItemButton(
                                  trailingIcon: year == _query.year
                                      ? const Icon(Icons.check_rounded, size: 18)
                                      : null,
                                  onPressed: () => _apply(
                                    year == null
                                        ? _query.copyWith(clearYear: true)
                                        : _query.copyWith(year: year),
                                  ),
                                  child: Text(
                                    year == null ? '全部年份' : '$year 年',
                                  ),
                                ),
                            ],
                            builder: (context, menu, _) => AppButton(
                              selected: _query.year != null,
                              onPressed: years.isEmpty
                                  ? null
                                  : () => menu.isOpen
                                        ? menu.close()
                                        : menu.open(),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _query.year == null
                                        ? '全部年份'
                                        : '${_query.year} 年',
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(Icons.expand_more_rounded, size: 18),
                                ],
                              ),
                            ),
                          ),
                          if (!_query.ranked)
                            AppButton.withIcon(
                              onPressed: () => _apply(
                                _query.copyWith(oldest: !_query.oldest),
                              ),
                              icon: const Icon(Icons.swap_vert_rounded),
                              label: Text(_query.oldest ? '最早在前' : '最新在前'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton.withIcon(
                      tonal: true,
                      onPressed: _shown.isEmpty
                          ? null
                          : () => ref
                                .read(musicAudioHandlerProvider)
                                .playTracks(_shown, shuffle: true),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('随机播放'),
                    ),
                    AppButton.withIcon(
                      tonal: true,
                      selected: _query.ranked,
                      onPressed: () =>
                          _apply(_query.copyWith(ranked: !_query.ranked)),
                      icon: const Icon(Icons.leaderboard_rounded),
                      label: const Text('唱得最多'),
                    ),
                  ],
                ),
              ],
            ),
          );
          final Widget? placeholder = switch (catalog) {
            AsyncValue(hasValue: true) when _shown.isEmpty => Center(
              child: Text(_query.keyword.isEmpty ? '没有符合条件的歌' : '没有找到这首歌'),
            ),
            AsyncValue(hasValue: true) => null,
            AsyncValue(hasError: true) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('暂时无法读取歌单'),
                  const SizedBox(height: 12),
                  AppButton(
                    selected: true,
                    onPressed: () => ref.invalidate(musicCatalogProvider),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          };
          final handler = ref.read(musicAudioHandlerProvider);
          return RefreshIndicator(
            edgeOffset: MediaQuery.paddingOf(context).top,
            onRefresh: () async {
              ref.invalidate(musicCatalogProvider);
              await ref.read(musicCatalogProvider.future);
            },
            child: CustomScrollView(
              key: const PageStorageKey('music-catalog'),
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(child: members),
                SliverToBoxAdapter(child: sectionHeader),
                if (value?.warning case final warning?)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
                    sliver: SliverToBoxAdapter(
                      child: Text(warning, style: theme.textTheme.bodySmall),
                    ),
                  ),
                if (placeholder == null && _tally != null)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                    sliver: SliverToBoxAdapter(
                      child: _TallyCard(tally: _tally!, songs: _titles.length),
                    ),
                  ),
                if (placeholder != null)
                  SliverFillRemaining(hasScrollBody: false, child: placeholder)
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      0,
                      gutter,
                      MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    sliver: _query.ranked
                        ? SliverList.separated(
                            itemCount: _titles.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) => _TitleTile(
                              rank: index + 1,
                              keyword: _query.keyword,
                              title: _titles[index],
                              playing: _titles[index].versions.any(
                                (track) => track.id == currentId,
                              ),
                              onPlay: () => unawaited(
                                handler.playTracks(_titles[index].versions),
                              ),
                            ),
                          )
                        : SliverList.separated(
                            itemCount: _shown.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) => MusicSongTile(
                              track: _shown[index],
                              keyword: _query.keyword,
                              selected: _shown[index].id == currentId,
                              // On through the list as it is shown.
                              onPlay: () => unawaited(
                                handler.playTracks(_shown, start: index),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<int> _years(MusicCatalog? catalog) => [
    ...<int>{
      for (final track in catalog?.tracks ?? const <MusicTrack>[])
        if (_moreOpen || !track.hasMoreMembers) track.date.year,
    },
  ]..sort((a, b) => b.compareTo(a));
}

/// What the songs under the current filters add up to, over the ranking:
/// how often they were sung, how many songs and days, and each singer's
/// share of them.
class _TallyCard extends StatelessWidget {
  const _TallyCard({required this.tally, required this.songs});
  final MusicTally tally;
  final int songs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    Widget figure(int value, String unit) => Text.rich(
      TextSpan(
        text: '$value',
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontFeatures: AppTheme.tabular,
        ),
        children: [TextSpan(text: ' $unit', style: muted)],
      ),
    );
    final members = tally.members;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 4,
            children: [
              figure(tally.performances, '次演唱'),
              figure(songs, '首歌'),
              figure(tally.days, '天'),
            ],
          ),
          if (members.isNotEmpty) ...[
            const SizedBox(height: 12),
            // Each singer's part of every performance; a duet counts for
            // both, so the parts add up to more than the whole.
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  spacing: 2,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (name, count) in members)
                      Expanded(
                        flex: count,
                        child: ColoredBox(
                          color: MemberTone.of(name, theme.brightness).color,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final (name, count) in members)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: MemberTone.of(name, theme.brightness).color,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$name $count',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A song merged across the days it was sung: its place, how often and
/// when last, in its singers' colours. A tap lists those days; the button
/// plays every version, newest first.
class _TitleTile extends StatelessWidget {
  const _TitleTile({
    required this.rank,
    required this.title,
    required this.playing,
    required this.onPlay,
    this.keyword,
  });
  final int rank;
  final MusicTitle title;
  final bool playing;
  final VoidCallback onPlay;
  final String? keyword;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => showMusicVersions(context, title.title, title.versions),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '$rank',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: rank <= 3 ? colors.primary : colors.onSurfaceVariant,
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MemberBar(
                members: title.members,
                fallback: AppTheme.dianaPink,
                length: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      keywordMarks(
                        title.title,
                        keyword,
                        TextStyle(color: colors.primary),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: playing ? colors.primary : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '唱过 ${title.versions.length} 次 · 最近 ${title.latest.dateLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppButton.icon(
                tooltip: '播放所有版本',
                onPressed: onPlay,
                icon: Icon(
                  playing ? Icons.graphic_eq_rounded : Icons.play_circle_rounded,
                  color: playing ? colors.primary : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
