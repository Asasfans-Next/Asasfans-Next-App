import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../../shared/widgets/glass/app_glass_navigation.dart';
import '../../../shared/widgets/glass/app_glass_surface.dart';
import '../../library/application/library_providers.dart';
import '../../library/presentation/library_common.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../preferences/application/preferences_controller.dart';
import '../application/music_audio_handler.dart';
import '../application/music_downloads.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_playlist_pages.dart';

Future<void> openMusicSearch(
  BuildContext context,
  WidgetRef ref,
  MusicTrack track, {
  required bool replay,
}) async {
  final link = musicSearchLink(
    track,
    replay: replay,
    mobile: Platform.isAndroid || Platform.isIOS,
  );
  final opened = await ref.read(externalLinkServiceProvider).open(link);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('暂时无法打开 B 站搜索')));
  }
}

/// The studio the catalogue comes from; [compact] is its icon alone, for a
/// phone's title row.
class MusicStudioButton extends ConsumerWidget {
  const MusicStudioButton({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open() async {
      final opened = await ref
          .read(externalLinkServiceProvider)
          .open(Uri.https('studio.asoul.us.kg'));
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('暂时无法打开录音棚')));
      }
    }

    const icon = Icon(Icons.open_in_new_rounded, size: 18);
    return compact
        ? AppButton.icon(tooltip: '打开录音棚', onPressed: open, icon: icon)
        : AppButton.withIcon(
            onPressed: open,
            icon: icon,
            label: const Text('录音棚'),
          );
  }
}

/// The colours a song's cover runs through, first singer first.
List<Color> musicColors(List<String> members) {
  final tones = [
    for (final member in members)
      AppTheme.memberColors[member] ?? AppTheme.dianaPink,
  ];
  return switch (tones) {
    [] => [AppTheme.dianaPink, AppTheme.deepRose],
    [final one] => [one, Color.lerp(one, Colors.black, .3)!],
    _ => tones,
  };
}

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

/// A song's cover without pictures: its singers' colours run corner to
/// corner under a note, one singer's from her colour to a deeper shade.
class MusicCover extends StatelessWidget {
  const MusicCover({
    super.key,
    required this.members,
    required this.size,
    this.radius = 10,
    this.glyph = true,
  });
  final List<String> members;
  final double size;
  final double radius;

  /// The note; left out where something else is drawn over the cover.
  final bool glyph;

  @override
  Widget build(BuildContext context) {
    final colors = musicColors(members);
    final note = glyph
        ? Icon(
            Icons.music_note_rounded,
            size: size * .42,
            color: Colors.white.withValues(alpha: .9),
          )
        : null;
    final corners = BorderRadius.circular(radius);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
          // Light from the top left and a fine bright rim, so the cover
          // reads as a thing rather than a swatch.
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: corners,
              gradient: RadialGradient(
                center: const Alignment(-.8, -.9),
                radius: 1.2,
                colors: [
                  Colors.white.withValues(alpha: .30),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: .18),
                width: size >= _grooved ? 1 : .5,
              ),
            ),
            // At a player's size the cover is cut like a record.
            child: size >= _grooved
                ? CustomPaint(painter: const _Grooves(), child: note)
                : note,
          ),
        ),
      ),
    );
  }

  /// From this size up the cover shows grooves; a list's covers stay plain.
  static const _grooved = 120.0;
}

/// A record's grooves round a pale label, faint enough to sit under the note.
class _Grooves extends CustomPainter {
  const _Grooves();

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final side = size.shortestSide;
    canvas.drawCircle(
      centre,
      side * .17,
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .08);
    for (var r = side * .22; r < side * .47; r += side * .035) {
      canvas.drawCircle(centre, r, groove);
    }
  }

  @override
  bool shouldRepaint(_Grooves oldDelegate) => false;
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
class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.track, required this.cover});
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
                      Expanded(child: _NowPlaying(track: track, cover: 44)),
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
                    child: _NowPlaying(track: track, cover: 48),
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

/// The heart beside a song: kept songs are listed under 收藏的歌.
/// Saves [track] on this device, saying so when it fails.
Future<void> downloadMusic(
  BuildContext context,
  MusicDownloads downloads,
  MusicTrack track,
) async {
  // A card gone by now still has its song saved, without a word.
  final messenger = context.mounted ? ScaffoldMessenger.maybeOf(context) : null;
  final failure = await downloads.download(track);
  if (failure != null) {
    messenger?.showSnackBar(SnackBar(content: Text(failure)));
  }
}

