import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';

/// Pages a song, session, work or curated playlist opens; ids are encoded
/// as one path segment.
String musicWorkPath(String id) => '/music/works/${Uri.encodeComponent(id)}';
String musicSessionPath(String id) =>
    '/music/sessions/${Uri.encodeComponent(id)}';
String musicMemberPath(String name) =>
    '/music/members/${Uri.encodeComponent(name)}';
String musicCatalogPath(String id) =>
    '/music/catalog/${Uri.encodeComponent(id)}';

class MusicSessionsSliver extends ConsumerWidget {
  const MusicSessionsSliver({super.key, required this.query});
  final MusicSessionQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _paged(
    context,
    ref.watch(musicSessionListProvider(query)),
    '场次',
    musicSessionRow,
  );
}

class MusicWorksSliver extends ConsumerWidget {
  const MusicWorksSliver({super.key, required this.query});
  final MusicWorkQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _paged(
    context,
    ref.watch(musicWorkListProvider(query)),
    '作品',
    musicWorkRow,
  );
}

Widget _paged<T>(
  BuildContext context,
  MusicPagedList<T> page,
  String noun,
  AppRow Function(BuildContext, T) row,
) {
  final items = page.items;
  if (items.isEmpty && page.done) {
    return SliverToBoxAdapter(child: AppEmpty(title: '没有符合条件的$noun'));
  }
  return SliverMainAxisGroup(
    slivers: [
      if (items.isNotEmpty)
        DecoratedSliver(
          decoration: AppCard.decorationOf(context, lift: false),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final child = row(context, items[i]);
              return i == 0
                  ? child
                  : Column(
                      children: [
                        Divider(indent: child.textStartIndent),
                        child,
                      ],
                    );
            },
          ),
        ),
      if (page.failure case final failure?)
        SliverToBoxAdapter(child: musicBrowseError(failure, noun, page.retry))
      else if (!page.done)
        SliverLayoutBuilder(
          builder: (context, constraints) {
            if (!page.loading) {
              if (constraints.remainingCacheExtent > 0) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) page.loadMore();
                });
              }
              return const SliverToBoxAdapter();
            }
            return SliverToBoxAdapter(
              child: items.isEmpty
                  ? const AppLoading.list()
                  : const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: AppLoading.inline()),
                    ),
            );
          },
        ),
    ],
  );
}

Widget musicBrowseError(Object error, String noun, VoidCallback retry) =>
    error is ApiFailure && error.kind == ApiFailureKind.notFound
    ? AppEmpty(title: '找不到该$noun')
    : AppError(
        message: error is ApiFailure ? error.message : '$noun加载失败',
        onRetry: retry,
      );

class MusicCatalogSliver extends ConsumerWidget {
  const MusicCatalogSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(musicCatalogPlaylistsProvider)
      .when(
        loading: () => const SliverToBoxAdapter(child: AppLoading.list()),
        error: (error, _) => SliverToBoxAdapter(
          child: musicBrowseError(
            error,
            '歌单',
            () => ref.invalidate(musicCatalogPlaylistsProvider),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const SliverToBoxAdapter(child: AppEmpty(title: '暂无精选歌单'));
          }
          final groups = <String, List<FmCatalogPlaylist>>{};
          for (final item in items) {
            (groups[item.category] ??= []).add(item);
          }
          return SliverList.list(
            children: [
              for (final group in groups.entries)
                AppSection(
                  header: group.key.isEmpty ? '其他' : group.key,
                  margin: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final item in group.value)
                      AppRow(
                        leadingWidth: 56,
                        leading: musicArtwork(
                          context,
                          cover: item.cover,
                          width: 56,
                        ),
                        title: _title(item.title),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.description.isNotEmpty)
                              Text(
                                item.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            Text(musicCatalogStats(item), style: _digits),
                          ],
                        ),
                        showChevron: true,
                        onTap: () => context.push(musicCatalogPath(item.id)),
                      ),
                  ],
                ),
            ],
          );
        },
      );
}

const _digits = TextStyle(fontFeatures: AppTheme.tabular);
Text _title(String value) => Text(
  value,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: const TextStyle(
    fontWeight: FontWeight.w600,
    fontFeatures: AppTheme.tabular,
  ),
);

String musicCatalogStats(FmCatalogPlaylist item) =>
    '${item.songCount} 首 · ${musicLength(item.duration)}';
String musicLength(Duration d) => d.inHours == 0
    ? musicDuration(d)
    : '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, "0")}:${(d.inSeconds % 60).toString().padLeft(2, "0")}';
String musicSessionDate(DateTime date) =>
    "${date.toIso8601String().substring(0, 10).replaceAll('-', '.')}  周${'一二三四五六日'[date.weekday - 1]}";

AppRow musicWorkRow(BuildContext context, FmWork work, {bool member = false}) =>
    AppRow(
      leadingWidth: 44,
      leading: musicArtwork(
        context,
        cover: work.cover,
        frame: work.frame,
        members: work.members,
        width: 44,
      ),
      title: _title(work.title),
      subtitle: Text(
        [
          ?work.originalArtist,
          if (member && work.memberCount != null)
            '她唱过 ${work.memberCount} 次'
          else
            '唱过 ${work.count} 次',
        ].join(' · '),
        style: _digits,
      ),
      showChevron: true,
      onTap: () => context.push(musicWorkPath(work.id)),
    );

AppRow musicSessionRow(BuildContext context, FmSession session) => AppRow(
  leadingWidth: 96,
  leading: musicArtwork(
    context,
    cover: session.replayCover,
    frame: session.frame,
    width: 96,
    wide: true,
  ),
  title: _title(musicSessionDate(session.date)),
  subtitle: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (session.members.isNotEmpty)
        Text.rich(
          TextSpan(
            children: [
              for (final name in session.members)
                TextSpan(
                  text: '$name  ',
                  style: TextStyle(
                    color: MemberTone.of(
                      name,
                      Theme.of(context).brightness,
                    ).text,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      if (session.title.isNotEmpty)
        Text(session.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ],
  ),
  value: Text('${session.songCount} 首', style: _digits),
  onTap: () => context.push(musicSessionPath(session.id)),
);

Widget musicArtwork(
  BuildContext context, {
  required double width,
  String? cover,
  String? frame,
  List<String> members = const [],
  bool wide = false,
}) {
  final height = wide ? width * 9 / 16 : width;
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final url = musicImageUrl(cover: cover, frame: frame, pixels: width * ratio);
  final colors = Theme.of(context).colorScheme;
  final fallback = wide
      ? ColoredBox(
          color: colors.surfaceContainerHigh,
          child: Icon(AppIcons.video, color: colors.onSurfaceVariant),
        )
      : MusicCover(members: members, size: width);
  return SizedBox(
    width: width,
    height: height,
    child: AppShape.clip(
      AppTokens.smallRadius,
      url == null
          ? fallback
          : Image(
              image: MediaImagePolicy.preview(
                Uri.parse(url),
                logicalWidth: width,
                logicalHeight: height,
                devicePixelRatio: ratio,
              ),
              fit: BoxFit.cover,
              frameBuilder: (_, child, index, _) =>
                  index == null ? fallback : child,
              errorBuilder: (_, _, _) => fallback,
            ),
    ),
  );
}
