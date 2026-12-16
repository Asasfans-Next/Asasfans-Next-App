import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_detail_views.dart';
import 'music_song_tile.dart';
import 'music_playlist_detail.dart';

class MusicCatalogPage extends ConsumerWidget {
  const MusicCatalogPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => musicLibraryDetail(
    ref,
    '歌单',
    musicCatalogPlaylistProvider(id),
    const AppEmpty(title: '没有找到这张歌单', detail: '在歌单栏目里浏览其他歌单。'),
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
                  (size) =>
                      musicArtwork(context, width: size, cover: playlist.cover),
                  playlist.title,
                  [
                    if (playlist.category.isNotEmpty) playlist.category,
                    musicCatalogStats(playlist),
                  ],
                ),
                if (playlist.description.isNotEmpty) Text(playlist.description),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MusicPlayActions(tracks: tracks),
                    AppButton.icon(
                      icon: const Icon(AppIcons.link),
                      tooltip: '复制歌单链接',
                      onPressed: () => copyMusicLink(
                        asfmPlaylistPage(id),
                        captureAppToast(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        musicDetailSongs(context, tracks, empty: '歌单还没有曲目'),
      ];
    },
  );
}
