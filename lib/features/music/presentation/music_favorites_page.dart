import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../account/application/main_account_providers.dart';
import '../../library/application/library_providers.dart';
import '../../library/presentation/library_common.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_cover.dart';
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
    final guest =
        ref.watch(musicGuestFavoritesProvider).valueOrNull ?? const [];
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('我的收藏')),
      body: Builder(
        builder: (context) => CustomScrollView(
          slivers: [
            if (guest.isNotEmpty)
              SliverPadding(
                padding: pageInsets(context, top: 8).copyWith(bottom: 12),
                sliver: SliverToBoxAdapter(child: _GuestSongs(songs: guest)),
              ),
            SliverPadding(
              padding: guest.isEmpty
                  ? pageInsets(context, top: 8)
                  : pageInsets(context, top: 8).copyWith(top: 0),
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
                  (size) => MusicCover.fromTrack(
                    items
                        .where((item) => item.removal == null)
                        .firstOrNull
                        ?.track,
                    size: size,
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

/// Songs kept here before signing in: brought into the account, or cleared.
class _GuestSongs extends ConsumerStatefulWidget {
  const _GuestSongs({required this.songs});
  final List<MusicTrack> songs;

  @override
  ConsumerState<_GuestSongs> createState() => _GuestSongsState();
}

class _GuestSongsState extends ConsumerState<_GuestSongs> {
  bool _merging = false;

  /// Songs the last merge left here: removed, or unknown to the radio.
  int _skipped = 0;

  Future<void> _merge() async {
    final sync = ref.read(collectionSyncProvider);
    final api = ref.read(asfmApiProvider);
    final toast = captureAppToast(context);
    final songs = widget.songs;
    if (sync == null) return;
    setState(() => _merging = true);
    try {
      final found = <String, FmPerformance>{};
      for (var start = 0; start < songs.length; start += 500) {
        final result = await api.lookup([
          for (final song in songs.skip(start).take(500)) song.id,
        ]);
        found.addAll(result.performances);
      }
      final adopted = [
        for (final song in songs)
          if (found[song.id] case final current?) (song.id, current.track),
      ];
      final (:moved, :error) = await sync.adoptGuestSongs(adopted);
      if (error != null) {
        toast(error);
      } else if (moved > 0) {
        toast('已把 $moved 首合并到账号');
      }
      if (mounted) setState(() => _skipped = songs.length - adopted.length);
    } on ApiFailure {
      toast('查询曲库失败，请重试');
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  Future<void> _clear() async {
    final repository = ref.read(libraryRepositoryProvider);
    final toast = captureAppToast(context);
    final confirmed = await showAppConfirm(
      context,
      title: '清空本机收藏？',
      message: '本机 ${widget.songs.length} 首没登录时收藏的歌会被删掉，不能恢复。账号里的收藏不受影响。',
      confirmLabel: '清空',
      destructive: true,
    );
    if (confirmed) {
      await libraryWrite(
        toast,
        repository.clearGuestMusicFavorites,
        done: '已清空本机收藏',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            '本机还有 ${widget.songs.length} 首没登录时收藏的歌',
            style: theme.textTheme.titleSmall,
          ),
          if (_skipped > 0)
            Text(
              '其中 $_skipped 首已下架或曲库里查不到，没有合并。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                primary: true,
                onPressed: _merging ? null : _merge,
                child: _merging
                    ? const AppLoading.inline()
                    : const Text('合并到账号'),
              ),
              AppButton(
                tonal: true,
                onPressed: _merging ? null : _clear,
                child: const Text('清空本机收藏'),
              ),
            ],
          ),
        ],
      ),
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