/// Removes the saved copy of [track] after asking.
Future<void> deleteMusicDownload(
  BuildContext context,
  MusicDownloads downloads,
  MusicTrack track,
) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('删除「${track.title}」的下载？'),
      actions: [
        AppButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        AppButton(
          primary: true,
          onPressed: () => Navigator.pop(context, true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final failure = await downloads.delete(track.id);
  if (failure != null) {
    messenger?.showSnackBar(SnackBar(content: Text(failure)));
  }
}

/// Download, its progress (a tap cancels), or the saved state (a tap
/// offers to delete).
class MusicDownloadButton extends ConsumerWidget {
  const MusicDownloadButton({super.key, required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(musicDownloadsProvider);
    final progress = downloads.progressOf(track.id);
    final colors = Theme.of(context).colorScheme;
    if (progress != null) {
      return AppButton.icon(
        tooltip: '取消下载',
        onPressed: () => downloads.cancel(track.id),
        icon: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(
            value: progress == 0 ? null : progress,
            strokeWidth: 2.5,
          ),
        ),
      );
    }
    final saved = downloads.of(track.id) != null;
    return AppButton.icon(
      tooltip: saved ? '已下载，点按删除' : '下载到本机',
      onPressed: !downloads.loaded
          ? null
          : saved
          ? () => unawaited(deleteMusicDownload(context, downloads, track))
          : () => unawaited(downloadMusic(context, downloads, track)),
      icon: Icon(
        saved ? Icons.download_done_rounded : Icons.download_rounded,
        color: saved ? colors.primary : null,
      ),
    );
  }
}

class MusicFavoriteButton extends ConsumerWidget {
  const MusicFavoriteButton({super.key, required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(musicFavoriteIdsProvider);
    final kept = ids.valueOrNull?.contains(track.id) ?? false;
    return AppButton.icon(
      tooltip: kept ? '取消收藏' : '收藏',
      onPressed: ids.hasValue
          ? () => unawaited(
              libraryAction(
                context,
                () => ref
                    .read(libraryRepositoryProvider)
                    .setMusicFavorite(track, !kept),
              ),
            )
          : null,
      icon: Icon(
        kept ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: kept ? AppTheme.dianaPink : null,
      ),
    );
  }
}

/// A song as a row: its cover in its singers' colours, the title and who
/// sang it, and on a wide row the day and the length in columns of their
/// own, then the heart and the menu button. A tap anywhere plays from it;
/// the cover of the song that is on pauses and resumes it. A long press or
/// a right click opens its menu. Rows sit in one card with hairlines
/// between them: [musicSongGroup], or [musicSongDivided] in a lazy list.
class MusicSongTile extends ConsumerWidget {
  const MusicSongTile({
    super.key,
    required this.track,
    required this.onPlay,
    this.selected = false,
    this.keyword,
  });
  final MusicTrack track;
  final VoidCallback onPlay;
  final bool selected;

  /// What a search found this by, marked in the title.
  final String? keyword;

  /// Where a hairline between two rows starts: under the title, past the
  /// cover.
  static const dividerIndent = 64.0;

  /// From this width the day and the length stand in columns.
  static const columnsWidth = 600.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved = ref.watch(
      musicDownloadsProvider.select((d) => d.of(track.id) != null),
    );
    // [tile] is the row itself, which the menu is placed against.
    Widget content(BuildContext tile, MenuController menu) => LayoutBuilder(
      builder: (context, constraints) {
        void openMenu(Offset? at) =>
            menu.isOpen ? menu.close() : menu.open(position: at);
        final columns = constraints.maxWidth >= columnsWidth;
        // A phone leaves out the length and the menu button, and the
        // singers give way before the day does.
        final detailStyle = theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontFeatures: AppTheme.tabular,
        );
        final when = [
          if (!columns) track.dateLabel,
          if (track.isLive) 'Live',
        ].join(' · ');
        final columnStyle = theme.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
          fontFeatures: AppTheme.tabular,
        );
        return Padding(
          // The highlight and the press sit inside the card's edge.
          padding: const EdgeInsets.all(4),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPlay,
              onLongPress: () => openMenu(null),
              onSecondaryTapUp: (details) => openMenu(details.localPosition),
              borderRadius: BorderRadius.circular(AppTokens.controlRadius),
              child: Ink(
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primaryContainer.withValues(alpha: .55)
                      : null,
                  borderRadius: BorderRadius.circular(AppTokens.controlRadius),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                  child: Row(
                    children: [
                      _SongCover(
                        track: track,
                        selected: selected,
                        onPlay: onPlay,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              keywordMarks(
                                track.title,
                                keyword,
                                TextStyle(color: colors.primary),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                color: selected ? colors.primary : null,
                              ),
                            ),
                            const SizedBox(height: 1),
                            LayoutBuilder(
                              builder: (context, line) => Row(
                                children: [
                                  if (saved) ...[
                                    Icon(
                                      Icons.download_done_rounded,
                                      size: 14,
                                      color: colors.primary,
                                      semanticLabel: '已下载',
                                    ),
                                    const SizedBox(width: 3),
                                  ],
                                  Flexible(
                                    child: Text(
                                      track.singers,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      // As wide as what is shown, with no
                                      // gap before the day once it is cut.
                                      textWidthBasis:
                                          TextWidthBasis.longestLine,
                                      style: detailStyle,
                                    ),
                                  ),
                                  if (when.isNotEmpty)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: line.maxWidth * .75,
                                      ),
                                      child: Text(
                                        ' · $when',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: detailStyle,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (columns) ...[
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 96,
                          child: Text(
                            track.dateLabel,
                            maxLines: 1,
                            style: columnStyle,
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          child: Text(
                            musicDuration(track.duration),
                            maxLines: 1,
                            textAlign: TextAlign.end,
                            style: columnStyle,
                          ),
                        ),
                        const SizedBox(width: 16),
                      ] else
                        const SizedBox(width: 4),
                      MusicFavoriteButton(track: track),
                      if (columns)
                        Builder(
                          builder: (button) => AppButton.icon(
                            tooltip: '歌曲操作',
                            onPressed: () {
                              final box =
                                  button.findRenderObject()! as RenderBox;
                              openMenu(
                                box.localToGlobal(
                                  box.size.bottomLeft(Offset.zero),
                                  ancestor: tile.findRenderObject(),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.more_horiz_rounded,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    return _SongMenu(track: track, builder: content);
  }
}

/// A row of a song list card, under a hairline unless it is the first;
/// for lazy lists inside a DecoratedSliver with [AppCard.decorationOf].
Widget musicSongDivided(int index, Widget row) => index == 0
    ? row
    : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(indent: MusicSongTile.dividerIndent),
          row,
        ],
      );

/// Song rows in one card, a hairline between each two, as the settings and
/// library lists are drawn.
Widget musicSongGroup(List<Widget> rows) => AppCard(
  padding: EdgeInsets.zero,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, row) in rows.indexed) ...[
        if (index > 0) const Divider(indent: MusicSongTile.dividerIndent),
        row,
      ],
    ],
  ),
);

/// A song's cover, which is also its play button: a tap plays from it, or,
/// for the song that is on, pauses and resumes it.
class _SongCover extends ConsumerWidget {
  const _SongCover({
    required this.track,
    required this.selected,
    required this.onPlay,
  });
  final MusicTrack track;
  final bool selected;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!selected) {
      return MusicCoverButton(
        members: track.members,
        label: '播放',
        onTap: onPlay,
      );
    }
    // Rebuilt for play and pause only, not every tick of the position.
    final (playing, loading) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.playing, h.loading)),
    );
    final handler = ref.read(musicAudioHandlerProvider);
    return MusicCoverButton(
      members: track.members,
      label: playing ? '暂停' : '继续播放',
      mark: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      loading: loading,
      onTap: loading ? null : (playing ? handler.pause : handler.play),
    );
  }
}

/// A cover that is a button. It shows [mark] over a light scrim, or,
/// without one, its note, which turns into a play mark under a pointer.
/// On touch it is hit across 48 dp, as every control is.
class MusicCoverButton extends StatefulWidget {
  const MusicCoverButton({
    super.key,
    required this.members,
    required this.label,
    required this.onTap,
    this.mark,
    this.loading = false,
  });
  final List<String> members;
  final String label;
  final VoidCallback? onTap;
  final IconData? mark;
  final bool loading;

  static const size = 40.0;

  @override
  State<MusicCoverButton> createState() => _MusicCoverButtonState();
}

class _MusicCoverButtonState extends State<MusicCoverButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    const size = MusicCoverButton.size;
    final mark =
        widget.mark ??
        (_hovered && widget.onTap != null ? Icons.play_arrow_rounded : null);
    final hit = math.max(size, AppTokens.touchTarget(context));
    // One node with the tap on it: a screen reader reaches play and pause
    // here, and a keyboard focuses and presses it as any button.
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (hovered) => setState(() => _hovered = hovered),
        // The cover's own marks show the press; the ring is for focus.
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.controlRadius),
        child: SizedBox.square(
          dimension: hit,
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                MusicCover(
                  members: widget.members,
                  size: size,
                  radius: AppTokens.smallRadius,
                  glyph: mark == null && !widget.loading,
                ),
                if (widget.loading || mark != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(
                        AppTokens.smallRadius,
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: size,
                      child: widget.loading
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(mark, size: 24, color: Colors.white),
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

/// A song's menu, anchored to its whole card.
class _SongMenu extends ConsumerWidget {
  const _SongMenu({required this.track, required this.builder});
  final MusicTrack track;
  final Widget Function(BuildContext tile, MenuController menu) builder;

  /// The songs of [track]'s day in catalogue order, as far as they show;
  /// a kept song the catalogue no longer lists still has itself.
  List<MusicTrack> _day(WidgetRef ref) {
    final day = [
      for (final song
          in ref.read(musicCatalogProvider).valueOrNull?.tracks ??
              <MusicTrack>[track])
        if (song.date == track.date &&
            (ref.read(musicMoreMembersProvider) || !song.hasMoreMembers))
          song,
    ];
    return day.isEmpty ? [track] : day;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A song kept while 更多成员 was open: its day stays hidden with them,
    // as the music page hides it.
    final hidden = track.hasMoreMembers && !ref.watch(musicMoreMembersProvider);
    return _menu(context, ref, hidden);
  }

  Widget _menu(BuildContext context, WidgetRef ref, bool hidden) => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        leadingIcon: const Icon(Icons.open_in_new_rounded),
        onPressed: () =>
            unawaited(openMusicSearch(context, ref, track, replay: false)),
        child: const Text('去 B 站搜这首'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.playlist_play_rounded),
        onPressed: () => unawaited(
          ref.read(musicAudioHandlerProvider).enqueue(track, next: true),
        ),
        child: const Text('下一首播放'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.playlist_add_rounded),
        onPressed: () =>
            unawaited(ref.read(musicAudioHandlerProvider).enqueue(track)),
        child: const Text('加入队列'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.library_add_rounded),
        // Opens once the menu has closed: from the anchor's context.
        onPressed: () => unawaited(showMusicPlaylistPicker(context, track)),
        child: const Text('加入歌单'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.today_rounded),
        // The day as the catalogue lists it, starting from this song.
        onPressed: hidden
            ? null
            : () {
                final day = _day(ref);
                unawaited(
                  ref
                      .read(musicAudioHandlerProvider)
                      .playTracks(day, start: math.max(0, day.indexOf(track))),
                );
              },
        child: const Text('播放这天'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.content_copy_rounded),
        onPressed: hidden
            ? null
            : () async {
                await Clipboard.setData(
                  ClipboardData(text: musicDayText(_day(ref))),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('已复制这天的歌单')));
              },
        child: const Text('复制这天的歌单'),
      ),
      // Every day this song was sung, newest first, from this one on. It
      // plays once the menu, and this Consumer, are gone: through [ref].
      Consumer(
        builder: (_, inner, _) {
          final versions = inner.watch(musicVersionsProvider(track.title));
          if (versions.length < 2) {
            return const SizedBox.shrink();
          }
          return MenuItemButton(
            leadingIcon: const Icon(Icons.queue_music_rounded),
            onPressed: () => unawaited(
              ref
                  .read(musicAudioHandlerProvider)
                  .playTracks(
                    versions,
                    start: math.max(
                      0,
                      versions.indexWhere((song) => song.id == track.id),
                    ),
                  ),
            ),
            child: Text('播放所有版本 · ${versions.length} 首'),
          );
        },
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.video_library_rounded),
        onPressed: () =>
            unawaited(openMusicSearch(context, ref, track, replay: true)),
        child: const Text('搜这天的录播'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.event_note_rounded),
        // The catalogue's day in the calendar, over any sheet it is in.
        onPressed: () {
          final day = musicLocalDay(track.date);
          ref.read(visibleMonthProvider.notifier).state = DateTime.utc(
            day.year,
            day.month,
          );
          ref.read(selectedCalendarDayProvider.notifier).state = day;
          Navigator.of(
            context,
            rootNavigator: true,
          ).popUntil((route) => route is! PopupRoute);
          GoRouter.of(context).go('/calendar');
        },
        child: const Text('看这天的日程'),
      ),
      // An item acts once the menu has closed, and this Consumer with it:
      // the actions use the anchor's context and the downloads read here.
      Consumer(
        builder: (_, ref, _) {
          final downloads = ref.watch(musicDownloadsProvider);
          final progress = downloads.progressOf(track.id);
          if (progress != null) {
            return MenuItemButton(
              leadingIcon: const Icon(Icons.close_rounded),
              onPressed: () => downloads.cancel(track.id),
              child: Text('取消下载 ${(progress * 100).round()}%'),
            );
          }
          final saved = downloads.of(track.id) != null;
          return MenuItemButton(
            leadingIcon: Icon(
              saved ? Icons.delete_rounded : Icons.download_rounded,
            ),
            onPressed: !downloads.loaded
                ? null
                : saved
                ? () =>
                      unawaited(deleteMusicDownload(context, downloads, track))
                : () => unawaited(downloadMusic(context, downloads, track)),
            child: Text(saved ? '删除下载' : '下载到本机'),
          );
        },
      ),
    ],
    // A context below the anchor, whose render object is the card.
    builder: (context, menu, _) =>
        Builder(builder: (tile) => builder(tile, menu)),
  );
}

