import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';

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
    return MusicSectionScroll(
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
          sliver: valid
              ? MusicSessionsSliver(query: query)
              : SliverToBoxAdapter(child: musicTooManyWords()),
        ),
      ],
    );
  }
}
