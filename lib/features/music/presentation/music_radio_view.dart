import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_song_tile.dart';

const _officialId = 'official-originals';
final _today = FutureProvider.autoDispose((ref) {
  final beijing = DateTime.now().toUtc().add(const Duration(hours: 8));
  return ref
      .watch(asfmApiProvider)
      .onThisDay(beijing.toIso8601String().substring(5, 10));
});
final _recent = FutureProvider.autoDispose(
  (ref) => ref.watch(asfmApiProvider).sessions(musicSessionQuery, limit: 10),
);
final _works = FutureProvider.autoDispose(
  (ref) => ref.watch(asfmApiProvider).works(musicWorkQuery, limit: 12),
);

typedef _Pick = ({String? mood, String? genre});
const _featured = (mood: null, genre: null);
final _selection = StateProvider<_Pick>((ref) => _featured);
// Keep only the last successful batch for each selection.
final _cache = StateProvider.family<FmPicks?, _Pick>((ref, pick) => null);
final _attempt = StateProvider.autoDispose.family<int?, _Pick>(
  (ref, pick) => null,
);

MusicSongQuery _songs({String q = '', _Pick? pick}) => (
  q: q,
  members: musicSongQuery.members,
  year: musicSongQuery.year,
  sort: pick == _featured ? 'hot' : musicSongQuery.sort,
  scope: musicSongQuery.scope,
  allMembers: musicSongQuery.allMembers,
  graduated: musicSongQuery.graduated,
  mood: pick?.mood,
  singing: musicSongQuery.singing,
  source: musicSongQuery.source,
  playableOnly: pick != null,
  biliOnly: musicSongQuery.biliOnly,
  versionType: musicSongQuery.versionType,
  language: musicSongQuery.language,
  genre: pick?.genre,
  lyricsOnly: musicSongQuery.lyricsOnly,
  studioOnly: musicSongQuery.studioOnly,
  sungOnly: musicSongQuery.sungOnly,
);

class MusicRadioView extends ConsumerWidget {
  const MusicRadioView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = ref.watch(_selection);
    final cached = ref.watch(_cache(pick));
    final batch = ref.watch(_attempt(pick)) ?? cached?.batch ?? 0;
    final request = musicPicksProvider((
      mood: pick.mood,
      genre: pick.genre,
      batch: batch,
    ));
    final AsyncValue<FmPicks> picks;
    if (cached != null && cached.batch == batch) {
      picks = AsyncData(cached);
    } else {
      picks = ref.watch(request);
      ref.listen(request, (_, next) {
        if (next.asData case final data?) {
          ref.read(_cache(pick).notifier).state = data.value;
        }
      });
    }
    final facets = ref.watch(musicFacetsProvider(musicSongQuery));
    final today = ref.watch(_today);
    final recent = ref.watch(_recent);
    final members = ref.watch(musicMembersProvider);
    final lists = ref.watch(musicCatalogPlaylistsProvider);
    final official = lists.asData?.value.any((p) => p.id == _officialId) == true
        ? ref.watch(musicCatalogPlaylistProvider(_officialId))
        : null;
    final works = ref.watch(_works);
    final failed = [
      picks,
      facets,
      today,
      recent,
      members,
      lists,
      works,
    ].every((v) => v.hasError && !v.isLoading);

    Future<void> refresh() async {
      ref.invalidate(_cache(pick));
      ref.read(_attempt(pick).notifier).state = batch;
      ref.invalidate(request);
      ref.invalidate(musicFacetsProvider(musicSongQuery));
      ref.invalidate(_today);
      ref.invalidate(_recent);
      ref.invalidate(musicMembersProvider);
      ref.invalidate(musicCatalogPlaylistsProvider);
      ref.invalidate(musicCatalogPlaylistProvider(_officialId));
      ref.invalidate(_works);
    }

