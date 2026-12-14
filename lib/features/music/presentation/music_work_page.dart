import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/app_controls.dart';
import '../application/music_browse.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_catalog_pages.dart';

class MusicWorkPage extends ConsumerWidget {
  const MusicWorkPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      musicDetailPage(ref, '作品', musicWorkProvider(id), (work) {
        final visible = musicDetailTracks(ref, work.performances);
        final years = <int?, List<MusicTrack>>{};
        for (final track in visible) {
          (years[track.date?.year] ??= []).add(track);
        }
        final ordered = years.keys.toList()
          ..sort((a, b) => (b ?? 0).compareTo(a ?? 0));
        final tracks = [for (final year in ordered) ...years[year]!];
        final tags = [
          work.language,
          work.genre,
          work.mood,
        ].where((value) => value.isNotEmpty);
        final theme = Theme.of(context);
        final groups = <Widget>[];
        var start = 0;
        for (final year in ordered) {
          final count = years[year]!.length;
          groups.add(
            musicDetailSongs(
              context,
              tracks,
              start: start,
              count: count,
              heading: year == null ? '未注明日期' : '$year 年',
            ),
          );
          start += count;
        }
        return [
          SliverToBoxAdapter(
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  musicHeading(
                    context,
                    musicArtwork(
                      context,
                      width: 80,
                      cover: work.cover,
                      frame: work.frame,
                      members: work.members,
                    ),
                    work.title,
                    [
                      if (work.chineseTitle case final title?
                          when title != work.title)
                        title,
                      if (work.originalArtist case final artist?) '原唱 $artist',
                      if (tags.isNotEmpty) tags.join(' · '),
                      '唱过 ${work.count} 次',
                    ],
                  ),
                  if (work.firstDate != null || work.lastDate != null)
                    musicDateRange(context, work.firstDate, work.lastDate),
                  if (work.aliases.isNotEmpty)
                    Text(
                      '别名 ${work.aliases.join('、')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  MusicPlayActions(tracks: tracks),
                ],
              ),
            ),
          ),
          if (groups.isEmpty) musicDetailSongs(context, tracks) else ...groups,
        ];
      });
}
