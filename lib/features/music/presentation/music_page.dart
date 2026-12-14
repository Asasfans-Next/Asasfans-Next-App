import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../content/presentation/content_images.dart';
import '../../library/application/library_providers.dart';
import '../application/music_providers.dart';
import '../data/music_catalog_repository.dart';
import '../domain/music_track.dart';
import 'music_stage.dart';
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
      (year == null || track.date?.year == year);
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

  /// The newest day anyone shown sang, for the page's head.
  MusicSession? _latest;

  void _apply(MusicQuery query) {
    if (mounted) setState(() => _query = query);
  }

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
    _latest = musicSessions(
      catalog.tracks.where((track) => _moreOpen || !track.hasMoreMembers),
    ).firstOrNull;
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
    final playlists = ref.watch(musicPlaylistsProvider).valueOrNull?.length;
    final downloaded = ref.watch(
      musicDownloadsProvider.select((d) => d.loaded ? d.items.length : null),
    );
    final recent = ref.watch(
      musicRecentProvider.select((r) => r.loaded ? r.plays.length : null),
    );
    final theme = Theme.of(context);
    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar.root(
        title: const Text('音乐'),
        actions: const [MusicStudioButton()],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = AppTokens.gutter(constraints.maxWidth);
          final narrow = constraints.maxWidth < AppTokens.compact;
          final value = catalog.valueOrNull;
          if (value != null) _filter(value);
          // Beside a sidebar the stage is a banner; without one it runs edge
          // to edge and the library's cards rise over it.
          final banner = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
          final stage = MusicStage.extent(context, banner: banner);
          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Positioned(
                    top: banner ? 12 : 0,
                    left: banner ? gutter : 0,
                    right: banner ? gutter : 0,
                    height: stage,
                    child: MusicStage(session: _latest, banner: banner),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      banner ? 12 + stage + 12 : stage - MusicStage.overlap,
                      gutter,
                      0,
                    ),
                    child: _LibraryShortcuts(
                      entries: [
                        (
                          AppIcons.favoriteOn,
                          '收藏的歌',
                          '收藏',
                          kept == null ? null : '$kept 首',
                          '嘉然',
                          '/music/favorites',
                        ),
                        (
                          AppIcons.playlists,
                          '歌单',
                          '歌单',
                          playlists == null ? null : '$playlists 个',
                          '心宜',
                          '/music/playlists',
                        ),
                        (
                          AppIcons.history,
                          '最近播放',
                          '最近',
                          recent == null ? null : '$recent 首',
                          '乃琳',
                          '/music/recent',
                        ),
                        (
                          AppIcons.downloaded,
                          '已下载',
                          '已下载',
                          downloaded == null ? null : '$downloaded 首',
                          '贝拉',
                          '/music/downloads',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                // As wide as the list under it: one right edge for the page.
                child: AppSearchField(
                  value: _query.keyword,
                  hintText: '搜索歌名',
                  onChanged: (keyword) {
                    if (keyword.trim().isEmpty && _query.keyword.isNotEmpty) {
                      _apply(_query.copyWith(keyword: ''));
                    }
                  },
                  onSubmitted: (keyword) =>
                      _apply(_query.copyWith(keyword: keyword)),
                  onClear: () => _apply(_query.copyWith(keyword: '')),
                ),
              ),
            ],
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
                    tonal: true,
                    onPressed: _toggleMore,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_moreOpen ? '收起' : '更多成员'),
                        const SizedBox(width: 2),
                        AnimatedRotation(
                          turns: _moreOpen ? .5 : 0,
                          duration: appMotion(context, AppTokens.controlMotion),
                          child: const Icon(AppIcons.expand, size: 18),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
          final years = _years(value);
          final yearMenu = AppMenu(
            items: [
              for (final year in [null, ...years])
                AppMenuItem(
                  label: year == null ? '全部年份' : '$year 年',
                  selected: year == _query.year,
                  onSelected: () => _apply(
                    year == null
                        ? _query.copyWith(clearYear: true)
                        : _query.copyWith(year: year),
                  ),
                ),
            ],
            builder: (context, toggle, open) => AppButton.withIcon(
              tonal: true,
              selected: open || _query.year != null,
              onPressed: years.isEmpty ? null : toggle,
              icon: const Icon(AppIcons.year),
              label: Text(_query.year == null ? '全部年份' : '${_query.year} 年'),
            ),
          );
          final sortLabel = _query.ranked
              ? '唱得最多'
              : (_query.oldest ? '最早在前' : '最新在前');
          final sortIcon = _query.ranked
              ? AppIcons.ranking
              : AppIcons.sortOrder;
          final sortMenu = AppMenu(
            items: [
              AppMenuItem(
                icon: AppIcons.sortOrder,
                label: '最新在前',
                selected: !_query.ranked && !_query.oldest,
                onSelected: () =>
                    _apply(_query.copyWith(oldest: false, ranked: false)),
              ),
              AppMenuItem(
                icon: AppIcons.sortOrder,
                label: '最早在前',
                selected: !_query.ranked && _query.oldest,
                onSelected: () =>
                    _apply(_query.copyWith(oldest: true, ranked: false)),
              ),
              AppMenuItem(
                icon: AppIcons.ranking,
                label: '唱得最多',
                selected: _query.ranked,
                onSelected: () => _apply(_query.copyWith(ranked: true)),
              ),
            ],
            builder: (context, toggle, open) => AppButton.withIcon(
              tonal: true,
              selected: open || _query.ranked || _query.oldest,
              onPressed: toggle,
              icon: Icon(sortIcon),
              label: Text(sortLabel),
            ),
          );
          final shuffle = AppButton.withIcon(
            primary: true,
            onPressed: _shown.isEmpty
                ? null
                : () => ref
                      .read(musicAudioHandlerProvider)
                      .playTracks(_shown, shuffle: true),
            icon: const Icon(AppIcons.shuffle),
            label: const Text('随机播放'),
          );
          final title = Text.rich(
            TextSpan(
              text: _query.keyword.isEmpty ? '歌曲' : '搜索结果',
              style: theme.textTheme.titleLarge,
              children: [
                if (value != null)
                  TextSpan(
                    text: _query.ranked
                        ? '  ${_titles.length} 首歌'
                        : '  ${_shown.length} 首',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
          // Wide: the title on the left, the pills on the right, the
          // primary last. Narrow: the pills under the title, the primary
          // first, scrolling sideways rather than wrapping.
          final sectionHeader = narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 8),
                      child: title,
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                      child: Row(
                        spacing: 8,
                        children: [shuffle, yearMenu, sortMenu],
                      ),
                    ),
                  ],
                )
              : Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 12),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      title,
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [yearMenu, sortMenu, shuffle],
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
                    primary: true,
                    onPressed: () => ref.invalidate(musicCatalogProvider),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
            _ => Padding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                0,
                gutter,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              child: const Align(
                alignment: Alignment.topCenter,
                child: AppLoading.list(),
              ),
            ),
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
                    // One card for the whole list, a hairline between rows.
                    sliver: DecoratedSliver(
                      decoration: AppCard.decorationOf(context, lift: false),
                      sliver: _query.ranked
                          ? SliverList.builder(
                              itemCount: _titles.length,
                              itemBuilder: (context, index) => musicSongDivided(
                                index,
                                _TitleTile(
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
                              ),
                            )
                          : SliverList.builder(
                              itemCount: _shown.length,
                              itemBuilder: (context, index) => musicSongDivided(
                                index,
                                MusicSongTile(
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
        if (track.date case final date? when _moreOpen || !track.hasMoreMembers)
          date.year,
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
            AppShape.clip(
              AppTokens.pillRadius,
              SizedBox(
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

/// The three places songs are kept on this device, as cards under the
/// title, in the shape the Mine page gives its shortcuts: a tinted badge,
/// the name and how many. Three abreast while they fit, under short names
/// on a phone; large text stacks them.
class _LibraryShortcuts extends StatelessWidget {
  const _LibraryShortcuts({required this.entries});

  /// Icon, name, short name, how many (null until known), badge tone, route.
  final List<(IconData, String, String, String?, String, String)> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tile(
      (IconData, String, String, String?, String, String) entry, {
      required bool compact,
    }) {
      final (icon, name, short, detail, tone, path) = entry;
      final label = compact ? short : name;
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppPressable(
          onTap: () => context.go(path),
          radius: AppTokens.cardRadius,
          child: Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(10, 10, 8, 10)
                : const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                ToneBadge(icon: icon, member: tone, size: compact ? 32 : 36),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        detail ?? ' ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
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
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        bool fits(int abreast) =>
            constraints.maxWidth / abreast >= 100 * scale + gap;
        // All in one row, or two rows of two on a phone, or one a row.
        final abreast = fits(entries.length)
            ? entries.length
            : entries.length.isEven && fits(2)
            ? 2
            : 1;
        final compact = constraints.maxWidth / abreast < 168 * scale + gap;
        return Column(
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var at = 0; at < entries.length; at += abreast)
              if (abreast == 1)
                tile(entries[at], compact: false)
              else
                IntrinsicHeight(
                  child: Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in entries.skip(at).take(abreast))
                        Expanded(child: tile(entry, compact: compact)),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// A song merged across the days it was sung, as a row of the list card:
/// its place, its cover (which plays every version, newest first), how
/// often and when last. A tap lists those days.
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
    return Padding(
      padding: const EdgeInsets.all(4),
      child: AppPressable(
        onTap: () => showMusicVersions(context, title.title, title.versions),
        radius: AppTokens.controlRadius,
        pressScale: 0.985,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: playing
                ? colors.primaryContainer.withValues(alpha: .55)
                : null,
            borderRadius: BorderRadius.circular(AppTokens.controlRadius),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: Text(
                    '$rank',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: rank <= 3
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ),
                MusicCoverButton(
                  members: title.members,
                  label: '播放所有版本',
                  mark: playing ? AppIcons.nowPlaying : null,
                  onTap: onPlay,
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
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: playing ? colors.primary : null,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '唱过 ${title.versions.length} 次 · 最近 ${title.latest.dateLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  AppIcons.disclosure,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
