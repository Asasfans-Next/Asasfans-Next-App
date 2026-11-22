import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/glass/app_glass_navigation.dart';
import '../../../shared/widgets/glass/app_glass_surface.dart';
import '../../preferences/application/preferences_controller.dart';
import '../application/music_audio_handler.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';
import 'music_song_tile.dart';

/// The playing song's colours, run in from the player's leading edge
/// ([axis] horizontal, from the left; vertical, from the top) and gone by
/// [reach] of the way across, so the controls sit on the plain surface.
Gradient musicWash(
  List<String> members,
  Brightness brightness, {
  Axis axis = Axis.horizontal,
  double reach = .62,
}) {
  final alpha = brightness == Brightness.dark ? .32 : .30;
  // The singers' own colours: the cover's deeper shade for one singer
  // would only grey the wash.
  final tones = [
    for (final member in members.take(2))
      AppTheme.memberColors[member] ?? AppTheme.dianaPink,
  ];
  if (tones.isEmpty) tones.add(AppTheme.dianaPink);
  return LinearGradient(
    begin: axis == Axis.horizontal ? Alignment.centerLeft : Alignment.topCenter,
    end: axis == Axis.horizontal
        ? Alignment.centerRight
        : Alignment.bottomCenter,
    colors: [
      for (final tone in tones) tone.withValues(alpha: alpha),
      tones.last.withValues(alpha: 0),
    ],
    stops: [0, if (tones.length > 1) reach * .45, reach],
  );
}

/// The players' surface: the glass of the dock and the rail, washed in the
/// playing song's colours. Taps inside ripple within its corners.
class MusicPlayerSurface extends StatelessWidget {
  const MusicPlayerSurface({
    super.key,
    required this.members,
    required this.radius,
    required this.child,
    this.axis = Axis.horizontal,
    this.reach = .62,
  });
  final List<String> members;
  final double radius;
  final Axis axis;
  final double reach;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppGlassSurface(
    radius: radius,
    wash: musicWash(
      members,
      Theme.of(context).brightness,
      axis: axis,
      reach: reach,
    ),
    child: Material(
      type: MaterialType.transparency,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

/// Where the song is, draggable. The thumb follows the finger and the song
/// seeks once, on release, rather than on every frame of the drag.
class MusicProgress extends StatefulWidget {
  const MusicProgress({super.key, required this.handler, this.dense = false});
  final MusicAudioHandler handler;

  /// The times beside the track rather than under it, for the desktop bar.
  final bool dense;

  @override
  State<MusicProgress> createState() => _MusicProgressState();
}

class _MusicProgressState extends State<MusicProgress> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final handler = widget.handler;
    final total = handler.duration.inMilliseconds.toDouble();
    final value =
        _dragging ??
        handler.position.inMilliseconds.clamp(0, math.max(total, 0)).toDouble();
    // The dense bar sits on glass, and takes its ink from the surface.
    final ink = widget.dense ? DefaultTextStyle.of(context).style.color : null;
    final time = theme.textTheme.labelSmall?.copyWith(
      color: ink?.withValues(alpha: .7) ?? theme.colorScheme.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        inactiveTrackColor:
            ink?.withValues(alpha: .16) ??
            theme.colorScheme.surfaceContainerHigh,
      ),
      child: Slider(
        value: math.min(value, total > 0 ? total : 1),
        max: total > 0 ? total : 1,
        onChanged: total > 0
            ? (value) => setState(() => _dragging = value)
            : null,
        onChangeEnd: total > 0
            ? (value) {
                setState(() => _dragging = null);
                unawaited(handler.seek(Duration(milliseconds: value.round())));
              }
            : null,
      ),
    );
    final position = Text(
      musicDuration(Duration(milliseconds: value.round())),
      style: time,
    );
    final length = Text(musicDuration(handler.duration), style: time);
    if (widget.dense) {
      return Row(
        children: [
          position,
          Expanded(child: slider),
          length,
        ],
      );
    }
    return Column(
      children: [
        slider,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [position, length],
          ),
        ),
      ],
    );
  }
}

/// The round play button music apps lead their controls with, in the
/// primary colour: the one solid control of a player.
class MusicPlayButton extends StatelessWidget {
  const MusicPlayButton({super.key, required this.handler, this.size = 30});
  final MusicAudioHandler handler;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: math.max(size, math.max(42, AppTokens.touchTarget(context))),
      child: FilledButton(
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          shape: const CircleBorder(),
          backgroundColor: Colors.transparent,
          foregroundColor: colors.onPrimary,
          disabledBackgroundColor: Colors.transparent,
        ),
        onPressed: handler.loading
            ? null
            : () => handler.playing ? handler.pause() : handler.play(),
        child: Ink(
          width: size,
          height: size,
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            color: colors.primary.withValues(alpha: handler.loading ? .6 : 1),
          ),
          child: Center(
            child: handler.loading
                ? SizedBox.square(
                    dimension: size * .4,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onPrimary,
                    ),
                  )
                : Icon(
                    handler.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: size * .58,
                    semanticLabel: handler.playing ? '暂停' : '播放',
                  ),
          ),
        ),
      ),
    );
  }
}

