import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../application/music_audio_handler.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_player_route.dart';
import 'music_playlist_pages.dart';
import 'music_widgets.dart';

/// The full player: a large cover over a wash of the first singer's colour,
/// the song, its progress and the controls; the queue beside it on a wide
/// window, in a sheet on a phone. Nothing here but the progress follows the
/// playing position.
class MusicPlayerPage extends ConsumerWidget {
  const MusicPlayerPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    final track = ref.watch(musicAudioHandlerProvider.select((h) => h.current));
    final theme = Theme.of(context);
    final tone =
        AppTheme.memberColors[track?.members.firstOrNull] ??
        theme.colorScheme.primary;
    // A keyboard does what a media player's does: Space plays or pauses
    // while nothing on the page has focus (a focused button or menu item
    // keeps Space for itself), ⌘→ / ⌘← (Ctrl on other systems) change song
    // as they do over the sections, and Esc puts the page away. A held key
    // does not repeat.
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final keys = HardwareKeyboard.instance;
        if (apple ? keys.isMetaPressed : keys.isControlPressed) {
          final skip = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowRight => handler.skipToNext,
            LogicalKeyboardKey.arrowLeft => handler.skipToPrevious,
            _ => null,
          };
          if (skip != null) {
            unawaited(skip());
            return KeyEventResult.handled;
          }
        }
        if (event.logicalKey == LogicalKeyboardKey.space &&
            node.hasPrimaryFocus) {
          if (track != null && !handler.loading) {
            unawaited(handler.playing ? handler.pause() : handler.play());
          }
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          unawaited(Navigator.maybePop(context));
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MusicPlayerPull(child: _scaffold(context, handler, track, tone)),
    );
  }

  Widget _scaffold(
    BuildContext context,
    MusicAudioHandler handler,
    MusicTrack? track,
    Color tone,
  ) {
    final theme = Theme.of(context);
    final window = MediaQuery.sizeOf(context);
    // A wide window shows the queue beside the player instead of in a sheet.
    final queueBeside =
        window.width - MediaQuery.paddingOf(context).horizontal >=
        AppTokens.expanded;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: _PlayerBar(
        handler: handler,
        track: track,
        queue: track != null && !queueBeside,
        textScaler: MediaQuery.textScalerOf(context),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tone.withValues(alpha: .28),
              theme.scaffoldBackgroundColor,
            ],
            stops: const [0, .7],
          ),
        ),
        child: track == null
            ? const Center(child: Text('播放队列为空'))
            : SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= AppTokens.expanded;
                    // Tighter side padding on narrow phone widths (< 360).
                    final gutter = constraints.maxWidth < 360 ? 16.0 : 24.0;
                    final player = LayoutBuilder(
                      builder: (context, bounds) => Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
                            child: MusicPlayerPull(
                              child: _PlayerContent(
                                handler: handler,
                                track: track,
                                availableHeight: bounds.maxHeight - 32,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                    if (!wide) return player;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 5, child: player),
                        Expanded(
                          flex: 4,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 24, 24),
                            child: AppCard(
                              padding: const EdgeInsets.only(top: 16),
                              child: _QueuePanel(handler: handler),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }
}

/// The player's bar: put away on the left; on the right 唱过 N 次 in words
/// where they fit, then the icons in one capsule. When a narrow window or
/// large text leaves no room for words, the versions join the capsule.
class _PlayerBar extends ConsumerWidget implements PreferredSizeWidget {
  const _PlayerBar({
    required this.handler,
    required this.track,
    required this.queue,
    required this.textScaler,
  });
  final MusicAudioHandler handler;
  final MusicTrack? track;

  /// Whether the queue opens from here.
  final bool queue;
  final TextScaler textScaler;

  // Words in the capsule make it taller than its icons.
  double get _rowHeight => math.max(48, textScaler.scale(14) * 1.3 + 20);

  @override
  Size get preferredSize => Size.fromHeight(_rowHeight + 12);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = this.track;
    final versions = track == null
        ? 0
        : ref.watch(
            musicVersionsProvider(
              track.title,
            ).select((versions) => versions.length),
          );
    final timing = ref.watch(
      musicAudioHandlerProvider.select(
        (h) => h.sleepAt != null || h.sleepAfterSong,
      ),
    );
    final repeatedly = track != null && versions > 1;
    void openVersions() => unawaited(
      showMusicVersions(
        context,
        track!.title,
        ref.read(musicVersionsProvider(track.title)),
      ),
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // What the words need, roughly, beside the round buttons.
            final scale = textScaler.scale(1);
            final needed =
                48 +
                8 +
                (repeatedly ? 54 + 70 * scale + 8 : 0) +
                8 +
                (timing ? 46 + 50 * scale : 36) +
                40;
            final compact = constraints.maxWidth < needed;
            return Row(
              children: [
                AppGlassButton.icon(
                  tooltip: '收起播放页',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(AppIcons.dismissPlayer, size: 28),
                ),
                const Spacer(),
                if (repeatedly && !compact) ...[
                  AppGlassButton.withIcon(
                    onPressed: openVersions,
                    icon: const Icon(AppIcons.history),
                    label: Text('唱过 $versions 次'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (track != null)
                  AppGlassGroup(
                    children: [
                      if (repeatedly && compact)
                        AppGlassButton.icon(
                          tooltip: '唱过 $versions 次',
                          onPressed: openVersions,
                          icon: const Icon(AppIcons.history),
                        ),
                      MusicSleepButton(handler: handler, compact: compact),
                      if (queue)
                        AppGlassButton.icon(
                          tooltip: '播放队列',
                          onPressed: () => unawaited(
                            showAppSheet<void>(
                              context,
                              detents: const [.6, .94],
                              builder: (_) =>
                                  _QueuePanel(handler: handler, sheet: true),
                            ),
                          ),
                          icon: const Icon(AppIcons.queue),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QueuePanel extends ConsumerWidget {
  const _QueuePanel({required this.handler, this.sheet = false});
  final MusicAudioHandler handler;
  final bool sheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // What the list is drawn from.
    final count = ref
        .watch(
          musicAudioHandlerProvider.select(
            (h) => (h.queueRevision, h.index, h.shuffled, h.tracks.length),
          ),
        )
        .$4;
    final title = '播放队列 · $count';
    final clear = AppButton.withIcon(
      onPressed: count == 0
          ? null
          : () {
              // An empty queue puts the player away with it: the sheet the
              // queue is in, if any, then the page.
              final navigator = Navigator.of(context);
              if (ModalRoute.of(context) is PopupRoute) navigator.pop();
              unawaited(navigator.maybePop());
              unawaited(handler.clear());
            },
      icon: const Icon(AppIcons.clearQueue),
      label: const Text('清空'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sheet)
          AppPanelHeader(title: title, actions: [clear])
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                clear,
              ],
            ),
          ),
        Expanded(child: MusicQueue(handler: handler)),
      ],
    );
  }
}

class _PlayerContent extends ConsumerWidget {
  const _PlayerContent({
    required this.handler,
    required this.track,
    required this.availableHeight,
  });
  final MusicAudioHandler handler;
  final MusicTrack track;
  final double availableHeight;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hasNext = ref.watch(
      musicAudioHandlerProvider.select((h) => h.hasNext),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Reserve room for the controls before giving space to the cover.
            // Large text can still scroll without reducing its scale.
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final controlsHeight = 400 + 120 * (textScale - 1);
            final size = math.min(
              math.min(constraints.maxWidth, 360.0),
              math.max(96.0, availableHeight - controlsHeight),
            );
            return _PlayerCover(handler: handler, track: track, size: size);
          },
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge,
              ),
            ),
            MusicPlaylistButton(track: track),
            MusicDownloadButton(track: track),
            MusicFavoriteButton(track: track),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [
            track.singers,
            track.dateLabel,
            if (track.isLive) 'Live',
          ].join(' · '),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        MusicProgress(handler: handler),
        const SizedBox(height: 8),
        // Symmetric around the play button so it sits on the centre line.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            MusicShuffleButton(handler: handler),
            AppButton.icon(
              tooltip: '上一首',
              onPressed: handler.skipToPrevious,
              icon: const Icon(AppIcons.skipPrevious, size: 36),
            ),
            MusicPlayButton(handler: handler, size: 48),
            AppButton.icon(
              tooltip: '下一首',
              onPressed: hasNext ? handler.skipToNext : null,
              icon: const Icon(AppIcons.skipNext, size: 36),
            ),
            MusicRepeatButton(handler: handler),
          ],
        ),
        const SizedBox(height: 16),
        const MusicVolumeControl(),
        const SizedBox(height: 16),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: AppButton.withIcon(
                tonal: true,
                onPressed: () =>
                    openMusicSearch(context, ref, track, replay: false),
                icon: const Icon(AppIcons.search),
                label: const Text('搜切片'),
              ),
            ),
            Expanded(
              child: AppButton.withIcon(
                tonal: true,
                onPressed: () =>
                    openMusicSearch(context, ref, track, replay: true),
                icon: const Icon(AppIcons.recordings),
                label: const Text('搜录播'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The large cover. It sits back a size while the song is paused and springs
/// forward as it plays; a swipe sideways changes song, as on the mini player.
class _PlayerCover extends ConsumerStatefulWidget {
  const _PlayerCover({
    required this.handler,
    required this.track,
    required this.size,
  });
  final MusicAudioHandler handler;
  final MusicTrack track;
  final double size;

  @override
  ConsumerState<_PlayerCover> createState() => _PlayerCoverState();
}

class _PlayerCoverState extends ConsumerState<_PlayerCover>
    with TickerProviderStateMixin {
  static const _paused = .86;

  /// How fast a swipe must end to count, in logical px a second.
  static const _fling = 300.0;

  late final _scale = AnimationController.unbounded(
    value: widget.handler.playing || widget.handler.loading ? 1 : _paused,
    vsync: this,
  );
  late final _shift = AnimationController.unbounded(vsync: this);

  @override
  void dispose() {
    _scale.dispose();
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      musicAudioHandlerProvider.select((h) => (h.playing, h.loading)),
      (_, next) {
        final (playing, loading) = next;
        // A song being opened is about to settle either way.
        if (loading) return;
        unawaited(_scale.springTo(context, playing ? 1 : _paused));
      },
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onHorizontalDragStart: (_) => _shift.stop(),
      onHorizontalDragUpdate: (details) {
        if (appMotion(context, AppTokens.controlMotion) == Duration.zero) {
          return;
        }
        _shift.value += details.delta.dx / 2;
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -_fling) unawaited(widget.handler.skipToNext());
        if (velocity > _fling) unawaited(widget.handler.skipToPrevious());
        unawaited(_shift.springTo(context, 0, velocity: velocity / 2));
      },
      onHorizontalDragCancel: () => unawaited(_shift.springTo(context, 0)),
      child: Center(
        heightFactor: 1,
        child: AnimatedBuilder(
          animation: _shift,
          builder: (context, child) => Transform.translate(
            offset: Offset(_shift.value, 0),
            child: child,
          ),
          child: ScaleTransition(
            scale: _scale,
            child: MusicCoverHero(
              members: widget.track.members,
              size: widget.size,
              radius: AppTokens.playerArtworkRadius,
              lifted: true,
            ),
          ),
        ),
      ),
    );
  }
}
