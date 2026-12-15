import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/page_heading.dart';
import '../application/music_browse.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';

/// 电台: the radio's front page.
class MusicRadioView extends ConsumerWidget {
  const MusicRadioView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(musicSessionListProvider(musicSessionQuery));
    return MusicSectionScroll(
      section: MusicSection.radio,
      header: header,
      onRefresh: () async =>
          ref.invalidate(musicSessionListProvider(musicSessionQuery)),
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: MusicSearchField(
              value: '',
              hintText: '搜索曲库',
              onChanged: (_) {},
              onSubmitted: (q) {
                if (q.isEmpty) return;
                openMusicSection(
                  context,
                  ref,
                  MusicSection.songs,
                  songs: (
                    q: q,
                    scope: 'all',
                    allMembers: false,
                    members: '',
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
                  ),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 8),
            child: SectionHeading(
              title: '最近的场次',
              action: '全部场次',
              onAction: () => openMusicSection(
                context,
                ref,
                MusicSection.sessions,
                sessions: musicSessionQuery,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: sessions.items.isEmpty
              ? sessions.failure != null
                    ? AppError(message: '场次加载失败', onRetry: sessions.retry)
                    : const AppLoading.cards()
              : MusicShelfRow(
                  gutter: gutter,
                  itemWidth: 248,
                  children: [
                    for (final session in sessions.items.take(10))
                      MusicSessionCard(session: session),
                  ],
                ),
        ),
      ],
    );
  }
}
