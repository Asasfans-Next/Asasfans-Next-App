import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';

const _workSorts = [('count', '唱得最多'), ('latest', '最近唱过'), ('title', '按歌名')];

/// 作品: the songs the members have sung, one row each.
class MusicWorksView extends ConsumerWidget {
  const MusicWorksView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(musicWorkQueryProvider);
    void update({String? q, String? members, String? sort}) =>
        ref.read(musicWorkQueryProvider.notifier).state = (
          q: q ?? query.q,
          members: members ?? query.members,
          language: query.language,
          genre: query.genre,
          originalOnly: query.originalOnly,
          studioOnly: query.studioOnly,
          sort: sort ?? query.sort,
        );
    final valid = musicSearchTerm(query.q) != null;
    return MusicSectionScroll(
      section: MusicSection.works,
      header: header,
      resetKey: query,
      onRefresh: () async => ref.invalidate(musicWorkListProvider(query)),
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: MusicSearchField(
              value: query.q,
              hintText: '搜索歌名、译名或原唱',
              onChanged: (q) => update(q: q),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: musicToolRow(context, gutter, [
            MusicMembersMenu(
              members: query.members,
              onChanged: (members) => update(members: members),
            ),
            musicSortMenu(
              options: _workSorts,
              selected: query.sort,
              onSelected: (sort) => update(sort: sort),
            ),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: valid
              ? MusicWorksSliver(query: query)
              : SliverToBoxAdapter(child: musicTooManyWords()),
        ),
      ],
    );
  }
}
