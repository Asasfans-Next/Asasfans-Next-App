import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../../../shared/widgets/glass/app_glass_navigation.dart';
import '../../../shared/widgets/glass/app_glass_surface.dart';
import '../../feedback/domain/feedback_report.dart';
import '../../preferences/application/preferences_controller.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_float_lyrics_window.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';
import 'music_feedback_panel.dart';
import 'music_song_tile.dart';

/// The players' surface: clean neutral glass for the dock and the rail.
/// Taps inside ripple within its superellipse corners.
class MusicPlayerSurface extends StatelessWidget {
  const MusicPlayerSurface({
    super.key,
    required this.radius,
    required this.child,
  });
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppGlassSurface(
    radius: radius,
    child: Material(
      type: MaterialType.transparency,
      shape: AppShape.border(radius),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

/// The playing song's cover where it grows out of the mini player into the
/// player page and shrinks back. Only those two carry it: the wide players
/// are on screen together while the shell flies a card between them.
class MusicCoverHero extends StatelessWidget {
  const MusicCoverHero({
    super.key,
    required this.track,
    required this.size,
    required this.radius,
    this.lifted = false,
  });
  final MusicTrack track;
  final double size;
  final double radius;

  /// Whether it casts the player page's shadow.
  final bool lifted;

  static const _tag = #musicNowPlayingCover;

  @override
  Widget build(BuildContext context) => Hero(
    tag: _tag,
    // In step with the page, whose spring already shapes the motion.
    curve: const Interval(0, 1),
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    flightShuttleBuilder: _shuttle,
    child: _CoverArt(
      track: track,
      size: size,
      radius: radius,
      lift: lifted ? 1 : 0,
    ),
  );

  static Widget _shuttle(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    _CoverArt art(BuildContext hero) =>
        (hero.widget as Hero).child as _CoverArt;
    final push = direction == HeroFlightDirection.push;
    final small = art(push ? from : to);
    final large = art(push ? to : from);
    // Drawn once at the large size and scaled, so the picture keeps one
    // resolution through the flight instead of loading one per frame.
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final side = constraints.biggest.shortestSide;
          final radius = lerpDouble(
            small.radius,
            large.radius,
            animation.value,
          )!;
          return FittedBox(
            child: _CoverArt(
              track: large.track,
              size: large.size,
              radius: side > 0 ? radius * large.size / side : radius,
              lift: animation.value,
            ),
          );
        },
      ),
    );
  }
}

class _CoverArt extends StatelessWidget {
  const _CoverArt({
    required this.track,
    required this.size,
    required this.radius,
    required this.lift,
  });
  final MusicTrack track;
  final double size;
  final double radius;
  final double lift;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        if (lift > 0)
          BoxShadow(
            color: Colors.black.withValues(alpha: .2 * lift),
            blurRadius: 32 * lift,
            offset: Offset(0, 14 * lift),
          ),
      ],
    ),
    child: MusicCover(
      members: track.members,
      cover: track.cover,
      frame: track.frame,
      trackId: track.id,
      size: size,
      radius: radius,
    ),
  );
}

/// The sliders' look: a thin track and a thumb that grows while held, in the
/// brand magenta like the play button beside them. [reach] is the height a
/// finger can land on; the track starts half of it in from each end.
SliderThemeData _sliderLook(
  BuildContext context, {
  required double reach,
  Color? inactive,
  EdgeInsets? padding,
}) => SliderTheme.of(context).copyWith(
  trackHeight: 4,
  activeTrackColor: AppTheme.brand,
  thumbColor: AppTheme.brand,
  padding: padding,
  trackShape: const _ThinTrack(),
  thumbShape: const _GrowingThumb(),
  overlayShape: RoundSliderOverlayShape(overlayRadius: reach / 2),
  inactiveTrackColor:
      inactive ?? Theme.of(context).colorScheme.surfaceContainerHigh,
);

class _ThinTrack extends RoundedRectSliderTrackShape {
  const _ThinTrack();

  // One thickness on both sides of the thumb.
  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) => super.paint(
    context,
    offset,
    parentBox: parentBox,
    sliderTheme: sliderTheme,
    enableAnimation: enableAnimation,
    textDirection: textDirection,
    thumbCenter: thumbCenter,
    secondaryOffset: secondaryOffset,
    isDiscrete: isDiscrete,
    isEnabled: isEnabled,
    additionalActiveTrackHeight: additionalActiveTrackHeight,
  );
}

