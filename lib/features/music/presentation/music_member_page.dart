import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/application/content_providers.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_detail_views.dart';
import 'music_playlist_detail.dart';
import 'music_song_tile.dart';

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

/// Whether the page lists everything the member sang instead of the songs
/// sung most, and the title that list is searched by.
final _everything = StateProvider.autoDispose.family<bool, String>(
  (ref, name) => false,
);
final _title = StateProvider.autoDispose.family<String, String>(
  (ref, name) => '',
);

MusicSongQuery _sungBy(String name, String title) => (
  q: title,
  scope: 'title',
  members: name,
  sungOnly: true,
  allMembers: false,
  year: null,
  sort: 'newest',
  graduated: true,
  versionType: null,
  language: null,
  genre: null,
  mood: null,
  singing: null,
  source: null,
  playableOnly: false,
  biliOnly: false,
  lyricsOnly: false,
  studioOnly: false,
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
      final everything = ref.watch(_everything(name));
      final title = ref.watch(_title(name));
      final query = _sungBy(name, title);
      final songs = everything && musicSearchTerm(title) != null
          ? ref.watch(musicSongListProvider(query))
          : null;
      final canPlay = everything
          ? songs != null &&
                songs.items.isNotEmpty &&
                (!songs.done ||
                    songs.items.any((song) => musicTrackPlayable(ref, song)))
          : count > 0;
      void play({bool shuffle = false}) => unawaited(
        everything
            ? ref
                  .read(musicAudioHandlerProvider)
                  .playCatalog(
                    ref.read(asfmApiProvider),
                    query,
                    mode: shuffle ? MusicPlayMode.shuffle : MusicPlayMode.list,
                  )
            : playMusicAll(ref, tracks, shuffle: shuffle),
      );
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
                      label: everything
                          ? const Text('播放全部')
                          : Text(
                              '播放热门曲目',
                              semanticsLabel:
                                  '播放热门曲目：${member.name}唱得最多的 $count 首',
                            ),
                      onPressed: canPlay ? play : null,
                    ),
                    AppButton.withIcon(
                      tonal: true,
                      icon: const Icon(AppIcons.shuffle),
                      label: const Text('随机播放'),
                      onPressed: canPlay ? () => play(shuffle: true) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: gap,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= AppTokens.compact;
                final views = SizedBox(
                  width: wide ? 64 + 112 * scale : null,
                  child: AppSegments<bool>(
                    values: const [false, true],
                    labelOf: (all) => all ? '全部演唱' : '唱得最多',
                    selected: everything,
                    onChanged: (all) =>
                        ref.read(_everything(name).notifier).state = all,
                  ),
                );
                if (!everything) {
                  return Align(alignment: Alignment.centerLeft, child: views);
                }
                final search = MusicSearchField(
                  value: title,
                  hintText: '搜索$name唱过的歌',
                  onChanged: (value) =>
                      ref.read(_title(name).notifier).state = value,
                );
                return wide
                    ? Row(
                        spacing: 12,
                        children: [
                          views,
                          Expanded(child: search),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [views, search],
                      );
              },
            ),
          ),
        ),
        if (everything)
          ..._sung(context, ref, songs, query)
        else if (popular.isLoading)
          const SliverPadding(
            padding: gap,
            sliver: SliverToBoxAdapter(
              child: Center(child: AppLoading.inline()),
            ),
          )
        else if (popular.hasError)
          SliverToBoxAdapter(
            child: AppError(
              compact: true,
              message: '热门曲目加载失败',
              onRetry: () => ref.invalidate(_popularTracks(member)),
            ),
          )
        else ...[
          musicDetailSongs(
            context,
            tracks,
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
        if (!everything && member.recentSessions.isNotEmpty)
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
        if (!everything && member.originalWorks.isNotEmpty)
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
        if (!everything && member.partners.isNotEmpty)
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
        if (!everything && years.isNotEmpty)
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

/// Everything the member sang that [query] finds, read on as the end comes
/// near. [songs] is null when the search has too many words.
List<Widget> _sung(
  BuildContext context,
  WidgetRef ref,
  MusicPagedList<MusicTrack>? songs,
  MusicSongQuery query,
) {
  if (songs == null) return [SliverToBoxAdapter(child: musicTooManyWords())];
  final tracks = songs.items;
  final name = query.members;
  if (tracks.isEmpty) {
    return [
      SliverToBoxAdapter(
        child: songs.failure != null
            ? AppError(
                message: '演唱加载失败',
                onRetry: () => unawaited(songs.retry()),
              )
            : songs.done
            ? AppEmpty(
                icon: AppIcons.noResults,
                title: '没有找到匹配的演唱',
                actionLabel: '清除搜索',
                onAction: query.q.isEmpty
                    ? null
                    : () => ref.read(_title(name).notifier).state = '',
              )
            : const AppLoading.list(),
      ),
    ];
  }
  final current = ref.watch(
    musicAudioHandlerProvider.select((handler) => handler.current?.id),
  );
  // The last row reads on once it is nearly in view.
  final length = tracks.length + (songs.done || songs.failure != null ? 0 : 1);
  return [
    SliverPadding(
      padding: const EdgeInsets.only(top: 12),
      sliver: DecoratedSliver(
        decoration: AppCard.decorationOf(context, lift: false),
        sliver: SliverList.builder(
          itemCount: length,
          itemBuilder: (context, index) {
            if (index == tracks.length) {
              scheduleMicrotask(songs.loadMore);
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: AppLoading.inline(size: 22)),
              );
            }
            return musicSongDivided(
              index,
              MusicSongTile(
                track: tracks[index],
                keyword: query.q,
                selected: tracks[index].id == current,
                onPlay: () =>
                    unawaited(playMusicCatalog(ref, query, tracks, index)),
              ),
              count: length,
            );
          },
        ),
      ),
    ),
    if (songs.failure != null)
      SliverToBoxAdapter(
        child: AppError(
          compact: true,
          message: '加载更多演唱失败',
          onRetry: () => unawaited(songs.retry()),
        ),
      ),
  ];
}