class MusicQueue extends StatefulWidget {
  const MusicQueue({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  State<MusicQueue> createState() => _MusicQueueState();
}

class _MusicQueueState extends State<MusicQueue> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // Opens on the song playing, the one before it just above. Rows are
    // all one height, so the list's length gives each row's.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final order = widget.handler.playOrder;
      final at = order.indexOf(widget.handler.index);
      final position = _scroll.position;
      if (at < 2 || position.maxScrollExtent <= 0) return;
      final row =
          (position.maxScrollExtent + position.viewportDimension) /
          order.length;
      _scroll.jumpTo(math.min((at - 1) * row, position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handler = widget.handler;
    final colors = Theme.of(context).colorScheme;
    final order = handler.playOrder;
    // A row is its song (and which copy of it), wherever a drag moves it,
    // so focus and state stay with the song rather than the place.
    final seen = <String, int>{};
    final keys = [
      for (final track in handler.tracks)
        ValueKey('${track.id}#${seen[track.id] = (seen[track.id] ?? -1) + 1}'),
    ];
    // Each song is dragged by its handle, so a tap still plays it and the
    // list still scrolls under a finger.
    return ReorderableListView.builder(
      scrollController: _scroll,
      buildDefaultDragHandles: false,
      itemCount: order.length,
      onReorderItem: handler.moveInQueue,
      itemBuilder: (context, at) {
        final index = order[at];
        final selected = index == handler.index;
        return Material(
          key: keys[index],
          color: selected
              ? colors.primaryContainer.withValues(alpha: .45)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.controlRadius),
          child: InkWell(
            onTap: () => handler.skipToQueueItem(index),
            borderRadius: BorderRadius.circular(AppTokens.controlRadius),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: _NowPlaying(track: handler.tracks[index], cover: 40),
                  ),
                  AppButton.icon(
                    tooltip: '移出队列',
                    onPressed: () => handler.removeTrack(index),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                  ReorderableDragStartListener(
                    index: at,
                    child: Tooltip(
                      message: '拖动调整顺序',
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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

/// Every version of a song in a panel, newest first: one plays from there
/// on, or all of them.
Future<void> showMusicVersions(
  BuildContext context,
  String title,
  List<MusicTrack> versions,
) => showAppPanel<void>(
  context: context,
  maxWidth: 560,
  builder: (_) => _MusicVersionsPanel(title: title, versions: versions),
);

class _MusicVersionsPanel extends ConsumerWidget {
  const _MusicVersionsPanel({required this.title, required this.versions});
  final String title;
  final List<MusicTrack> versions;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(
      musicAudioHandlerProvider.select((handler) => handler.current?.id),
    );
    final handler = ref.read(musicAudioHandlerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  '$title · ${versions.length} 次',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AppButton.withIcon(
                tonal: true,
                onPressed: versions.isEmpty
                    ? null
                    : () => unawaited(handler.playTracks(versions)),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('播放全部'),
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                sliver: DecoratedSliver(
                  decoration: AppCard.decorationOf(context, lift: false),
                  sliver: SliverList.builder(
                    itemCount: versions.length,
                    itemBuilder: (context, index) => musicSongDivided(
                      index,
                      MusicSongTile(
                        track: versions[index],
                        selected: versions[index].id == current,
                        onPlay: () => unawaited(
                          handler.playTracks(versions, start: index),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
