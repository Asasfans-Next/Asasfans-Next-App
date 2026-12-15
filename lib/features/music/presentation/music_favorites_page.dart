import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../library/application/library_providers.dart';
import '../../library/presentation/library_common.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_detail_views.dart';
import 'music_song_tile.dart';

typedef _Favorite = ({MusicTrack track, FmRemoval? removal});

final _favorites = FutureProvider.autoDispose<List<_Favorite>>((ref) async {
  final repository = ref.watch(libraryRepositoryProvider);
  final lookup = ref.watch(musicLookupProvider);
  final ids = await ref.watch(musicFavoriteIdsProvider.future);
  final saved = await repository.musicFavorites(limit: ids.length);
  return Future.wait(
    saved.map((track) async {
      final (song, removal) = await lookup.lookup(track.id);
      // The heart must keep addressing the id saved by the listener.
      return (
        track: song?.id == track.id ? song!.track : track,
        removal: removal,
      );
    }),
  );
});

final _byDate = StateProvider.autoDispose<bool>((ref) => false);
final _newestFirst = StateProvider.autoDispose<bool>((ref) => true);

class MusicFavoritesPage extends ConsumerWidget {
  const MusicFavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(_favorites);
    final byDate = ref.watch(_byDate);
    final newest = ref.watch(_newestFirst);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('我的收藏')),
      body: Builder(
        builder: (context) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: pageInsets(context, top: 8),
              sliver: state.when(
                skipLoadingOnReload: true,
                loading: () => const SliverToBoxAdapter(
                  child: Column(
                    spacing: 12,
                    children: [Text('正在读取收藏'), AppLoading.list()],
                  ),
                ),
                error: (_, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppError(
                    message: '收藏读取失败',
                    onRetry: () {
                      ref.invalidate(musicFavoriteIdsProvider);
                      ref.invalidate(_favorites);
                    },
                  ),
                ),
                data: (items) => items.isEmpty
                    ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: AppEmpty(
                          title: '还没有收藏',
                          detail: '点击曲目旁的心形，收藏你喜欢的演唱。',
                          actionLabel: '浏览曲库',
                          onAction: () => openMusicSection(
                            context,
                            ref,
                            MusicSection.songs,
                            songs: musicSongQuery,
                          ),
                        ),
                      )
                    : _FavoriteSongs(
                        items: items,
                        byDate: byDate,
                        newest: newest,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteSongs extends ConsumerWidget {
  const _FavoriteSongs({
    required this.items,
    required this.byDate,
    required this.newest,
  });
  final bool byDate;
  final bool newest;
  final List<_Favorite> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = items.indexed.toList();
    if (byDate) {
      order.sort((a, b) {
        final result = a.$2.track.dateLabel.compareTo(b.$2.track.dateLabel);
        return result == 0
            ? a.$1.compareTo(b.$1)
            : newest
            ? -result
            : result;
      });
    }
    final rows = (!byDate && !newest ? order.reversed : order)
        .map((entry) => entry.$2)
        .toList();
    final tracks = [
      for (final row in rows)
        if (row.removal == null) row.track,
    ];
    final controls = AppSegments<bool>(
      values: const [false, true],
      labelOf: (date) => date ? '演唱日期' : '添加时间',
      selected: byDate,
      onChanged: (value) => ref.read(_byDate.notifier).state = value,
    );
    final direction = AppButton.icon(
      tonal: true,
      tooltip: newest ? '切换为由早到晚' : '切换为由晚到早',
      icon: RotatedBox(
        quarterTurns: newest ? 0 : 2,
        child: const Icon(AppIcons.sort),
      ),
      onPressed: () => ref.read(_newestFirst.notifier).state = !newest,
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                musicHeading(
                  context,
                  const ToneBadge(
                    icon: AppIcons.favoriteOn,
                    member: '嘉然',
                    size: 56,
                  ),
                  '我的收藏',
                  ['${items.length} 首'],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MusicPlayActions(tracks: tracks),
                    _DownloadAll(tracks: tracks),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              spacing: 8,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: controls,
                  ),
                ),
                direction,
              ],
            ),
          ),
        ),
        DecoratedSliver(
          decoration: AppCard.decorationOf(context, lift: false),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return musicSongDivided(
                index,
                row.removal != null
                    ? _RemovedSong(
                        track: row.track,
                        reason: row.removal!.reason,
                      )
                    : Consumer(
                        builder: (context, ref, _) => MusicSongTile(
                          track: row.track,
                          selected: ref.watch(
                            musicAudioHandlerProvider.select(
                              (h) => h.current?.id == row.track.id,
                            ),
                          ),
                          onPlay: () => playMusicList(
                            ref,
                            tracks,
                            tracks.indexOf(row.track),
                          ),
                        ),
                      ),
                count: rows.length,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DownloadAll extends ConsumerWidget {
  const _DownloadAll({required this.tracks});
  final List<MusicTrack> tracks;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(musicDownloadsProvider);
    if (downloads.batch case (:final done, :final total)) {
      return AppButton.withIcon(
        tonal: true,
        onPressed: downloads.cancelAll,
        icon: const Icon(AppIcons.close),
        label: Text(
          '取消下载 $done/$total',
          style: const TextStyle(fontFeatures: AppTheme.tabular),
        ),
      );
    }
    if (downloads.loaded &&
        tracks.isNotEmpty &&
        tracks.every((t) => downloads.of(t.id) != null)) {
      return const AppButton.withIcon(
        tonal: true,
        onPressed: null,
        icon: Icon(AppIcons.downloaded),
        label: Text('已全部下载'),
      );
    }
    return AppButton.withIcon(
      tonal: true,
      icon: const Icon(AppIcons.download),
      label: const Text('下载全部'),
      onPressed: tracks.isEmpty
          ? null
          : () => libraryAction(context, () async {
              final problem = await downloads.downloadAll(tracks);
              if (problem != null && context.mounted) {
                showAppToast(context, problem);
              }
            }),
    );
  }
}

class _RemovedSong extends ConsumerWidget {
  const _RemovedSong({required this.track, required this.reason});
  final MusicTrack track;
  final String reason;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final repository = ref.watch(libraryRepositoryProvider);
    final toast = captureAppToast(context);
    void remove() => unawaited(
      libraryWrite(toast, () => repository.setMusicFavorite(track, false)),
    );
    void menu(Offset position) => unawaited(
      showAppContextMenu(
        context,
        position: position,
        items: [
          AppMenuItem(label: '移出收藏', destructive: true, onSelected: remove),
        ],
      ),
    );
    return AppPressable(
      onLongPressAt: menu,
      onSecondaryTapAt: menu,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    style: theme.textTheme.titleSmall?.copyWith(color: color),
                  ),
                  Text(
                    reason.isEmpty ? '已删除' : '已删除 · $reason',
                    style: theme.textTheme.bodySmall?.copyWith(color: color),
                  ),
                ],
              ),
            ),
            AppButton(
              tonal: true,
              onPressed: remove,
              child: const Text('移出收藏'),
            ),
          ],
        ),
      ),
    );
  }
}
