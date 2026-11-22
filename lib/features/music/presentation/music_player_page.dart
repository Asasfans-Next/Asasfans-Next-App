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
import '../../../shared/widgets/app_panel.dart';
import '../application/music_audio_handler.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_playlist_pages.dart';
import 'music_widgets.dart';

/// The full player: a large cover over a wash of the first singer's colour,
/// the song, its progress and the controls; the queue beside it on a wide
/// window, in a sheet on a phone.
class MusicPlayerPage extends ConsumerWidget {
  const MusicPlayerPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider);
    final track = handler.current;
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
      child: _scaffold(context, handler, track, tone),
    );
  }

  Widget _scaffold(
    BuildContext context,
    MusicAudioHandler handler,
    MusicTrack? track,
    Color tone,
  ) {
    final theme = Theme.of(context);
    // The bar's words beside the back button and the queue, roughly: with
    // large text on a narrow window they give way to shorter ones.
    final compact =
        MediaQuery.sizeOf(context).width <
        200 + 116 * MediaQuery.textScalerOf(context).scale(1);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: AppButton.icon(
          tooltip: '收起播放页',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(AppIcons.dismissPlayer, size: 28),
        ),
        actions: [
          // Off the player itself, whose height is spoken for.
          if (track != null) _VersionsButton(track: track, compact: compact),
          if (track != null)
            MusicSleepButton(handler: handler, compact: compact),
          // A wide window shows the queue beside the player instead.
          if (track != null &&
              MediaQuery.sizeOf(context).width -
                      MediaQuery.paddingOf(context).horizontal <
                  AppTokens.expanded)
            AppButton.icon(
              tooltip: '播放队列',
              onPressed: () => showAppSheet<void>(
                context,
                detents: const [0.72],
                showDragHandle: true,
                builder: (context) => SafeArea(
                  child: Consumer(
                    builder: (context, ref, _) => _QueuePanel(
                      handler: ref.watch(musicAudioHandlerProvider),
                    ),
                  ),
                ),
              ),
              icon: const Icon(AppIcons.queue),
            ),
          const SizedBox(width: 8),
        ],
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
                            child: _PlayerContent(
                              handler: handler,
                              track: track,
                              availableHeight: bounds.maxHeight - 32,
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
                              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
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

class _QueuePanel extends StatelessWidget {
  const _QueuePanel({required this.handler});
  final MusicAudioHandler handler;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '播放队列 · ${handler.tracks.length}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            AppButton.withIcon(
              onPressed: handler.tracks.isEmpty
                  ? null
                  : () {
                      // An empty queue puts the player away with it: the
                      // sheet the queue is in, if any, then the page.
                      final navigator = Navigator.of(context);
                      if (ModalRoute.of(context) is PopupRoute) {
                        navigator.pop();
                      }
                      unawaited(navigator.maybePop());
                      unawaited(handler.clear());
                    },
              icon: const Icon(AppIcons.clearQueue),
              label: const Text('清空'),
            ),
          ],
        ),
      ),
      Expanded(child: MusicQueue(handler: handler)),
    ],
  );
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
            return Align(
              alignment: Alignment.center,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    AppTokens.playerArtworkRadius,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 32,
                      offset: Offset(0, 14),
                    ),
                  ],
                ),
                child: MusicCover(
                  members: track.members,
                  size: size,
                  radius: AppTokens.playerArtworkRadius,
                ),
              ),
            );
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
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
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
              onPressed: handler.hasNext ? handler.skipToNext : null,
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

/// 唱过 N 次 in the bar when the catalogue holds this song on more than one
/// day: every version in a panel, to play one or all of them.
class _VersionsButton extends ConsumerWidget {
  const _VersionsButton({required this.track, this.compact = false});
  final MusicTrack track;

  /// Only the icon, its words in the tooltip, when the bar is full.
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      musicVersionsProvider(track.title).select((versions) => versions.length),
    );
    if (count < 2) return const SizedBox.shrink();
    void open() => showMusicVersions(
      context,
      track.title,
      ref.read(musicVersionsProvider(track.title)),
    );
    return compact
        ? AppButton.icon(
            tooltip: '唱过 $count 次',
            onPressed: open,
            icon: const Icon(AppIcons.history),
          )
        : AppButton.withIcon(
            onPressed: open,
            icon: const Icon(AppIcons.history, size: 18),
            label: Text('唱过 $count 次'),
          );
  }
}