class MusicShuffleButton extends StatelessWidget {
  const MusicShuffleButton({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: handler.shuffled ? '关闭随机播放' : '随机播放',
    selected: handler.shuffled,
    onPressed: () => handler.setShuffleMode(
      handler.shuffled
          ? AudioServiceShuffleMode.none
          : AudioServiceShuffleMode.all,
    ),
    icon: const Icon(Icons.shuffle_rounded),
  );
}

/// The sleep timer: a moon while it is off, the time left once it is on.
class MusicSleepButton extends StatelessWidget {
  const MusicSleepButton({
    super.key,
    required this.handler,
    this.compact = false,
  });
  final MusicAudioHandler handler;

  /// Shorter words, for a bar that large text has filled.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final left = handler.sleepAt?.difference(DateTime.now());
    final label = handler.sleepAfterSong
        ? (compact ? '播完' : '播完这首')
        : left == null
        ? null
        : '${math.max(1, (left.inSeconds / 60).ceil())} ${compact ? '分' : '分钟'}';
    return MenuAnchor(
      menuChildren: [
        for (final minutes in const [15, 30, 60, 90])
          MenuItemButton(
            onPressed: () => handler.setSleepTimer(Duration(minutes: minutes)),
            child: Text('$minutes 分钟后停止'),
          ),
        MenuItemButton(
          onPressed: () => handler.setSleepTimer(null, afterSong: true),
          child: const Text('播完这首停止'),
        ),
        if (label != null)
          MenuItemButton(
            onPressed: () => handler.setSleepTimer(null),
            child: const Text('关闭定时'),
          ),
      ],
      builder: (context, menu, _) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        return label == null
            ? AppButton.icon(
                tooltip: '定时停止',
                onPressed: toggle,
                icon: const Icon(Icons.bedtime_rounded),
              )
            : AppButton.withIcon(
                onPressed: toggle,
                icon: const Icon(Icons.bedtime_rounded),
                label: Text(
                  label,
                  style: const TextStyle(fontFeatures: AppTheme.tabular),
                ),
              );
      },
    );
  }
}

class MusicRepeatButton extends StatelessWidget {
  const MusicRepeatButton({super.key, required this.handler});
  final MusicAudioHandler handler;
  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: switch (handler.repeat) {
      AudioServiceRepeatMode.none => '顺序播放',
      AudioServiceRepeatMode.one => '单曲循环',
      _ => '列表循环',
    },
    selected: handler.repeat != AudioServiceRepeatMode.none,
    onPressed: () => handler.setRepeatMode(switch (handler.repeat) {
      AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
      AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
      _ => AudioServiceRepeatMode.none,
    }),
    icon: Icon(
      handler.repeat == AudioServiceRepeatMode.one
          ? Icons.repeat_one_rounded
          : Icons.repeat_rounded,
    ),
  );
}