class _GrowingThumb extends SliderComponentShape {
  const _GrowingThumb();

  static const _rest = 5.0;
  static const _held = 9.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(_held * 2);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) => context.canvas.drawCircle(
    center,
    lerpDouble(_rest, _held, activationAnimation.value)!,
    Paint()
      ..color = Color.lerp(
        sliderTheme.disabledThumbColor,
        sliderTheme.thumbColor,
        enableAnimation.value,
      )!,
  );
}

/// How far the song is, as a line without a thumb. It alone follows the
/// position; the player around it does not.
class MusicProgressLine extends StatelessWidget {
  const MusicProgressLine({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context) {
    final track = DefaultTextStyle.of(
      context,
    ).style.color?.withValues(alpha: .16);
    return RepaintBoundary(
      child: AppShape.clip(
        AppTokens.pillRadius,
        ListenableBuilder(
          listenable: Listenable.merge([handler.positionListenable, handler]),
          builder: (context, _) {
            final total = handler.duration.inMilliseconds;
            return LinearProgressIndicator(
              value: total == 0
                  ? 0
                  : (handler.position.inMilliseconds / total).clamp(0.0, 1.0),
              minHeight: 2,
              backgroundColor: track,
            );
          },
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) => RepaintBoundary(
    child: ListenableBuilder(
      listenable: Listenable.merge([
        widget.handler.positionListenable,
        widget.handler,
      ]),
      builder: _build,
    ),
  );

  Widget _build(BuildContext context, Widget? _) {
    final theme = Theme.of(context);
    final handler = widget.handler;
    final total = handler.duration.inMilliseconds.toDouble();
    final value =
        _dragging ??
        handler.position.inMilliseconds.clamp(0, math.max(total, 0)).toDouble();
    // The dense bar sits on glass, and takes its ink from the surface.
    final ink = widget.dense ? DefaultTextStyle.of(context).style.color : null;
    final reach = widget.dense ? 32.0 : 40.0;
    final time = theme.textTheme.labelSmall?.copyWith(
      color: ink?.withValues(alpha: .7) ?? theme.colorScheme.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final slider = SliderTheme(
      data: _sliderLook(
        context,
        reach: reach,
        inactive: ink?.withValues(alpha: .16),
        // Under the title the track keeps the title's edges.
        padding: widget.dense ? null : EdgeInsets.zero,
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [position, length],
        ),
      ],
    );
  }
}

/// The player's round play button uses the brand colour in both themes.
/// Why the song that is on stopped, with 重试 where trying again can help and
/// 反馈; nothing while all is well.
class MusicFailureLine extends ConsumerWidget {
  const MusicFailureLine({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failure = ref.watch(
      musicAudioHandlerProvider.select((h) => h.failure),
    );
    if (failure == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final reason = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Icon(AppIcons.warning, size: 18, color: theme.colorScheme.error),
        Flexible(
          child: Text(
            failure,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    final actions = [
      if (failure != MusicAudioHandler.noSource)
        AppButton(
          tonal: true,
          onPressed: () => unawaited(handler.retry()),
          child: const Text('重试'),
        ),
      AppButton(
        tonal: true,
        onPressed: () => unawaited(
          showMusicFeedback(
            context,
            track: handler.current,
            issue: MusicIssue.playback,
          ),
        ),
        child: const Text('反馈'),
      ),
    ];
    // Large text leaves the reason no room beside two buttons.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.4) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          reason,
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: actions,
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 8,
      children: [
        Flexible(child: reason),
        ...actions,
      ],
    );
  }
}

class MusicPlayButton extends ConsumerWidget {
  const MusicPlayButton({super.key, required this.handler, this.size = 30});
  final MusicAudioHandler handler;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (playing, loading) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.playing, h.loading)),
    );
    return SizedBox.square(
      dimension: math.max(size, math.max(42, AppTokens.touchTarget(context))),
      child: FilledButton(
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          shape: const CircleBorder(),
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.transparent,
        ),
        onPressed: loading ? null : (playing ? handler.pause : handler.play),
        child: Ink(
          width: size,
          height: size,
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            color: AppTheme.brand.withValues(alpha: loading ? .6 : 1),
          ),
          child: Center(
            child: loading
                ? AppLoading.inline(size: size * .4, color: Colors.white)
                : Icon(
                    playing ? AppIcons.pause : AppIcons.play,
                    size: size * .58,
                    semanticLabel: playing ? '暂停' : '播放',
                  ),
          ),
        ),
      ),
    );
  }
}

class MusicShuffleButton extends ConsumerWidget {
  const MusicShuffleButton({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shuffled = ref.watch(
      musicAudioHandlerProvider.select(
        (h) => h.playMode == MusicPlayMode.shuffle,
      ),
    );
    return AppButton.icon(
      tooltip: shuffled ? '关闭随机播放' : '随机播放',
      selected: shuffled,
      onPressed: () => ref
          .read(preferencesControllerProvider.notifier)
          .setMusicPlayMode(
            shuffled ? MusicPlayMode.list : MusicPlayMode.shuffle,
          ),
      icon: const Icon(AppIcons.shuffle),
    );
  }
}

/// The sleep timer: a moon while it is off, the time left once it is on.
class MusicSleepButton extends ConsumerStatefulWidget {
  const MusicSleepButton({
    super.key,
    required this.handler,
    this.compact = false,
  });
  final MusicAudioHandler handler;

