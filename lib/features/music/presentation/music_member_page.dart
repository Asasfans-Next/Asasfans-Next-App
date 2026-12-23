import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/application/content_providers.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_detail_views.dart';
import 'music_playlist_detail.dart';

final _popularTracks = FutureProvider.autoDispose
    .family<List<MusicTrack>, FmMember>((ref, member) async {
      final ids = [
        for (final work in member.topWorks.take(20))
          ?(work.memberPreferredPerformanceId ??
              work.memberLatestPerformanceId),
      ];
      if (ids.isEmpty) return [];
      final result = await ref.watch(asfmApiProvider).lookup(ids);
      return {
        for (final id in ids)
          if (result.performances[id] case final song?) song.id: song.track,
      }.values.toList();
    });

final _expanded = StateProvider.autoDispose.family<bool, String>(
  (ref, name) => false,
);

class MusicMemberPage extends ConsumerWidget {
  const MusicMemberPage({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) => musicLibraryDetail(
    ref,
    '成员',
    musicMemberProvider(name),
    const AppEmpty(title: '没有找到这位成员', detail: '返回电台首页查看成员。'),
    (member) {
      final theme = Theme.of(context);
      final avatar = member.avatar == null
          ? ref.watch(memberAvatarsProvider)[member.name]
          : Uri.tryParse(member.avatar!);
      final tone = MemberTone.of(member.name, theme.brightness);
      final maximum = member.byYear.fold(
        1,
        (n, item) => math.max(n, item.count),
      );
      final years = member.byYear.toList()
        ..sort((a, b) => a.year.compareTo(b.year));
      final popular = ref.watch(_popularTracks(member));
      final tracks = popular.asData?.value ?? const <MusicTrack>[];
      final count = musicPlayableTracks(ref, tracks).length;
      final expanded = ref.watch(_expanded(name));
      final scale = MediaQuery.textScalerOf(context).scale(1);
      const digits = TextStyle(fontFeatures: AppTheme.tabular);
      const gap = EdgeInsets.only(top: 20);
      Widget section(String title, Widget content) => SliverToBoxAdapter(
        child: Padding(
          padding: gap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              content,
            ],
          ),
        ),
      );
      String date(DateTime value) =>
          value.toIso8601String().substring(0, 10).replaceAll('-', '.');
      return [
        SliverToBoxAdapter(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                musicHeading(
                  context,
                  (size) => DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: tone.color, width: 2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ContentAvatar(
                        name: member.name,
                        size: size - 12,
                        image: avatar,
                      ),
                    ),
                  ),
                  member.name,
                  [
                    if (member.firstDate != null && member.lastDate != null)
                      '${date(member.firstDate!)} 至 ${date(member.lastDate!)}',
                    '${member.sessions} 场直播',
                    '唱过 ${member.works} 首歌',
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton.withIcon(
                      primary: true,
                      icon: const Icon(AppIcons.play),
                      label: Text(
                        '播放热门曲目',
                        semanticsLabel: '播放热门曲目：${member.name}唱得最多的 $count 首',
                      ),
                      onPressed: count == 0
                          ? null
                          : () => playMusicAll(ref, tracks),
                    ),
                    AppButton.withIcon(
                      tonal: true,
                      icon: const Icon(AppIcons.shuffle),
                      label: const Text('随机播放'),
                      onPressed: count == 0
                          ? null
                          : () => playMusicAll(ref, tracks, shuffle: true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (popular.isLoading)
          section('唱得最多', const Center(child: AppLoading.inline()))
        else if (popular.hasError)
          section(
            '唱得最多',
            AppError(
              compact: true,
              message: '热门曲目加载失败',
              onRetry: () => ref.invalidate(_popularTracks(member)),
            ),
          )
        else if (tracks.isNotEmpty) ...[
          musicDetailSongs(
            context,
            tracks,
            heading: '唱得最多',
            count: expanded ? tracks.length : math.min(10, tracks.length),
          ),
          if (tracks.length > 10)
            SliverToBoxAdapter(
              child: Center(
                child: AppButton(
                  onPressed: () =>
                      ref.read(_expanded(name).notifier).state = !expanded,
                  child: Text(
                    expanded ? '收起曲目' : '展开 ${tracks.length} 首',
                    style: digits,
                  ),
                ),
              ),
            ),
        ],
        if (member.recentSessions.isNotEmpty)
          section(
            '最近的场次',
            MusicShelfRow(
              gutter: 0,
              itemWidth: 260,
              children: [
                for (final session in member.recentSessions)
                  MusicSessionCard(session: session),
              ],
            ),
          ),
        if (member.originalWorks.isNotEmpty)
          section(
            '原唱作品',
            MusicShelfRow(
              gutter: 0,
              itemWidth: 168,
              children: [
                for (final work in member.originalWorks)
                  musicWorkCard(context, work),
              ],
            ),
          ),
        if (member.partners.isNotEmpty)
          section(
            '合唱搭档',
            MusicShelfRow(
              gutter: 0,
              itemWidth: 120 * scale,
              children: [
                for (final partner in member.partners)
                  MusicMemberCard(
                    name: partner.name,
                    detail: '${partner.count} 次合唱',
                  ),
              ],
            ),
          ),
        if (years.isNotEmpty)
          section(
            '按年份的演唱数',
            AppCard(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = math.max(
                    64 * scale,
                    constraints.maxWidth / years.length,
                  );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final year in years)
                          SizedBox(
                            width: width,
                            child: Column(
                              spacing: 6,
                              children: [
                                Text(
                                  '${year.count}',
                                  style: digits,
                                  semanticsLabel: '演唱 ${year.count} 次',
                                ),
                                ColoredBox(
                                  color: tone.color,
                                  child: SizedBox(
                                    width: 28,
                                    height: 120 * year.count / maximum,
                                  ),
                                ),
                                Text(
                                  '${year.year}',
                                  style: digits,
                                  semanticsLabel: '${year.year} 年',
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ];
    },
  );
}
