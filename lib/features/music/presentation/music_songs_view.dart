import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_feedback_panel.dart';
import 'music_song_tile.dart';

part 'music_songs_filters.dart';
part 'music_songs_groups.dart';

final _bySessionProvider = StateProvider<bool>((ref) => true);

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
    final term = musicSearchTerm(query.q);
    final request = term == '' && query.scope != 'all'
        ? _edit(query, scope: 'all')
        : query;
    final songs = term == null
        ? null
        : ref.watch(musicSongListProvider(request));
    final counts = term == null
        ? null
        : ref.watch(musicFacetsProvider(request));
    final facets = counts?.valueOrNull;
    final preferSessions = ref.watch(_bySessionProvider);
    final groupable = _canGroup(request);
    final bySession = groupable && preferSessions;
    final phone = MediaQuery.sizeOf(context).width < AppTokens.compact;
    final filterCount = _panelCount(query);
    ref.watch(musicDownloadsProvider);
    final canPlay =
        songs != null &&
        !songs.loading &&
        songs.failure == null &&
        (!songs.done ||
            songs.items.any((track) => musicTrackPlayable(ref, track)));
    void playCatalog(MusicPlayMode mode) => unawaited(
      ref
          .read(musicAudioHandlerProvider)
          .playCatalog(ref.read(asfmApiProvider), request, mode: mode),
    );
    final play = AppButton.withIcon(
      primary: true,
      onPressed: canPlay ? () => playCatalog(MusicPlayMode.list) : null,
      icon: const Icon(AppIcons.play),
      label: const Text('播放全部'),
    );
    final shuffle = AppButton.icon(
      tooltip: '随机播放',
      icon: const Icon(AppIcons.shuffle),
      onPressed: canPlay ? () => playCatalog(MusicPlayMode.shuffle) : null,
    );
    final view = SizedBox(
      width:
          64 +
          MediaQuery.textScalerOf(
                context,
              ).scale(Theme.of(context).textTheme.labelLarge!.fontSize!) *
              6,
      child: AppSegments<bool>(
        values: const [true, false],
        labelOf: (sessions) => sessions ? '按场次' : '按歌曲',
        selected: bySession,
        onChanged: (sessions) {
          if (sessions && !groupable) {
            showAppToast(context, '按最新排序、没有搜索词、没有按情绪曲风等歌曲属性筛选时，才能按场次看');
            return;
          }
          ref.read(_bySessionProvider.notifier).state = sessions;
        },
      ),
    );
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    return MusicSectionScroll(
      section: MusicSection.songs,
      header: header,
      resetKey: (request, bySession),
      canLoadMore:
          songs != null &&
          !songs.loading &&
          !songs.done &&
          songs.failure == null &&
          songs.items.isNotEmpty,
      onLoadMore: () => unawaited(songs?.loadMore()),
      onRefresh: () async {
        ref.invalidate(musicSongListProvider(request));
        ref.invalidate(musicFacetsProvider(request));
      },
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: MusicSearchField(
                    value: query.q,
                    hintText: '搜索歌名、原唱或场次',
                    onChanged: (q) => update(_edit(query, q: q)),
                  ),
                ),
                Tooltip(
                  message: '搜索范围',
                  child: musicSortMenu(
                    icon: AppIcons.expand,
                    options: const [
                      ('all', '全部'),
                      ('title', '歌名'),
                      ('artist', '原唱'),
                      ('stream', '场次'),
                    ],
                    selected: query.scope,
                    onSelected: (scope) => update(_edit(query, scope: scope)),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: musicToolRow(context, gutter, [
            if (phone) ...[play, shuffle, view],
            MusicMembersMenu(
              members: query.members,
              counts: facets?.byMember ?? const {},
              onChanged: (members) => update(_edit(query, members: members)),
            ),
            _pickButton(
              '情绪',
              query.mood,
              facets?.byMood,
              (value) =>
                  update(_edit(ref.read(musicSongQueryProvider), mood: value)),
            ),
            _pickButton(
              '曲风',
              query.genre,
              facets?.byGenre,
              (value) =>
                  update(_edit(ref.read(musicSongQueryProvider), genre: value)),
            ),
            AppChoice(
              label: const Text('能播放'),
              selected: query.playableOnly,
              onSelected: (value) => update(_edit(query, playableOnly: value)),
            ),
            musicSortMenu(
              options: _songSorts,
              selected: query.sort,
              onSelected: (sort) => update(_edit(query, sort: sort)),
            ),
            Builder(
              builder: (buttonContext) => AppButton.withIcon(
                tonal: true,
                selected: filterCount > 0,
                onPressed: () =>
                    unawaited(_openFilters(buttonContext, ref, request)),
                icon: Badge(
                  isLabelVisible: filterCount > 0,
                  label: Text(
                    '$filterCount',
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                  child: const Icon(AppIcons.filter),
                ),
                label: const Text('更多筛选'),
              ),
            ),
            if (!phone) ...[view, play, shuffle],
          ]),
        ),
        if (counts?.hasError ?? false)
          SliverToBoxAdapter(
            child: AppError(
              compact: true,
              message: '筛选条件加载失败',
              onRetry: () => ref.invalidate(musicFacetsProvider(request)),
            ),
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
                : Column(
                    children: [
                      AppEmpty(
                        icon: AppIcons.noResults,
                        title: '没有找到符合条件的演唱',
                        detail: '换个关键词，或减少筛选条件。',
                        actionLabel: '清除全部',
                        onAction: query == musicSongQuery
                            ? null
                            : () => update(musicSongQuery),
                      ),
                      MusicMissingButton(note: query.q),
                    ],
                  ),
          )
        else ...[
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            sliver: _songGroups(
              context,
              ref,
              songs,
              request,
              bySession,
              currentId,
            ),
          ),
          SliverToBoxAdapter(
            child: songs.failure != null
                ? AppError(
                    compact: true,
                    icon: AppIcons.warning,
                    message: '加载更多演唱失败',
                    retryLabel: '重试',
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
}
