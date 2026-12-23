import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../calendar/application/calendar_providers.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_detail_views.dart';
import 'music_feedback_panel.dart';
import 'music_sessions_view.dart';
import 'music_song_tile.dart';

part 'music_session_timeline.dart';

class MusicSessionPage extends ConsumerStatefulWidget {
  const MusicSessionPage({super.key, required this.id});
  final String id;

  /// Resolve the replay action while building a song's menu.
  static Uri? replayLinkOf(BuildContext context, String trackId) =>
      context.findAncestorStateOfType<_MusicSessionPageState>()?._link(trackId);

  @override
  ConsumerState<MusicSessionPage> createState() => _MusicSessionPageState();
}

class _MusicSessionPageState extends ConsumerState<MusicSessionPage> {
  FmReplaySource? _selected;

  FmReplaySource? _source(FmSession session) {
    final sources = session.replays;
    return sources.where((s) => s == _selected).firstOrNull ??
        sources.where((s) => s.primary).firstOrNull ??
        sources.firstOrNull;
  }

  Uri? _link(String trackId) {
    final session = ref.read(musicSessionProvider(widget.id)).requireValue;
    final source = _source(session);
    if (source == null) return null;
    return _replayLink(session, source, trackId);
  }

  Future<void> _open(Uri url) => openMusicWatch(
    links: ref.read(externalLinkServiceProvider),
    handler: ref.read(musicAudioHandlerProvider),
    toast: captureAppToast(context),
    link: url,
    failure: '暂时无法打开录播',
  );

  @override
  Widget build(BuildContext context) {
    final provider = musicSessionProvider(widget.id);
    final result = ref.watch(provider);
    if (!result.hasError) return musicDetailPage(ref, '场次', provider, _content);
    final error = result.error;
    return Scaffold(
      appBar: const AppPageBar(title: Text('场次')),
      body: Center(
        child: error is ApiFailure && error.kind == ApiFailureKind.notFound
            ? AppEmpty(
                title: '没有找到这一场',
                detail: '可以在场次列表里按日期或标题查找',
                actionLabel: '返回场次列表',
                onAction: () => openMusicSection(
                  context,
                  ref,
                  MusicSection.sessions,
                  sessions: musicSessionQuery,
                ),
              )
            : AppError(
                message: '场次加载失败',
                onRetry: () => ref.invalidate(provider),
              ),
      ),
    );
  }