  /// Shorter words and no moon beside them, for a bar that large text has
  /// filled.
  final bool compact;

  @override
  ConsumerState<MusicSleepButton> createState() => _MusicSleepButtonState();
}

class _MusicSleepButtonState extends ConsumerState<MusicSleepButton> {
  /// The minutes left change with the clock, which nothing else redraws.
  Timer? _minute;

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handler = widget.handler;
    final compact = widget.compact;
    final (sleepAt, afterSong) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.sleepAt, h.sleepAfterSong)),
    );
    final left = sleepAt?.difference(DateTime.now());
    _minute?.cancel();
    _minute = null;
    if (left != null) {
      final over = left.inSeconds % 60;
      _minute = Timer(
        Duration(seconds: over == 0 ? 60 : over),
        () => setState(() {}),
      );
    }
    final label = afterSong
        ? (compact ? '播完' : '播完这首')
        : left == null
        ? null
        : '${math.max(1, (left.inSeconds / 60).ceil())} ${compact ? '分' : '分钟'}';
    Widget words(String label) =>
        Text(label, style: const TextStyle(fontFeatures: AppTheme.tabular));
    return AppMenu(
      items: [
        for (final minutes in const [15, 30, 60, 90])
          AppMenuItem(
            label: '$minutes 分钟后停止',
            onSelected: () => handler.setSleepTimer(Duration(minutes: minutes)),
          ),
        AppMenuItem(
          label: '播完这首停止',
          onSelected: () => handler.setSleepTimer(null, afterSong: true),
        ),
        if (label != null)
          AppMenuItem(
            label: '关闭定时',
            onSelected: () => handler.setSleepTimer(null),
          ),
      ],
      builder: (context, toggle, _) => label == null
          ? AppButton.icon(
              tooltip: '睡眠定时',
              onPressed: toggle,
              icon: const Icon(AppIcons.sleepTimer),
            )
          : compact
          ? AppButton(tooltip: '睡眠定时', onPressed: toggle, child: words(label))
          : AppButton.withIcon(
              onPressed: toggle,
              icon: const Icon(AppIcons.sleepTimer),
              label: words(label),
            ),
    );
  }
}

class MusicRepeatButton extends ConsumerWidget {
  const MusicRepeatButton({super.key, required this.handler});
  final MusicAudioHandler handler;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repeat = ref.watch(
      musicAudioHandlerProvider.select((h) => h.playMode == MusicPlayMode.one),
    );
    return AppButton.icon(
      tooltip: repeat ? '关闭单曲循环' : '单曲循环',
      selected: repeat,
      onPressed: () => ref
          .read(preferencesControllerProvider.notifier)
          .setMusicPlayMode(repeat ? MusicPlayMode.list : MusicPlayMode.one),
      icon: Icon(repeat ? AppIcons.repeatOne : AppIcons.repeat),
    );
  }
}

/// The playing song's cover, title and who sang, as the players lead.
class MusicNowPlaying extends StatelessWidget {
  const MusicNowPlaying({
    super.key,
    required this.track,
    required this.cover,
    this.hero = false,
  });
  final MusicTrack track;
  final double cover;

