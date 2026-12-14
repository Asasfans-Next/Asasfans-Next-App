import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_song_tile.dart';

class MusicCatalogPage extends ConsumerWidget {
  const MusicCatalogPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => musicDetailPage(
    ref,
    '精选歌单',
    musicCatalogPlaylistProvider(id),
    (playlist) {
      final tracks = musicDetailTracks(ref, playlist.items);
      return [
        SliverToBoxAdapter(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                musicHeading(
                  context,
                  musicArtwork(context, width: 80, cover: playlist.cover),
                  playlist.title,
                  [
                    if (playlist.category.isNotEmpty) playlist.category,
                    musicCatalogStats(playlist),
                  ],
                ),
                if (playlist.description.isNotEmpty) Text(playlist.description),
                MusicPlayActions(tracks: tracks),
              ],
            ),
          ),
        ),
        musicDetailSongs(context, tracks),
      ];
    },
  );
}

Widget musicDetailPage<T>(
  WidgetRef ref,
  String title,
  AutoDisposeFutureProvider<T> provider,
  List<Widget> Function(T data) slivers,
) {
  final body = ref
      .watch(provider)
      .when<Widget>(
        loading: () => const SliverToBoxAdapter(child: AppLoading.list()),
        error: (error, _) => SliverFillRemaining(
          hasScrollBody: false,
          child: musicBrowseError(error, title, () => ref.invalidate(provider)),
        ),
        data: (data) => SliverMainAxisGroup(slivers: slivers(data)),
      );
  return Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppPageBar(title: Text(title)),
    body: Builder(
      builder: (context) => CustomScrollView(
        slivers: [SliverPadding(padding: pageInsets(context), sliver: body)],
      ),
    ),
  );
}

List<MusicTrack> musicDetailTracks(WidgetRef ref, List<FmPerformance> items) =>
    musicVisible(
      items.map((item) => item.track),
      more: ref.watch(musicMoreMembersProvider),
    );

Widget musicHeading(
  BuildContext context,
  Widget leading,
  String title,
  List<String> lines,
) {
  final theme = Theme.of(context);
  return Row(
    children: [
      leading,
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            for (final line in lines)
              Text(
                line,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

Widget musicDateRange(BuildContext context, DateTime? first, DateTime? last) {
  final theme = Theme.of(context);
  return Wrap(
    spacing: 16,
    runSpacing: 4,
    children: [
      for (final (label, date) in [('首次', first), ('最近', last)])
        if (date != null)
          Text(
            '$label ${date.toIso8601String().substring(0, 10).replaceAll('-', '.')}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: AppTheme.tabular,
            ),
          ),
    ],
  );
}

class MusicPlayActions extends ConsumerWidget {
  const MusicPlayActions({
    super.key,
    required this.tracks,
    this.session = false,
    this.onReplay,
  });
  final List<MusicTrack> tracks;
  final bool session;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void play(bool shuffle) {
      ref
          .read(musicAudioHandlerProvider)
          .playTracks(
            shuffle ? tracks.take(MusicAudioHandler.maxQueue).toList() : tracks,
            shuffle: shuffle,
          );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        AppButton.withIcon(
          primary: true,
          icon: const Icon(AppIcons.play),
          label: Text(session ? '播放本场' : '播放全部'),
          onPressed: tracks.isEmpty ? null : () => play(false),
        ),
        if (!session)
          AppButton.withIcon(
            tonal: true,
            icon: const Icon(AppIcons.shuffle),
            label: const Text('随机播放'),
            onPressed: tracks.isEmpty ? null : () => play(true),
          )
        else if (onReplay != null)
          AppButton.withIcon(
            tonal: true,
            icon: const Icon(AppIcons.externalLink),
            label: const Text('看录播'),
            onPressed: onReplay,
          ),
      ],
    );
  }
}

Widget musicDetailSongs(
  BuildContext context,
  List<MusicTrack> tracks, {
  int start = 0,
  int? count,
  String? heading,
}) {
  final length = count ?? tracks.length;
  if (length == 0) {
    return const SliverToBoxAdapter(
      child: AppEmpty(title: '暂无歌曲', compact: true),
    );
  }
  return SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(
            top: heading == null ? 12 : 20,
            bottom: heading == null ? 0 : 8,
          ),
          child: heading == null
              ? null
              : Text(heading, style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
      DecoratedSliver(
        decoration: AppCard.decorationOf(context, lift: false),
        sliver: SliverList.builder(
          itemCount: length,
          itemBuilder: (context, index) {
            final track = tracks[start + index];
            return musicSongDivided(
              index,
              Consumer(
                builder: (context, ref, _) => MusicSongTile(
                  track: track,
                  selected: ref.watch(
                    musicAudioHandlerProvider.select(
                      (handler) => handler.current?.id == track.id,
                    ),
                  ),
                  onPlay: () => ref
                      .read(musicAudioHandlerProvider)
                      .playTracks(tracks, start: start + index),
                ),
              ),
              count: length,
            );
          },
        ),
      ),
    ],
  );
}