    return MusicSectionScroll(
      section: MusicSection.radio,
      header: header,
      onRefresh: refresh,
      slivers: (context, gutter) {
        Widget inset(Widget child, {double top = 20, double bottom = 0}) =>
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, top, gutter, bottom),
                child: child,
              ),
            );
        return [
          inset(
            MusicSearchField(
              value: '',
              hintText: '搜索曲库',
              onChanged: (_) {},
              onSubmitted: (q) {
                if (q.isNotEmpty) {
                  openMusicSection(
                    context,
                    ref,
                    MusicSection.songs,
                    songs: _songs(q: q),
                  );
                }
              },
            ),
            top: 12,
          ),
          if (failed)
            inset(AppError(message: '电台加载失败', onRetry: refresh))
          else ...[
            inset(
              _picksCard(
                context,
                ref,
                pick,
                picks,
                facets,
                () => ref.invalidate(request),
              ),
            ),
            if (today.asData?.value.items.isEmpty != true) ...[
              inset(const SectionHeading(title: '那年今天'), bottom: 8),
              SliverToBoxAdapter(
                child: _block(
                  today,
                  '那年今天',
                  () => ref.invalidate(_today),
                  (day) => _todayCards(
                    context,
                    gutter,
                    day,
                    members.asData?.value ?? const [],
                  ),
                ),
              ),
            ],
            if (recent.asData?.value.items.isEmpty != true) ...[
              inset(
                SectionHeading(
                  title: '最近的场次',
                  action: '全部场次',
                  onAction: () => openMusicSection(
                    context,
                    ref,
                    MusicSection.sessions,
                    sessions: musicSessionQuery,
                  ),
                ),
                bottom: 8,
              ),
              SliverToBoxAdapter(
                child: _block(
                  recent,
                  '场次',
                  () => ref.invalidate(_recent),
                  (page) => MusicShelfRow(
                    gutter: gutter,
                    itemWidth: 248,
                    children: [
                      for (final session in page.items.take(10))
                        MusicSessionCard(
                          session: session,
                          key: ValueKey(session.id),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (members.asData?.value.isEmpty != true) ...[
              inset(const SectionHeading(title: '成员'), bottom: 8),
              SliverToBoxAdapter(
                child: _block(
                  members,
                  '成员',
                  () => ref.invalidate(musicMembersProvider),
                  (items) => MusicShelfRow(
                    gutter: gutter,
                    itemWidth: 136,
                    children: [
                      for (final member in items)
                        if (asfmMembers.contains(member.name))
                          MusicMemberCard(
                            name: member.name,
                            avatar: member.avatar,
                            detail: '${member.performances} 次演唱',
                          ),
                    ],
                  ),
                ),
              ),
            ],
            SliverToBoxAdapter(
              child: _Lists(
                gutter: gutter,
                lists: lists,
                official: official,
                works: works,
              ),
            ),
          ],
        ];
      },
    );
  }
}

const _loading = Padding(
  padding: EdgeInsets.all(24),
  child: Center(child: AppLoading.inline()),
);

Widget _block<T>(
  AsyncValue<T> state,
  String name,
  VoidCallback retry,
  Widget Function(T) content,
) => state.when(
  skipLoadingOnRefresh: false,
  data: content,
  loading: () => _loading,
  error: (_, _) =>
      AppError(compact: true, message: '$name加载失败', onRetry: retry),
);

const _genres = [
  '流行',
  '抒情情歌',
  '甜美轻快',
  '粤语经典',
  '古风',
  '二次元·ACG',
  '日系流行',
  '欧美流行',
  '韩流·K-Pop',
  '原声·OST',
  '民谣',
  '摇滚',
  'R&B·说唱',
  '舞曲·电音',
  '爵士·蓝调',
  '戏腔·民族',
  '官方原创',
  '同人二创',
  '儿歌·整活',
];
const _moods = ['治愈温暖', '元气甜美', '伤感催泪', '浪漫深情', '燃向热血', '慵懒氛围', '国风雅韵', '搞怪整活'];

List<String> _rank(List<String> names, Map<String, int> counts) =>
    [...names]..sort((a, b) {
      final order = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      return order != 0 ? order : names.indexOf(a).compareTo(names.indexOf(b));
    });

Widget _strip(double gutter, List<Widget> choices) => SingleChildScrollView(
  scrollDirection: Axis.horizontal,
  padding: EdgeInsets.symmetric(horizontal: gutter),
  child: Row(spacing: 8, children: choices),
);

Widget _picksCard(
  BuildContext context,
  WidgetRef ref,
  _Pick pick,
  AsyncValue<FmPicks> picks,
  AsyncValue<FmFacets> facets,
  VoidCallback retry,
) {
  final data = picks.isLoading ? null : picks.asData?.value;
  final tracks = [
    for (final item in data?.items ?? const <FmPerformance>[]) item.track,
  ];
  final selection = ref.read(_selection.notifier);
  Widget menu(
    String label,
    String? selected,
    List<String> names,
    Map<String, int> counts,
    _Pick Function(String) choose,
  ) => AppMenu(
    items: [
      if (selected != null)
        AppMenuItem(
          label: '清除$label',
          onSelected: () => selection.state = _featured,
        ),
      for (final name in names)
        AppMenuItem(
          label: '$name  ${counts[name] ?? 0}',
          enabled: (counts[name] ?? 0) > 0,
          selected: name == selected,
          onSelected: () =>
              selection.state = name == selected ? _featured : choose(name),
        ),
    ],
    builder: (context, toggle, open) => AppButton(
      tonal: true,
      selected: open || selected != null,
      onPressed: toggle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              selected == null ? label : '$label · $selected',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(AppIcons.expand),
        ],
      ),
    ),
  );
  final theme = Theme.of(context);
  return AppCard(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text('精选', style: theme.textTheme.titleLarge),
              _block(
                facets,
                '曲风和情绪',
                () => ref.invalidate(musicFacetsProvider(musicSongQuery)),
                (options) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    menu(
                      '曲风',
                      pick.genre,
                      [..._rank(_genres, options.byGenre), '其他'],
                      options.byGenre,
                      (value) => (genre: value, mood: null),
                    ),
                    menu(
                      '情绪',
                      pick.mood,
                      _rank(_moods, options.byMood),
                      options.byMood,
                      (value) => (genre: null, mood: value),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton.withIcon(
                    primary: true,
                    icon: const Icon(AppIcons.play),
                    onPressed: tracks.any((t) => musicTrackPlayable(ref, t))
                        ? () => playMusicAll(ref, tracks)
                        : null,
                    label: const Text('播放全部'),
                  ),
                  AppButton(
                    tonal: true,
                    onPressed: tracks.length < 12
                        ? null
                        : () => ref.read(_attempt(pick).notifier).state =
                              data!.batch + 1,
                    child: const Text('换一批'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (picks.isLoading)
          _loading
        else if (picks.hasError)
          AppError(compact: true, message: '这组歌没加载出来', onRetry: retry)
        else if (tracks.isEmpty)
          const AppEmpty(compact: true, title: '这一类暂时没有能播放的歌')
        else
          _Rows(tracks: tracks, split: true),
        Center(
          child: AppButton(
            onPressed: () => openMusicSection(
              context,
              ref,
              MusicSection.songs,
              songs: _songs(pick: pick),
            ),
            child: const Text('在曲库里看全部'),
          ),
        ),
      ],
    ),
  );
}

class _Rows extends ConsumerWidget {
  const _Rows({required this.tracks, this.split = false});
  final List<MusicTrack> tracks;
  final bool split;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final two = split && box.maxWidth >= AppTokens.expanded;
        Widget column(int start, int end) => Column(
          children: [
            for (var i = start; i < end; i++)
              musicSongDivided(
                i - start,
                MusicSongTile(
                  track: tracks[i],
                  selected: tracks[i].id == current,
                  availableWidth: two ? box.maxWidth / 2 : box.maxWidth,
                  onPlay: () => playMusicList(ref, tracks, i),
                ),
              ),
          ],
        );
        if (!two) {
          return column(0, split ? tracks.length : math.min(3, tracks.length));
        }
        final half = (tracks.length + 1) ~/ 2;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(0, half)),
            Expanded(child: column(half, tracks.length)),
          ],
        );
      },
    );
  }
}

