import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_detail_views.dart';
import 'music_feedback_panel.dart';
import 'music_song_tile.dart';

part 'music_work_lineage.dart';

const _sorts = [
  ('newest', '最近在前'),
  ('oldest', '最早在前'),
  ('hot', '最热在前'),
  ('duration', '最长在前'),
];

final _member = StateProvider.autoDispose.family<String?, String>(
  (ref, id) => null,
);
final _type = StateProvider.autoDispose.family<String, String>((ref, id) => '');
final _sort = StateProvider.autoDispose.family<String, String>(
  (ref, id) => 'newest',
);

String _date(DateTime date) =>
    date.toIso8601String().substring(0, 10).replaceAll('-', '.');
String? _session(FmPerformance song) =>
    song.replayTitle == null ? null : musicSessionTitle(song.replayTitle!).name;
bool _matches(FmPerformance song, String? member) =>
    member == null ||
    (member == 'A-SOUL' ? song.members.isEmpty : song.members.contains(member));

int _chronological(FmPerformance a, FmPerformance b) {
  final order = (a.date?.millisecondsSinceEpoch ?? 0).compareTo(
    b.date?.millisecondsSinceEpoch ?? 0,
  );
  return order == 0 ? a.id.compareTo(b.id) : order;
}

class MusicWorkPage extends ConsumerWidget {
  const MusicWorkPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = musicWorkProvider(id);
    final result = ref.watch(provider);
    if (result.hasError) {
      final error = result.error;
      return Scaffold(
        appBar: const AppPageBar(title: Text('作品')),
        body: Center(
          child: SingleChildScrollView(
            child: result.isLoading
                ? const AppLoading.inline()
                : error is ApiFailure && error.kind == ApiFailureKind.notFound
                ? AppEmpty(
                    title: '没有找到这首作品',
                    detail: '可在作品列表搜索歌名或原唱。',
                    actionLabel: '回到作品列表',
                    onAction: () => openMusicSection(
                      context,
                      ref,
                      MusicSection.works,
                      works: musicWorkQuery,
                    ),
                  )
                : AppError(
                    message: '作品详情加载失败',
                    onRetry: () => ref.invalidate(provider),
                  ),
          ),
        ),
      );
    }
    return musicDetailPage(ref, '作品', provider, (work) {
      final all = work.performances.toList()..sort(_chronological);
      final member = ref.watch(_member(id));
      final type = ref.watch(_type(id));
      final sort = ref.watch(_sort(id));
      final versions = all.where((song) => _matches(song, member)).toList();
      final options = versions.map((song) => song.versionType).toSet();
      final visible = versions
          .where((song) => type.isEmpty || song.versionType == type)
          .toList();
      if (sort != 'oldest') {
        visible.sort((a, b) {
          final order = switch (sort) {
            'hot' => b.popularityScore.compareTo(a.popularityScore),
            'duration' => b.duration.compareTo(a.duration),
            _ => 0,
          };
          return order == 0 ? _chronological(b, a) : order;
        });
      }
      final tracks = musicPlayableTracks(ref, musicDetailTracks(ref, visible));
      final playable = tracks.length;
      final dated = all.where((song) => song.date != null).toList();
      final sessions = {for (final song in visible) song.id: _session(song)};
      final confirmed =
          work.artistConfidence == 'verified' ||
          work.artistConfidence == 'confirmed';
      final dates = {
        if (work.firstDate != null) _date(work.firstDate!),
        if (work.lastDate != null) _date(work.lastDate!),
      };
      return [
        SliverToBoxAdapter(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                musicHeading(
                  context,
                  (size) => musicArtwork(
                    context,
                    width: size,
                    cover: work.cover ?? work.performances.firstOrNull?.cover,
                    frame:
                        work.frame ??
                        (work.cover == null
                            ? work.performances.firstOrNull?.frame
                            : null),
                    members: work.members,
                  ),
                  work.title,
                  [
                    if (work.chineseTitle case final title?
                        when title != work.title)
                      title,
                    if (work.members.isNotEmpty)
                      work.members.join('、')
                    else if (all.any((song) => song.track.isRelease))
                      'A-SOUL',
                    if (work.originalArtist case final artist?)
                      '原唱 $artist${confirmed ? '' : '（待确认）'}'
                    else
                      '原唱 未登记',
                    if (work.adaptedFromArtist case final artist?)
                      '改编自 $artist',
                    [
                      if (work.language.isNotEmpty && work.language != '未知')
                        work.language,
                      '${work.count} 个版本',
                    ].join(' · '),
                  ],
                ),
                if (dates.isNotEmpty)
                  Text(
                    dates.join(' 至 '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                if (work.aliases.isNotEmpty)
                  Text(
                    '别名 ${work.aliases.join('、')}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                MusicPlayActions(
                  tracks: tracks,
                  playSemantics: '播放所选 $playable 个版本',
                  trailing: [
                    AppButton.icon(
                      tonal: true,
                      icon: const Icon(AppIcons.link),
                      tooltip: '复制链接',
                      onPressed: () => copyMusicLink(
                        asfmWorkPage(id),
                        captureAppToast(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (dated.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _Lineage(
                dated: dated,
                member: member,
                onChanged: (value) {
                  ref.read(_member(id).notifier).state = value;
                  if (type.isNotEmpty &&
                      !all.any(
                        (song) =>
                            _matches(song, value) && song.versionType == type,
                      )) {
                    ref.read(_type(id).notifier).state = '';
                  }
                },
              ),
            ),
          ),
        if (all.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: AppSegments<String>(
                      values: [
                        '',
                        ...musicVersionTypes.keys.where(options.contains),
                      ],
                      labelOf: (key) => musicVersionTypes[key]?.$1 ?? '全部',
                      selected: type,
                      onChanged: (value) =>
                          ref.read(_type(id).notifier).state = value,
                    ),
                  ),
                  musicSortMenu(
                    options: _sorts,
                    selected: sort,
                    onSelected: (value) =>
                        ref.read(_sort(id).notifier).state = value,
                  ),
                ],
              ),
            ),
          ),
        musicDetailSongs(
          context,
          musicDetailTracks(ref, visible),
          place: MusicSongPlace.work,
          noteOf: (track) => sessions[track.id],
          empty: '还没有收录演唱版本',
        ),
        SliverToBoxAdapter(
          child: MusicMissingButton(
            page: {'workId': work.id, 'title': work.title},
          ),
        ),
      ];
    });
  }
}