  /// Whether the cover flies to the player page as that opens.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Always on a player's glass: the surface's ink, not the page's.
    final ink =
        DefaultTextStyle.of(context).style.color ?? theme.colorScheme.onSurface;
    final subtitle = [
      if (track.singers.isNotEmpty) track.singers,
      if (track.dateLabel.isNotEmpty) track.dateLabel,
    ].join(' · ');
    return Row(
      children: [
        if (hero)
          MusicCoverHero(
            track: track,
            size: cover,
            radius: AppTokens.smallRadius,
          )
        else
          MusicCover(
            members: track.members,
            cover: track.cover,
            frame: track.frame,
            trackId: track.id,
            size: cover,
            radius: AppTokens.smallRadius,
          ),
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
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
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
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    final (track, hasNext) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.current, h.hasNext)),
    );
    if (track == null) return const SizedBox.shrink();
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
          radius: 22,
          child: AppPressable(
            onTap: open,
            radius: 22,
            pressScale: 0.985,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: MusicNowPlaying(
                          track: track,
                          cover: 44,
                          hero: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _VersionsButton(track: track),
                      MusicFavoriteButton(track: track),
                      MusicPlayButton(handler: handler),
                      AppButton.icon(
                        tooltip: '下一首',
                        onPressed: hasNext ? handler.skipToNext : null,
                        icon: const Icon(AppIcons.skipNext, size: 26),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: MusicProgressLine(handler: handler),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionsButton extends ConsumerStatefulWidget {
  const _VersionsButton({required this.track});
  final MusicTrack track;
  @override
  ConsumerState<_VersionsButton> createState() => _VersionsButtonState();
}

class _VersionsButtonState extends ConsumerState<_VersionsButton> {
  bool loading = false;

  Future<void> _open(FmPerformance song) async {
    setState(() => loading = true);
    late final FmWork work;
    try {
      work = await ref.read(musicWorkProvider(song.workId).future);
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          '版本加载失败',
          actionLabel: '重试',
          onAction: () {
            if (mounted && widget.track.id == song.id) _open(song);
          },
        );
      }
      return;
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (!mounted || widget.track.id != song.id) return;
    final box = context.findRenderObject()! as RenderBox;
    final others = work.performances
        .where((v) => v.id != song.id && v.hasAudio)
        .take(6);
    final handler = ref.read(musicAudioHandlerProvider);
    final router = GoRouter.of(context);
    await showAppContextMenu(
      context,
      position: box.localToGlobal(box.size.bottomLeft(Offset.zero)),
      items: [
        for (final v in others)
          AppMenuItem(
            icon: AppIcons.play,
            label:
                "${v.members.isEmpty ? 'A-SOUL' : v.members.join('、')}\n${v.date == null ? '没有日期' : v.track.dateLabel} · ${musicVersionTypes[v.versionType]?.$1 ?? v.versionType}",
            onSelected: () => handler.playPerformance(v.track),
          ),
        if (others.isNotEmpty) const AppMenuDivider(),
        AppMenuItem(
          icon: AppIcons.material,
          label: '全部 ${song.versions} 个版本',
          onSelected: () => router.push(musicWorkPath(song.workId)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final song = ref.watch(musicCurrentProvider(widget.track.id)).valueOrNull;
    if (song == null || song.versions <= 1) return const SizedBox.shrink();
    return AppButton.icon(
      tooltip: '其他版本（共 ${song.versions} 个）',
      onPressed: loading ? null : () => _open(song),
      icon: loading
          ? const AppLoading.inline(size: 16)
          : Badge(
              backgroundColor: AppTheme.brand,
              textColor: Colors.white,
              label: Text('${song.versions}'),
              child: const Icon(AppIcons.material),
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
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    final (track, hasNext, failed) = ref.watch(
      musicAudioHandlerProvider.select(
        (h) => (h.current, h.hasNext, h.failure != null),
      ),
    );
    if (track == null) return const SizedBox.shrink();
    void open() => unawaited(context.push('/music/player'));
    final song = ref.watch(musicCurrentProvider(track.id)).valueOrNull;
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(300.0, constraints.maxWidth * .28);
        return Row(
          children: [
            SizedBox(
              width: side,
              child: Tooltip(
                message: '打开播放页',
                child: AppPressable(
                  onTap: open,
                  radius: AppTokens.controlRadius,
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
                        onPressed: hasNext ? handler.skipToPrevious : null,
                        icon: const Icon(AppIcons.skipPrevious, size: 24),
                      ),
                      MusicPlayButton(handler: handler, size: 36),
                      AppButton.icon(
                        tooltip: '下一首',
                        onPressed: hasNext ? handler.skipToNext : null,
                        icon: const Icon(AppIcons.skipNext, size: 24),
                      ),
                      MusicRepeatButton(handler: handler),
                    ],
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: failed
                        ? MusicFailureLine(handler: handler)
                        : MusicProgress(handler: handler, dense: true),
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
                  if (side >= 240 && song?.sessionId != null)
                    AppButton.icon(
                      tooltip: '去这场直播',
                      onPressed: () =>
                          context.push(musicSessionPath(song!.sessionId!)),
                      icon: const Icon(AppIcons.daySchedule),
                    ),
                  if (side >= 192 && song?.replayLink != null)
                    AppButton.icon(
                      tooltip: '看录播',
                      icon: const Icon(AppIcons.recordings),
                      onPressed: () => openMusicWatch(
                        links: ref.read(externalLinkServiceProvider),
                        handler: handler,
                        toast: captureAppToast(context),
                        link: song!.replayLink!,
                        failure: '暂时无法打开 B 站录播',
                      ),
                    ),
                  _VersionsButton(track: track),
                  MusicFavoriteButton(track: track),
                  // Room for four touch-size buttons.
                  if (side >= 192) const MusicDesktopLyricsButton(),
                  AppButton.icon(
                    tooltip: '播放队列',
                    onPressed: open,
                    icon: const Icon(AppIcons.queue),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
    final padded = Padding(padding: const EdgeInsets.all(8), child: content);
    return bare ? padded : MusicPlayerSurface(radius: 24, child: padded);
  }
}

/// The player folded into the rail's free space on every page but 音乐:
/// the cover opens the player, and the song pauses without leaving.
class MusicDockPlayer extends ConsumerWidget {
  const MusicDockPlayer({super.key, this.bare = false, this.expanded = false});
  final bool bare;
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    final track = ref.watch(musicAudioHandlerProvider.select((h) => h.current));
    if (track == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    if (expanded) {
      // The web radio adds 上一首 / 下一首 on a tall rail; here the rail
      // also lists every section, so only a window tall enough for both.
      final transport = MediaQuery.sizeOf(context).height >= 900;
      final hasNext = ref.watch(
        musicAudioHandlerProvider.select((h) => h.hasNext),
      );
      final wideContent = Builder(
        builder: (context) {
          final ink =
              DefaultTextStyle.of(context).style.color ??
              theme.colorScheme.onSurface;
          return Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: [
                          track.title,
                          if (track.singers.isNotEmpty) track.singers,
                        ].join(' · '),
                        child: AppPressable(
                          onTap: () => unawaited(context.push('/music/player')),
                          radius: AppTokens.smallRadius,
                          child: Row(
                            children: [
                              MusicCover(
                                members: track.members,
                                cover: track.cover,
                                frame: track.frame,
                                trackId: track.id,
                                size: 36,
                                radius: AppTokens.smallRadius,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(color: ink),
                                    ),
                                    if (track.singers.isNotEmpty)
                                      Text(
                                        track.singers,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: ink.withValues(alpha: .68),
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _VersionsButton(track: track),
                    if (!transport) MusicPlayButton(handler: handler, size: 30),
                  ],
                ),
                const SizedBox(height: 8),
                MusicProgressLine(handler: handler),
                if (transport)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      AppButton.icon(
                        tooltip: '上一首',
                        icon: const Icon(AppIcons.skipPrevious),
                        onPressed: hasNext ? handler.skipToPrevious : null,
                      ),
                      MusicPlayButton(handler: handler, size: 30),
                      AppButton.icon(
                        tooltip: '下一首',
                        icon: const Icon(AppIcons.skipNext),
                        onPressed: hasNext ? handler.skipToNext : null,
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      );
      return SizedBox(
        width: AppSidebar.expandedWidth - 24,
        child: bare
            ? wideContent
            : AppCard(
                padding: EdgeInsets.zero,
                radius: AppTokens.controlRadius,
                child: wideContent,
              ),
      );
    }
    final content = Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: [
              track.title,
              if (track.singers.isNotEmpty) track.singers,
            ].join(' · '),
            child: AppPressable(
              onTap: () => unawaited(context.push('/music/player')),
              radius: AppTokens.smallRadius,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    MusicCover(
                      members: track.members,
                      cover: track.cover,
                      frame: track.frame,
                      trackId: track.id,
                      size: 42,
                      radius: AppTokens.smallRadius,
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 42,
                      child: MusicProgressLine(handler: handler),
                    ),
                    const SizedBox(height: 5),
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
          const SizedBox(height: 2),
          MusicPlayButton(handler: handler),
          _VersionsButton(track: track),
          MusicFavoriteButton(track: track),
        ],
      ),
    );
    return SizedBox(
      width: AppSidebar.width - 12,
      child: bare
          ? content
          : AppCard(
              padding: EdgeInsets.zero,
              radius: AppTokens.controlRadius,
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
        showAppToast(context, failure.message);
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
            Icon(volume == 0 ? AppIcons.muted : AppIcons.volume),
            const SizedBox(width: 12),
            const Expanded(child: Text('音量')),
            Text(
              '${(volume * 100).round()}%',
              style: const TextStyle(fontFeatures: AppTheme.tabular),
            ),
          ],
        ),
        SliderTheme(
          data: _sliderLook(context, reach: 40, padding: EdgeInsets.zero),
          child: Slider(
            value: volume,
            label: '${(volume * 100).round()}%',
            semanticFormatterCallback: (value) => '${(value * 100).round()}%',
            onChanged: state.canEdit
                ? (value) => setState(() => _dragging = value)
                : null,
            onChangeEnd: state.canEdit ? _save : null,
          ),
        ),
      ],
    );
  }
}

/// The web radio's player keys wherever a song is open: ⌘→ / ⌘← (Ctrl on
/// other systems) and Shift+→ / Shift+← change song, Space plays or pauses
/// when the player or the page has focus, and M mutes. True when [event] was one of them.
bool musicPlayerKey(
  KeyEvent event,
  MusicAudioHandler handler,
  bool apple, {
  required bool focused,
}) {
  final keys = HardwareKeyboard.instance;
  final command = apple ? keys.isMetaPressed : keys.isControlPressed;
  final plain =
      !keys.isMetaPressed && !keys.isControlPressed && !keys.isAltPressed;
  final skip = switch (event.logicalKey) {
    LogicalKeyboardKey.arrowRight => handler.skipToNext,
    LogicalKeyboardKey.arrowLeft => handler.skipToPrevious,
    _ => null,
  };
  if (skip != null && (command || (plain && keys.isShiftPressed))) {
    unawaited(skip());
    return true;
  }
  if (!plain || keys.isShiftPressed) return false;
  if (event.logicalKey == LogicalKeyboardKey.space &&
      (focused || FocusManager.instance.primaryFocus is FocusScopeNode)) {
    if (handler.current != null && !handler.loading) {
      unawaited(handler.playing ? handler.pause() : handler.play());
    }
    return true;
  }
  if (event.logicalKey == LogicalKeyboardKey.keyM) {
    unawaited(handler.setMuted(!handler.muted));
    return true;
  }
  return false;
}

/// What the lyrics window over other apps is called here.
String get musicDesktopLyricsName =>
    defaultTargetPlatform == TargetPlatform.android ? '悬浮窗歌词' : '桌面歌词';

/// Turns the lyrics window over other apps on or off.
Future<void> toggleMusicDesktopLyrics(
  WidgetRef ref,
  AppToastCallback toast,
) async {
  final settings = ref.read(musicFloatSettingsProvider);
  final saved = await ref
      .read(preferencesControllerProvider.notifier)
      .setMusicFloatLyrics(settings.copyWith(overApps: !settings.overApps));
  if (!saved) toast('设置保存失败，请重试');
}

/// 词, as on desktop music players: turns the lyrics window over other apps
/// on and off. Absent where there is no such window.
class MusicDesktopLyricsButton extends ConsumerWidget {
  const MusicDesktopLyricsButton({super.key, this.glass = false});
  final bool glass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!musicFloatWindowAvailable) return const SizedBox.shrink();
    final on = ref.watch(musicFloatSettingsProvider.select((s) => s.overApps));
    final canEdit = ref.watch(
      preferencesControllerProvider.select((s) => s.canEdit),
    );
    final tooltip = musicDesktopLyricsName;
    final icon = Text(
      '词',
      style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1),
    );
    final onPressed = canEdit
        ? () =>
              unawaited(toggleMusicDesktopLyrics(ref, captureAppToast(context)))
        : null;
    return glass
        ? AppGlassButton.icon(
            tooltip: tooltip,
            selected: on,
            onPressed: onPressed,
            icon: icon,
          )
        : AppButton.icon(
            tooltip: tooltip,
            selected: on,
            onPressed: onPressed,
            icon: icon,
          );
  }
}