String _trackPath(FmPerformance item) => item.sessionId == null
    ? musicWorkPath(item.workId)
    : musicSessionPath(item.sessionId!);

Widget _todayCards(
  BuildContext context,
  double gutter,
  FmOnThisDay day,
  List<FmMember> members,
) {
  final groups = <Object, List<FmPerformance>>{};
  final items = day.items.indexed.toList()
    ..sort((a, b) {
      final byYear = b.$2.year.compareTo(a.$2.year);
      return byYear == 0 ? a.$1.compareTo(b.$1) : byYear;
    });
  for (final (_, item) in items) {
    (groups[item.sessionId ?? item.date ?? item.year] ??= []).add(item);
  }
  final avatars = {
    for (final m in members)
      if (m.avatar != null) m.name: Uri.tryParse(m.avatar!),
  };
  final theme = Theme.of(context);
  Widget card(List<FmPerformance> group) {
    final first = group.first;
    final names = {for (final item in group) ...item.members}.toList();
    final title = first.sessionId == null
        ? '当天的投稿'
        : (first.replayTitle ?? '').isEmpty
        ? '这一天的直播'
        : musicSessionTitle(first.replayTitle!).name;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppPressable(
            onTap: () => context.push(_trackPath(first)),
            radius: AppTokens.cardRadius,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                spacing: 12,
                children: [
                  musicArtwork(
                    context,
                    width: MediaQuery.sizeOf(context).width < 480 ? 96 : 120,
                    wide: true,
                    frame: day.sessionFrames[first.sessionId] ?? first.frame,
                    cover: first.cover,
                    members: names,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        DefaultTextStyle(
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: AppTheme.tabular,
                          ),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              Text('${first.year} 年 ·'),
                              for (final name in names)
                                ContentAvatar(
                                  name: name,
                                  image: avatars[name],
                                  size: 18,
                                ),
                              if (names.isNotEmpty)
                                Text('${names.join('、')} ·'),
                              Text('${group.length} 首'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _Rows(tracks: [for (final item in group) item.track]),
        ],
      ),
    );
  }

  return LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth - 2 * gutter;
      if (box.maxWidth < AppTokens.medium) {
        return MusicShelfRow(
          gutter: gutter,
          itemWidth: math.min(380, width),
          children: groups.values.map(card).toList(),
        );
      }
      const gap = AppTokens.itemGap;
      final columns = math.max(1, ((width + gap) / (320 + gap)).floor());
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final group in groups.values)
              SizedBox(
                width: (width + gap) / columns - gap,
                child: card(group),
              ),
          ],
        ),
      );
    },
  );
}