/// The playing song's cover, title and who sang, as the players lead.
class MusicNowPlaying extends StatelessWidget {
  const MusicNowPlaying({super.key, required this.track, required this.cover});
  final MusicTrack track;
  final double cover;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Always on a player's glass: the surface's ink, not the page's.
    final ink =
        DefaultTextStyle.of(context).style.color ?? theme.colorScheme.onSurface;
    return Row(
      children: [
        MusicCover(members: track.members, size: cover, radius: 8),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${track.singers} · ${track.dateLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ink.withValues(alpha: .7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The song that is playing, above the dock on a phone. A tap or a swipe
/// up opens the player; a swipe sideways changes song, leftwards to the
/// next.
class MusicMiniPlayer extends ConsumerWidget {
  const MusicMiniPlayer({super.key});

  /// How fast a swipe must end to count, in logical px a second.
  static const _fling = 300.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider);
    final track = handler.current;
    if (track == null) return const SizedBox.shrink();
    final duration = handler.duration.inMilliseconds;
    void open() => unawaited(context.push('/music/player'));
    // A screen reader cannot swipe: the way back is offered as an action.
    return Semantics(
      container: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: '上一首'): () =>
            unawaited(handler.skipToPrevious()),
      },
      child: GestureDetector(
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -_fling) open();
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -_fling) unawaited(handler.skipToNext());
          if (velocity > _fling) unawaited(handler.skipToPrevious());
        },
        child: MusicPlayerSurface(
          members: track.members,
          radius: 22,
          child: InkWell(
            onTap: open,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
                  child: Row(
                    children: [
                      Expanded(child: MusicNowPlaying(track: track, cover: 44)),
                      const SizedBox(width: 8),
                      MusicFavoriteButton(track: track),
                      MusicPlayButton(handler: handler),
                      AppButton.icon(
                        tooltip: '下一首',
                        onPressed: handler.hasNext ? handler.skipToNext : null,
                        icon: const Icon(Icons.skip_next_rounded, size: 26),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: duration == 0
                          ? 0
                          : (handler.position.inMilliseconds / duration).clamp(
                              0.0,
                              1.0,
                            ),
                      minHeight: 2,
                      backgroundColor: DefaultTextStyle.of(
                        context,
                      ).style.color?.withValues(alpha: .16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A wide window's player along its foot, as on desktop music apps: the
/// song on the left, the controls and progress in the middle, the player
/// page on the right. [bare] leaves out the card, for the shell to draw one
/// round it while the bar folds into the rail.
class MusicPlayerBar extends ConsumerWidget {
  const MusicPlayerBar({super.key, this.bare = false});
  final bool bare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider);
    final track = handler.current;
    if (track == null) return const SizedBox.shrink();
    void open() => unawaited(context.push('/music/player'));
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(300.0, constraints.maxWidth * .28);
        return Row(
          children: [
            SizedBox(
              width: side,
              child: Tooltip(
                message: '打开播放页',
                child: InkWell(
                  onTap: open,
                  borderRadius: BorderRadius.circular(AppTokens.controlRadius),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: MusicNowPlaying(track: track, cover: 48),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The order desktop players keep: the two modes flank
                  // the transport, the play button in the middle.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 6,
                    children: [
                      MusicShuffleButton(handler: handler),
                      AppButton.icon(
                        tooltip: '上一首',
                        onPressed: handler.skipToPrevious,
                        icon: const Icon(Icons.skip_previous_rounded, size: 24),
                      ),
                      MusicPlayButton(handler: handler, size: 36),
                      AppButton.icon(
                        tooltip: '下一首',
                        onPressed: handler.hasNext ? handler.skipToNext : null,
                        icon: const Icon(Icons.skip_next_rounded, size: 24),
                      ),
                      MusicRepeatButton(handler: handler),
                    ],
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: MusicProgress(handler: handler, dense: true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: side,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  MusicFavoriteButton(track: track),
                  AppButton.icon(
                    tooltip: '播放队列',
                    onPressed: open,
                    icon: const Icon(Icons.queue_music_rounded),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
    final padded = Padding(padding: const EdgeInsets.all(8), child: content);
    return bare
        ? padded
        : MusicPlayerSurface(
            members: track.members,
            radius: 24,
            reach: .4,
            child: padded,
          );
  }
}

/// The player folded into the rail's free space on every page but 音乐:
/// the cover opens the player, and the song pauses without leaving.
class MusicDockPlayer extends ConsumerWidget {
  const MusicDockPlayer({super.key, this.bare = false});
  final bool bare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider);
    final track = handler.current;
    if (track == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final duration = handler.duration.inMilliseconds;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: '${track.title} · ${track.singers}',
            child: InkWell(
              onTap: () => unawaited(context.push('/music/player')),
              borderRadius: BorderRadius.circular(AppTokens.controlRadius),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    MusicCover(members: track.members, size: 48, radius: 10),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 48,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: duration == 0
                              ? 0
                              : (handler.position.inMilliseconds / duration)
                                    .clamp(0.0, 1.0),
                          minHeight: 2,
                          backgroundColor: DefaultTextStyle.of(
                            context,
                          ).style.color?.withValues(alpha: .16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          MusicPlayButton(handler: handler),
          MusicFavoriteButton(track: track),
        ],
      ),
    );
    return SizedBox(
      width: AppSidebar.width,
      child: bare
          ? content
          : MusicPlayerSurface(
              members: track.members,
              radius: 30,
              axis: Axis.vertical,
              child: content,
            ),
    );
  }
}

/// App volume, committed with the other music preferences on release.
class MusicVolumeControl extends ConsumerStatefulWidget {
  const MusicVolumeControl({super.key});

  @override
  ConsumerState<MusicVolumeControl> createState() => _MusicVolumeControlState();
}

class _MusicVolumeControlState extends ConsumerState<MusicVolumeControl> {
  double? _dragging;

  Future<void> _save(double value) async {
    final saved = await ref
        .read(preferencesControllerProvider.notifier)
        .setMusicVolume(value);
    if (!mounted) return;
    setState(() => _dragging = null);
    if (!saved) {
      final failure = ref.read(preferencesControllerProvider).failure;
      if (failure != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(preferencesControllerProvider);
    final volume = _dragging ?? state.values.musicVolume;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            ),
            const SizedBox(width: 12),
            const Expanded(child: Text('音量')),
            Text(
              '${(volume * 100).round()}%',
              style: const TextStyle(fontFeatures: AppTheme.tabular),
            ),
          ],
        ),
        Slider(
          value: volume,
          label: '${(volume * 100).round()}%',
          semanticFormatterCallback: (value) => '${(value * 100).round()}%',
          onChanged: state.canEdit
              ? (value) => setState(() => _dragging = value)
              : null,
          onChangeEnd: state.canEdit ? _save : null,
        ),
      ],
    );
  }
}
