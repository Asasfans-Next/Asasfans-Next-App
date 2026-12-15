import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_song_tile.dart';

const _songSorts = [
  ('newest', '最新'),
  ('oldest', '最早'),
  ('hot', '最热'),
  ('duration', '最长'),
];

/// 曲库: every performance, searched and filtered.
class MusicSongsView extends ConsumerWidget {
  const MusicSongsView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(musicSongQueryProvider);
    void update(MusicSongQuery next) =>
        ref.read(musicSongQueryProvider.notifier).state = next;
    final valid = musicSearchTerm(query.q) != null;
    final songs = valid ? ref.watch(musicSongListProvider(query)) : null;
    final facets = valid
        ? ref.watch(musicFacetsProvider(query)).valueOrNull
        : null;
    final years = [
      for (final entry in facets?.byYear ?? const <({int year, int count})>[])
        if (entry.year > 0) entry.year,
    ]..sort((a, b) => b.compareTo(a));
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final handler = ref.read(musicAudioHandlerProvider);
    final filterCount =
        (query.versionType != null ? 1 : 0) +
        (query.lyricsOnly ? 1 : 0) +
        (query.studioOnly ? 1 : 0);

    return MusicSectionScroll(
      section: MusicSection.songs,
      header: header,
      resetKey: query,
      canLoadMore:
          songs != null &&
          !songs.loading &&
          !songs.done &&
          songs.failure == null &&
          songs.items.isNotEmpty,
      onLoadMore: () => unawaited(songs?.loadMore()),
      onRefresh: () async {
        ref.invalidate(musicSongListProvider(query));
        ref.invalidate(musicFacetsProvider(query));
      },
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: MusicSearchField(
              value: query.q,
              hintText: '搜索歌名、原唱或场次',
              onChanged: (q) => update(_with(query, q: q)),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: musicToolRow(context, gutter, [
            AppButton.withIcon(
              primary: true,
              onPressed: songs == null || songs.items.isEmpty
                  ? null
                  : () => unawaited(handler.playTracks(songs.items)),
              icon: const Icon(AppIcons.play),
              label: const Text('播放全部'),
            ),
            MusicMembersMenu(
              members: query.members,
              onChanged: (members) => update(_with(query, members: members)),
            ),
            musicSortMenu(
              icon: AppIcons.year,
              options: [
                ('', '全部年份'),
                for (final year in years) ('$year', '$year 年'),
              ],
              selected: query.year == null ? '' : '${query.year}',
              onSelected: (value) => update(
                _with(
                  query,
                  year: int.tryParse(value),
                  clearYear: value.isEmpty,
                ),
              ),
            ),
            musicSortMenu(
              options: _songSorts,
              selected: query.sort,
              onSelected: (sort) => update(_with(query, sort: sort)),
            ),
            Builder(
              builder: (buttonContext) => AppButton.withIcon(
                tonal: true,
                selected: filterCount > 0,
                onPressed: () =>
                    unawaited(_openFilters(buttonContext, ref, query)),
                icon: Badge(
                  isLabelVisible: filterCount > 0,
                  label: Text('$filterCount'),
                  child: const Icon(AppIcons.filter),
                ),
                label: const Text('更多筛选'),
              ),
            ),
          ]),
        ),
        if (songs == null)
          SliverToBoxAdapter(child: musicTooManyWords())
        else if (songs.items.isEmpty)
          SliverToBoxAdapter(
            child: songs.loading
                ? Padding(
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    child: const AppLoading.list(),
                  )
                : songs.failure != null
                ? AppError(
                    message: '曲库加载失败',
                    retryLabel: '重新加载',
                    onRetry: () => unawaited(songs.retry()),
                  )
                : const AppEmpty(
                    icon: AppIcons.noResults,
                    title: '没有找到符合条件的演唱',
                    detail: '换个关键词，或减少筛选条件。',
                  ),
          )
        else ...[
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            // One card for the whole list, a hairline between rows.
            sliver: DecoratedSliver(
              decoration: AppCard.decorationOf(context, lift: false),
              sliver: SliverList.builder(
                itemCount: songs.items.length,
                itemBuilder: (context, index) => musicSongDivided(
                  index,
                  MusicSongTile(
                    track: songs.items[index],
                    keyword: query.q,
                    selected: songs.items[index].id == currentId,
                    onPlay: () => unawaited(
                      handler.playTracks(songs.items, start: index),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: songs.failure != null
                ? AppError(
                    compact: true,
                    icon: AppIcons.warning,
                    message: '加载更多演唱失败',
                    onRetry: () => unawaited(songs.retry()),
                  )
                : songs.loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: AppLoading.inline(size: 22)),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }

  Future<void> _openFilters(
    BuildContext anchorContext,
    WidgetRef ref,
    MusicSongQuery query,
  ) async {
    final wide = MediaQuery.sizeOf(anchorContext).width >= AppTokens.expanded;
    final result = await showAppSheet<MusicSongQuery>(
      anchorContext,
      anchorContext: anchorContext,
      detents: wide ? const [.48] : const [.48, .85],
      builder: (sheetContext) => _MusicFilterPanel(
        query: query,
        onApply: (next) => Navigator.pop(sheetContext, next),
        onClose: () => Navigator.pop(sheetContext),
      ),
    );
    if (result != null && result != query) {
      ref.read(musicSongQueryProvider.notifier).state = result;
    }
  }
}

/// [query] with the named fields replaced.
MusicSongQuery _with(
  MusicSongQuery query, {
  String? q,
  String? members,
  int? year,
  bool clearYear = false,
  String? sort,
  String? versionType,
  bool clearVersion = false,
  bool? lyricsOnly,
  bool? studioOnly,
}) {
  final nextMembers = members ?? query.members;
  return (
    q: q ?? query.q,
    scope: query.scope,
    allMembers: nextMembers.contains(','),
    members: nextMembers,
    year: clearYear ? null : year ?? query.year,
    sort: sort ?? query.sort,
    graduated: query.graduated,
    versionType: clearVersion ? null : versionType ?? query.versionType,
    language: query.language,
    genre: query.genre,
    mood: query.mood,
    singing: query.singing,
    source: query.source,
    playableOnly: query.playableOnly,
    biliOnly: query.biliOnly,
    lyricsOnly: lyricsOnly ?? query.lyricsOnly,
    studioOnly: studioOnly ?? query.studioOnly,
  );
}

class _MusicFilterPanel extends StatefulWidget {
  const _MusicFilterPanel({
    required this.query,
    required this.onApply,
    required this.onClose,
  });

  final MusicSongQuery query;
  final ValueChanged<MusicSongQuery> onApply;
  final VoidCallback onClose;

  @override
  State<_MusicFilterPanel> createState() => _MusicFilterPanelState();
}

class _MusicFilterPanelState extends State<_MusicFilterPanel> {
  late String? _versionType = widget.query.versionType;
  late bool _lyricsOnly = widget.query.lyricsOnly;
  late bool _studioOnly = widget.query.studioOnly;

  @override
  Widget build(BuildContext context) => AppFilterPanel(
    title: '更多筛选',
    onReset: () => setState(() {
      _versionType = null;
      _lyricsOnly = false;
      _studioOnly = false;
    }),
    onApply: () => widget.onApply(
      _with(
        widget.query,
        versionType: _versionType,
        clearVersion: _versionType == null,
        lyricsOnly: _lyricsOnly,
        studioOnly: _studioOnly,
      ),
    ),
    onClose: widget.onClose,
    sections: [
      AppFilterSection(
        title: '版本',
        child: AppChoiceWrap<String?>(
          values: [null, ...musicVersionLabels.keys],
          labelOf: (value) =>
              value == null ? '全部版本' : musicVersionLabels[value]!,
          selected: _versionType,
          onChanged: (value) => setState(() => _versionType = value),
        ),
      ),
      AppFilterSection(
        title: '只看',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppChoice(
              label: const Text('有歌词'),
              selected: _lyricsOnly,
              onSelected: (value) => setState(() => _lyricsOnly = value),
            ),
            AppChoice(
              label: const Text('录音室版'),
              selected: _studioOnly,
              onSelected: (value) => setState(() => _studioOnly = value),
            ),
          ],
        ),
      ),
    ],
  );
}
