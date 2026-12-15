import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_detail_views.dart';

class MusicSessionPage extends ConsumerStatefulWidget {
  const MusicSessionPage({super.key, required this.id});
  final String id;

  @override
  ConsumerState<MusicSessionPage> createState() => _MusicSessionPageState();
}

class _MusicSessionPageState extends ConsumerState<MusicSessionPage> {
  bool expanded = false;

  Future<void> _open(Uri url) async {
    final toast = captureAppToast(context);
    if (!await ref.read(externalLinkServiceProvider).open(url)) {
      toast('暂时无法打开录播');
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => musicDetailPage(ref, '场次', musicSessionProvider(widget.id), (session) {
    final tracks = musicDetailTracks(ref, session.performances);
    final theme = Theme.of(context);
    final replay = session.replayUrl;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          musicSessionDate(session.date),
          style: theme.textTheme.titleMedium?.copyWith(
            fontFeatures: AppTheme.tabular,
          ),
        ),
        if (session.title.isNotEmpty)
          Text(session.title, style: theme.textTheme.titleLarge),
        if (session.members.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final name in session.members) MemberTag(member: name),
            ],
          ),
        Text(
          [
            if (session.eventTag.isNotEmpty) session.eventTag,
            '${session.songCount} 首',
            if (session.replayDuration case final length?) musicLength(length),
          ].join(' · '),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: AppTheme.tabular,
          ),
        ),
        MusicPlayActions(
          tracks: tracks,
          fromReplay: true,
          playSemantics: '播放本场 ${tracks.length} 首曲目',
          onReplay: replay != null && replay.hasAuthority
              ? () => _open(replay)
              : null,
        ),
      ],
    );
    return [
      SliverToBoxAdapter(
        child: AppCard(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= AppTokens.medium;
              final image = musicArtwork(
                context,
                width: wide ? box.maxWidth.clamp(0, 960) / 3 : box.maxWidth,
                wide: true,
                cover: session.replayCover,
                frame: session.frame,
              );
              return wide
                  ? Row(
                      spacing: 16,
                      children: [
                        image,
                        Expanded(child: info),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [image, info],
                    );
            },
          ),
        ),
      ),
      musicDetailSongs(context, tracks),
      if (session.replays.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '录播来源',
            margin: const EdgeInsets.only(top: 20),
            children: [for (final replay in session.replays) _source(replay)],
          ),
        ),
      if (session.segments.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '未识别片段',
            margin: const EdgeInsets.only(top: 20),
            headerTrailing: session.segments.length <= 3
                ? null
                : AppButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    child: Text(expanded ? '收起' : '展开'),
                  ),
            children: [
              for (final segment
                  in expanded ? session.segments : session.segments.take(3))
                AppRow(
                  title: Text(segment.guess ?? '未识别'),
                  subtitle: Text(
                    '${musicLength(segment.start)} – ${musicLength(segment.end)}',
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                  trailing: const Icon(AppIcons.externalLink),
                  onTap: () => _open(segment.link),
                ),
            ],
          ),
        ),
    ];
  });

  Widget _source(FmReplaySource source) {
    final tier = switch (source.tier) {
      'official' => '官方',
      'erchuang' => '二创',
      'erchuang_legacy' => '旧二创',
      'fan_archive' => '粉丝录播',
      _ => '',
    };
    return AppRow(
      title: Text(source.title.isEmpty ? source.bvid : source.title),
      subtitle: Text(
        [
          if (tier.isNotEmpty) tier,
          if (source.uploader.isNotEmpty) source.uploader,
          ?source.partTitle,
          if (source.duration > Duration.zero) musicLength(source.duration),
        ].join(' · '),
        style: const TextStyle(fontFeatures: AppTheme.tabular),
      ),
      trailing: const Icon(AppIcons.externalLink),
      onTap: () => _open(
        source.url.hasAuthority
            ? source.url
            : biliVideoLink(source.bvid, page: source.page),
      ),
    );
  }
}
