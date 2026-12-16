import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/application/content_providers.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';

/// Whether [track] can play: a copy on this device, or the radio's last
/// word on it in this run. A track the radio has not described yet counts as
/// playable and the player finds out.
bool musicTrackPlayable(WidgetRef ref, MusicTrack track) =>
    ref.read(musicDownloadsProvider).of(track.id) != null ||
    (ref.read(asfmApiProvider).seen(track.id)?.hasAudio ?? true);

/// The tracks of [tracks] that [musicTrackPlayable] lets through, in order.
List<MusicTrack> musicPlayableTracks(
  WidgetRef ref,
  Iterable<MusicTrack> tracks,
) => [
  for (final track in tracks)
    if (musicTrackPlayable(ref, track)) track,
];

/// Plays the list a row sits in from that row, as the web radio's rows do:
/// the playable tracks of [tracks] become the queue, from [index]. The track
/// that is on pauses or resumes instead; one that cannot play does nothing.
Future<void> playMusicList(
  WidgetRef ref,
  List<MusicTrack> tracks,
  int index, {
  bool fromReplay = false,
}) async {
  final handler = ref.read(musicAudioHandlerProvider);
  final tapped = tracks[index];
  if (handler.current?.id == tapped.id) {
    return handler.playing ? handler.pause() : handler.play();
  }
  if (!musicTrackPlayable(ref, tapped)) return;
  final playable = musicPlayableTracks(ref, tracks);
  await handler.playTracks(
    playable,
    start: playable.indexOf(tapped),
    fromReplay: fromReplay,
  );
}

/// 播放全部 and 随机播放: the playable tracks of [tracks] from the first, or
/// shuffled into a new queue without changing the play mode. Does nothing
/// when none can play; callers disable the button then.
Future<void> playMusicAll(
  WidgetRef ref,
  Iterable<MusicTrack> tracks, {
  bool shuffle = false,
  bool fromReplay = false,
}) async {
  final playable = musicPlayableTracks(ref, tracks);
  if (playable.isEmpty) return;
  await ref
      .read(musicAudioHandlerProvider)
      .playTracks(playable, shuffle: shuffle, fromReplay: fromReplay);
}

/// Whether [session] has anything its play button could start: a preview
/// song with audio, a loaded song with audio, or a replay.
bool musicSessionPlayable(FmSession session) =>
    session.previewSongs.any((song) => song.hasAudio) ||
    session.performances.any((item) => item.hasAudio) ||
    session.replayBvid != null ||
    session.replayUrl != null;

/// The last session asked to play: songs that load after a later ask are
/// dropped, so the last tap wins.
Object? _sessionAsk;

/// Plays [session] as the web radio's session buttons do: its playable
/// songs, from the first one placed in the replay, from the replay where it
/// can. When that session is already playing from its replay, pauses or
/// resumes instead.
Future<void> playMusicSession(
  BuildContext context,
  WidgetRef ref,
  FmSession session,
) async {
  final handler = ref.read(musicAudioHandlerProvider);
  if (handler.fromReplay && handler.current?.sessionId == session.id) {
    return handler.playing ? handler.pause() : handler.play();
  }
  final title = musicSessionTitle(session.title).name;
  final ask = _sessionAsk = Object();
  final FmSession full;
  try {
    full = session.performances.isNotEmpty
        ? session
        : await ref.read(asfmApiProvider).session(session.id);
  } on Object {
    if (context.mounted && identical(ask, _sessionAsk)) {
      showAppToast(context, '曲目加载失败，请重试');
    }
    return;
  }
  if (!identical(ask, _sessionAsk)) return;
  final playable = [
    for (final item in full.performances)
      if (item.hasAudio) item,
  ];
  if (playable.isEmpty) {
    if (context.mounted) showAppToast(context, '$title没有可播放的演唱');
    return;
  }
  final start = playable.indexWhere((item) => item.anchors.isNotEmpty);
  await handler.playTracks(
    [for (final item in playable) item.track],
    start: math.max(start, 0),
    fromReplay: true,
  );
}

/// The round button that plays a session through [playMusicSession]:
/// pause while that session plays from its replay, a spinner while its
/// songs load.
class MusicSessionPlayButton extends ConsumerStatefulWidget {
  const MusicSessionPlayButton({super.key, required this.session});
  final FmSession session;

  @override
  ConsumerState<MusicSessionPlayButton> createState() =>
      _MusicSessionPlayButtonState();
}

