import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../content/application/content_providers.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';

const _sessionSorts = [('newest', '最新'), ('oldest', '最早'), ('songs', '歌最多')];

/// 场次: the radio's live sessions, searched and filtered.
class MusicSessionsView extends ConsumerWidget {
  const MusicSessionsView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(musicSessionQueryProvider);
    void update(MusicSessionQuery next) =>
        ref.read(musicSessionQueryProvider.notifier).state = next;
    final valid = musicSearchTerm(query.q) != null;
    final thisYear = DateTime.now().year;
    final page = valid ? ref.watch(musicSessionListProvider(query)) : null;
    return MusicSectionScroll(
      canLoadMore:
          page != null && !page.loading && !page.done && page.failure == null,
      onLoadMore: page?.loadMore,
      section: MusicSection.sessions,
      header: header,
      resetKey: query,
      onRefresh: () async => ref.invalidate(musicSessionListProvider(query)),
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: MusicSearchField(
              value: query.q,
              hintText: '搜索场次',
              onChanged: (q) => update((
                q: q,
                members: query.members,
                year: query.year,
                songsOnly: query.songsOnly,
                sort: query.sort,
              )),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: musicToolRow(context, gutter, [
            MusicMembersMenu(
              members: query.members,
              onChanged: (members) => update((
                q: query.q,
                members: members,
                year: query.year,
                songsOnly: query.songsOnly,
                sort: query.sort,
              )),
            ),
            musicSortMenu(
              icon: AppIcons.year,
              options: [
                ('', '全部年份'),
                for (var year = thisYear; year >= 2020; year--)
                  ('$year', '$year 年'),
              ],
              selected: query.year == null ? '' : '${query.year}',
              onSelected: (value) => update((
                q: query.q,
                members: query.members,
                year: int.tryParse(value),
                songsOnly: query.songsOnly,
                sort: query.sort,
              )),
            ),
            musicSortMenu(
              icon: AppIcons.filter,
              options: const [('songs', '歌回场次'), ('all', '所有场次')],
              selected: query.songsOnly ? 'songs' : 'all',
              onSelected: (value) => update((
                q: query.q,
                members: query.members,
                year: query.year,
                songsOnly: value == 'songs',
                sort: query.sort,
              )),
            ),
            musicSortMenu(
              options: _sessionSorts,
              selected: query.sort,
              onSelected: (sort) => update((
                q: query.q,
                members: query.members,
                year: query.year,
                songsOnly: query.songsOnly,
                sort: sort,
              )),
            ),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: page != null
              ? _sessions(
                  context,
                  page,
                  query.sort != 'songs',
                  thisYear,
                  () => update(musicSessionQuery),
                )
              : SliverToBoxAdapter(child: musicTooManyWords()),
        ),
      ],
    );
  }
}

Widget _sessions(
  BuildContext context,
  MusicPagedList<FmSession> page,
  bool grouped,
  int year,
  VoidCallback reset,
) {
  final items = page.items;
  if (items.isEmpty && page.done) {
    return SliverToBoxAdapter(
      child: AppEmpty(
        title: '没有找到场次',
        detail: '试试换个关键词或调整筛选',
        actionLabel: '重置筛选',
        onAction: reset,
      ),
    );
  }
  final text = Theme.of(context).textTheme;
  return SliverMainAxisGroup(
    slivers: [
      if (items.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Text(
            '${page.total} 场',
            style: text.labelLarge?.copyWith(fontFeatures: AppTheme.tabular),
          ),
        ),
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, i) {
            final session = items[i];
            final date = session.date;
            final previous = i == 0 ? null : items[i - 1].date;
            final heading =
                grouped &&
                (date.year != previous?.year || date.month != previous?.month);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (heading)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      date.year == year
                          ? '${date.month}月'
                          : '${date.year}年${date.month}月',
                      style: text.titleLarge?.copyWith(
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _SessionCard(
                    key: ValueKey(session.id),
                    session: session,
                  ),
                ),
              ],
            );
          },
        ),
      ],
      if (page.failure != null)
        SliverToBoxAdapter(
          child: AppError(
            message: items.isEmpty ? '场次加载失败' : '加载更多场次',
            onRetry: page.retry,
          ),
        )
      else if (page.loading)
        SliverToBoxAdapter(
          child: items.isEmpty
              ? Semantics(label: '正在加载场次', child: const AppLoading.list())
              : const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: AppLoading.inline()),
                ),
        ),
    ],
  );
}

String sessionHour(int? hour) =>
    hour == null ? '' : ' ${hour.toString().padLeft(2, '0')}:00';

class _SessionCard extends ConsumerWidget {
  const _SessionCard({super.key, required this.session});
  final FmSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final title = musicSessionTitle(session.title);
    final avatars = ref.watch(memberAvatarsProvider);
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final date = session.date.toIso8601String().substring(0, 10);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 5,
      children: [
        Text(
          title.name,
          style: theme.textTheme.titleMedium,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final name in session.members)
              ContentAvatar(name: name, image: avatars[name], size: 20),
            Text(
              session.members.isEmpty ? 'A-SOUL' : session.members.join('、'),
              style: meta,
            ),
          ],
        ),
        Text(
          [
            '$date${sessionHour(title.hour)}',
            if (session.replayDuration case final d? when d > Duration.zero)
              musicLength(d),
            '${session.songCount} 首',
          ].join(' · '),
          style: meta,
        ),
        if (title.tags.isNotEmpty)
          Text(
            title.tags.join(' '),
            style: meta?.copyWith(color: theme.colorScheme.primary),
          ),
        if (session.previewSongs.isNotEmpty)
          Text(
            session.previewSongs.take(4).map((s) => s.title).join('、'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
      ],
    );
    return AppPressable(
      shape: AppShape.card,
      onTap: () => context.push(musicSessionPath(session.id)),
      child: AppCard(
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth < 440;
            final image = musicArtwork(
              context,
              width: narrow ? box.maxWidth : box.maxWidth.clamp(0, 800) * .28,
              wide: true,
              members: session.members,
              cover: session.replayCover,
              frame: session.frame,
            );
            final row = Row(
              spacing: 12,
              children: [
                if (!narrow) image,
                Expanded(child: info),
                if (session.songCount > 0)
                  MusicSessionPlayButton(session: session),
              ],
            );
            return narrow ? Column(spacing: 12, children: [image, row]) : row;
          },
        ),
      ),
    );
  }
}