final _category = StateProvider<String?>((ref) => null);

class _Lists extends ConsumerWidget {
  const _Lists({
    required this.gutter,
    required this.lists,
    required this.official,
    required this.works,
  });
  final double gutter;
  final AsyncValue<List<FmCatalogPlaylist>> lists;
  final AsyncValue<FmCatalogPlaylist>? official;
  final AsyncValue<FmPage<FmWork>> works;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = official?.asData?.value.items ?? const <FmPerformance>[];
    final popular = works.asData?.value.items ?? const <FmWork>[];
    final catalog = lists.asData?.value ?? const <FmCatalogPlaylist>[];
    final categories = <String>{
      if (songs.isNotEmpty) '官方曲目',
      if (popular.isNotEmpty) '唱得最多',
      for (final list in catalog)
        if (list.category != '情绪电台' && list.category != '曲风专区') list.category,
    };
    final selected = ref.watch(_category);
    final current = categories.contains(selected)
        ? selected
        : categories.firstOrNull;
    final loading =
        lists.isLoading || works.isLoading || official?.isLoading == true;
    if (categories.isEmpty &&
        !loading &&
        !lists.hasError &&
        !works.hasError &&
        official?.hasError != true) {
      return const SizedBox.shrink();
    }

    void more() {
      switch (current) {
        case '官方曲目':
          context.push(musicCatalogPath(_officialId));
        case '唱得最多':
          openMusicSection(
            context,
            ref,
            MusicSection.works,
            works: musicWorkQuery,
          );
        default:
          openMusicSection(
            context,
            ref,
            MusicSection.playlists,
            category: current,
          );
      }
    }

    Widget workCard(FmWork work) {
      final artist = work.originalArtist;
      return MusicPlaylistCard(
        title: work.title,
        cover: work.cover,
        frame: work.frame,
        members: work.members,
        detail: [
          if (artist != null && artist.isNotEmpty)
            work.artistConfidence == 'unverified' ? '$artist（待确认）' : artist,
          '${work.count} 次演唱',
        ].join(' · '),
        onTap: () => context.push(musicWorkPath(work.id)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 8),
          child: SectionHeading(
            title: '歌单',
            action: current == null
                ? null
                : current == '唱得最多'
                ? '全部作品'
                : '查看歌单',
            onAction: current == null ? null : more,
          ),
        ),
        if (loading) _loading,
        if (lists.hasError && !lists.isLoading)
          AppError(
            compact: true,
            message: '歌单加载失败',
            onRetry: () => ref.invalidate(musicCatalogPlaylistsProvider),
          ),
        if (official?.hasError == true && !official!.isLoading)
          AppError(
            compact: true,
            message: '官方曲目加载失败',
            onRetry: () =>
                ref.invalidate(musicCatalogPlaylistProvider(_officialId)),
          ),
        if (works.hasError && !works.isLoading)
          AppError(
            compact: true,
            message: '作品加载失败',
            onRetry: () => ref.invalidate(_works),
          ),
        if (current != null) ...[
          _strip(gutter, [
            for (final name in categories)
              AppChoice(
                label: Text(name),
                selected: name == current,
                onSelected: (_) => ref.read(_category.notifier).state = name,
              ),
          ]),
          const SizedBox(height: 12),
          MusicShelfRow(
            key: ValueKey(current),
            gutter: gutter,
            itemWidth: 168,
            children: [
              if (current == '官方曲目')
                for (final song in songs)
                  MusicPlaylistCard(
                    title: song.title,
                    detail: song.members.join('、'),
                    cover: song.cover,
                    frame: song.frame,
                    members: song.members,
                    onTap: () => context.push(_trackPath(song)),
                  )
              else if (current == '唱得最多')
                for (final work in popular) workCard(work)
              else
                for (final list in catalog)
                  if (list.category == current)
                    MusicPlaylistCard(
                      title: list.title,
                      detail: '${list.songCount} 首',
                      cover: list.cover,
                      onTap: () => context.push(musicCatalogPath(list.id)),
                    ),
            ],
          ),
        ],
      ],
    );
  }
}