class _MusicSessionPlayButtonState
    extends ConsumerState<MusicSessionPlayButton> {
  var _loading = false;

  Future<void> _play() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await playMusicSession(context, ref, widget.session);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final playing = ref.watch(
      musicAudioHandlerProvider.select(
        (h) => h.fromReplay && h.current?.sessionId == session.id && h.playing,
      ),
    );
    final title = musicSessionTitle(session.title).name;
    return AppButton.icon(
      tonal: true,
      tooltip: _loading
          ? '正在加载'
          : playing
          ? '暂停'
          : '播放：$title',
      onPressed: _loading ? null : () => unawaited(_play()),
      icon: _loading
          ? const AppLoading.inline(size: 16)
          : Icon(playing ? AppIcons.pause : AppIcons.play),
    );
  }
}

/// A session as a card on a shelf or in a grid: its picture, cleaned name,
/// singers, day and how many songs, with a play button. The card opens the
/// session.
class MusicSessionCard extends ConsumerWidget {
  const MusicSessionCard({super.key, required this.session});
  final FmSession session;

  static const _padding = 8.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = musicSessionTitle(session.title);
    final members = session.members.isNotEmpty
        ? session.members.join('、')
        : (session.host ?? 'A-SOUL');
    final date = session.date;
    final hour = title.hour == null ? '' : ' ${title.hour}点';
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        onTap: () => unawaited(context.push(musicSessionPath(session.id))),
        radius: AppTokens.cardRadius,
        child: Padding(
          padding: const EdgeInsets.all(_padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => musicArtwork(
                  context,
                  members: session.members,
                  cover: session.replayCover,
                  frame: session.frame,
                  width: constraints.maxWidth,
                  wide: true,
                  radius: AppShape.inner(AppTokens.cardRadius, _padding),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 0, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            members,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${date.month}月${date.day}日$hour · ${session.songCount} 首',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: AppTheme.tabular,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (musicSessionPlayable(session))
                      MusicSessionPlayButton(session: session),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A member as a card: avatar in her colour's ring, name and one line of
/// [detail]. Opens [onTap], her member page by default.
class MusicMemberCard extends ConsumerWidget {
  const MusicMemberCard({
    super.key,
    required this.name,
    required this.detail,
    this.avatar,
    this.onTap,
  });

  final String name;
  final String detail;
  final String? avatar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final image = avatar == null
        ? ref.watch(memberAvatarsProvider)[name]
        : Uri.tryParse(avatar!);
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        onTap: onTap ?? () => unawaited(context.push(musicMemberPath(name))),
        radius: AppTokens.cardRadius,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
          child: Column(
            children: [
              MemberRing(
                member: name,
                size: 56,
                child: ContentAvatar(name: name, image: image, size: 56),
              ),
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A playlist, work or song as a square card: [cover] (or a generated
/// one for [members]), [title] and one line of [detail].
class MusicPlaylistCard extends StatelessWidget {
  const MusicPlaylistCard({
    super.key,
    required this.title,
    required this.detail,
    required this.onTap,
    this.cover,
    this.frame,
    this.play,
    this.count,
    this.members = const [],
  });

  final String title;
  final String detail;
  final VoidCallback onTap;
  final String? cover;
  final String? frame;
  final Widget? play;
  final String? count;
  final List<String> members;

  static const _padding = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        onTap: onTap,
        radius: AppTokens.cardRadius,
        child: Padding(
          padding: const EdgeInsets.all(_padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => musicArtwork(
                      context,
                      cover: cover,
                      frame: frame,
                      members: members,
                      width: constraints.maxWidth,
                      radius: AppShape.inner(AppTokens.cardRadius, _padding),
                    ),
                  ),
                  if (play != null)
                    Positioned(right: 4, bottom: 4, child: play!),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                    if (count != null)
                      Text(
                        count!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cards of one width side by side, sliding sideways past the page's
/// [gutter]. The cards here keep one line per text, so they come out the
/// same height.
class MusicShelfRow extends StatelessWidget {
  const MusicShelfRow({
    super.key,
    required this.gutter,
    required this.itemWidth,
    required this.children,
  });

  final double gutter;
  final double itemWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: EdgeInsets.symmetric(horizontal: gutter),
    child: Row(
      spacing: AppTokens.itemGap,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final child in children) SizedBox(width: itemWidth, child: child),
      ],
    ),
  );
}