  List<Widget> _content(FmSession session) {
    final tracks = musicDetailTracks(ref, session.performances);
    final replay = _replayLink(session, _source(session), null);
    final duration = session.replayDuration ?? Duration.zero;
    final timed = duration > Duration.zero;
    final blocks = timed ? _songBlocks(session) : const <_Block>[];
    final starts = <String, int>{};
    for (final block in blocks) {
      starts.putIfAbsent(tracks[block.index].id, () => block.start);
    }
    return [
      SliverToBoxAdapter(child: _header(session, tracks)),
      // As on the web: the replay opens even when its length is unknown,
      // and the timeline needs only the length.
      if (replay != null || timed)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Column(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Text(
                      '回放时间轴',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (replay != null)
                          AppButton.withIcon(
                            tonal: true,
                            icon: const Icon(AppIcons.externalLink),
                            label: const Text('看录播'),
                            onPressed: () => _open(replay),
                          ),
                        if (session.replays.length > 1)
                          Builder(
                            builder: (anchor) => AppButton(
                              tonal: true,
                              onPressed: () => _pick(anchor, session),
                              child: const Text('录播来源'),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                if (timed)
                  _Timeline(
                    key: ValueKey(session),
                    tracks: tracks,
                    blocks: blocks,
                    duration: duration.inMilliseconds,
                  ),
              ],
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Text('曲目', style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
      musicDetailSongs(
        context,
        tracks,
        place: MusicSongPlace.session,
        fromReplay: true,
        empty: '本场还没有收录曲目',
        noteOf: (track) => switch (starts[track.id]) {
          final ms? => '录播 ${_clock(ms)}',
          null => null,
        },
      ),
      SliverToBoxAdapter(
        child: MusicMissingButton(
          page: {
            'sessionId': session.id,
            'date': session.date.toIso8601String().substring(0, 10),
          },
        ),
      ),
    ];
  }

  Widget _header(FmSession session, List<MusicTrack> tracks) {
    final theme = Theme.of(context);
    final title = musicSessionTitle(session.title);
    final day = musicLocalDay(session.date);
    final month = ref.read(visibleMonthProvider.notifier);
    final selectedDay = ref.read(selectedCalendarDayProvider.notifier);
    final router = GoRouter.maybeOf(context);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title.name, style: theme.textTheme.titleLarge),
            ),
            AppMenu(
              tooltip: '场次操作',
              items: [
                AppMenuItem(
                  icon: AppIcons.link,
                  label: '复制链接',
                  onSelected: () => copyMusicLink(
                    asfmSessionPage(session.id),
                    captureAppToast(context),
                  ),
                ),
                AppMenuItem(
                  icon: AppIcons.daySchedule,
                  label: '看这天的日程',
                  onSelected: () {
                    month.state = DateTime.utc(day.year, day.month);
                    selectedDay.state = day;
                    router?.go('/calendar');
                  },
                ),
              ],
            ),
          ],
        ),
        if (session.members.isEmpty)
          const Text('A-SOUL')
        else
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final name in session.members)
                AppPressable(
                  shape: AppShape.pill,
                  onTap: () => context.push(musicMemberPath(name)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: MemberTag(member: name),
                  ),
                ),
            ],
          ),
        Text(
          [
            '${musicSessionDate(session.date)}${sessionHour(title.hour)}',
            if (session.replayDuration case final d? when d > Duration.zero)
              '录播 ${_clock(d.inMilliseconds)}',
            '${session.songCount} 首',
          ].join(' · '),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: AppTheme.tabular,
          ),
        ),
        if (title.tags.isNotEmpty)
          Text(title.tags.join(' '), style: theme.textTheme.bodySmall),
        MusicPlayActions(
          tracks: tracks,
          fromReplay: true,
          playSemantics: '播放本场 ${tracks.length} 首曲目',
        ),
      ],
    );
    return AppCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, box) {
          // On a phone the picture runs to the card's edges.
          final wide = box.maxWidth >= AppTokens.medium;
          final image = musicArtwork(
            context,
            width: wide ? box.maxWidth.clamp(0, 960) / 3 : box.maxWidth,
            wide: true,
            radius: wide ? AppTokens.smallRadius : 0,
            members: session.members,
            cover: session.replayCover,
            frame: session.frame,
          );
          return wide
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    spacing: 16,
                    children: [
                      image,
                      Expanded(child: info),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    image,
                    Padding(padding: const EdgeInsets.all(16), child: info),
                  ],
                );
        },
      ),
    );
  }

  Future<void> _pick(BuildContext anchor, FmSession session) async {
    final current = _source(session);
    final sources = session.replays;
    final picked = await showAppSheet<FmReplaySource>(
      context,
      anchorContext: anchor,
      maxWidth: 460,
      detents: const [.5, 1],
      builder: (context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppSection(
            header: Text(
              '录播来源，共 ${sources.length} 份',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontFeatures: AppTheme.tabular),
            ),
            children: [
              for (final s in sources)
                AppRow(
                  title: Text(
                    '${s.uploader.isEmpty ? s.title : s.uploader} P${s.page}',
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                  subtitle: Text(
                    [
                      ?s.partTitle,
                      switch (s.tier) {
                        'official' => '官方',
                        'erchuang' => '二创计画',
                        'erchuang_legacy' => '二创计画（前身）',
                        _ => '搬运',
                      },
                      if (s.primary)
                        '主录播'
                      else if (s.alignedOffsetMs != null ||
                          s.alignedIntervals.isNotEmpty)
                        '已对齐'
                      else
                        '未对齐，从开头播放',
                      if (s.duration > Duration.zero) musicLength(s.duration),
                    ].join('，'),
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                  selected: s == current,
                  trailing: s == current ? const Icon(AppIcons.check) : null,
                  onTap: () => Navigator.of(context).pop(s),
                ),
            ],
          ),
        ],
      ),
    );
    if (mounted && picked != null) setState(() => _selected = picked);
  }
}

String _clock(int ms) {
  final d = Duration(seconds: ms ~/ 1000);
  return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
