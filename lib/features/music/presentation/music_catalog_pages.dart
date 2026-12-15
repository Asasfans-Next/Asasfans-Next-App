import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/app_controls.dart';
import '../application/music_browse.dart';
import 'music_browse_views.dart';
import 'music_detail_views.dart';

class MusicCatalogPage extends ConsumerWidget {
  const MusicCatalogPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => musicDetailPage(
    ref,
    '歌单',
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
