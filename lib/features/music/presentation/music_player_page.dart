import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_catalog_pages.dart';
import 'music_player_route.dart';
import 'music_playlist_pages.dart';
import 'music_widgets.dart';

enum _PlayerSide { lyrics, queue }

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// The full player: a large archival cover, lyrics, source switch, the song,
/// its progress and the controls; lyrics (or the queue) sit beside it on a
/// wide window, and lyrics toggle in place of the cover on a phone. Nothing
/// here but the progress and the lyrics view follows the playing position.
class MusicPlayerPage extends ConsumerStatefulWidget {
  const MusicPlayerPage({super.key});

  @override
  ConsumerState<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends ConsumerState<MusicPlayerPage> {
  var _showLyrics = false;
  var _side = _PlayerSide.lyrics;

  @override
  Widget build(BuildContext context) {
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    final track = ref.watch(musicAudioHandlerProvider.select((h) => h.current));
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
      child: MusicPlayerPull(child: _scaffold(context, handler, track)),
    );
  }

  Widget _scaffold(
    BuildContext context,
    MusicAudioHandler handler,
    MusicTrack? track,
  ) {
    final theme = Theme.of(context);
    final window = MediaQuery.sizeOf(context);
    // A wide window shows lyrics and queue beside the player instead of in
    // a sheet.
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
      body: ColoredBox(
        color: theme.scaffoldBackgroundColor,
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
                                showLyrics: !wide && _showLyrics,
                                onToggleLyrics: wide
                                    ? null
                                    : () => setState(
                                        () => _showLyrics = !_showLyrics,
                                      ),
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
                              padding: EdgeInsets.zero,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      8,
                                    ),
                                    child: AppSegments<_PlayerSide>(
                                      values: _PlayerSide.values,
                                      labelOf: (side) => switch (side) {
                                        _PlayerSide.lyrics => '歌词',
                                        _PlayerSide.queue => '播放队列',
                                      },
                                      selected: _side,
                                      onChanged: (side) =>
                                          setState(() => _side = side),
                                    ),
                                  ),
                                  Expanded(
                                    child: switch (_side) {
                                      _PlayerSide.lyrics => _PlayerLyrics(
                                        handler: handler,
                                      ),
                                      _PlayerSide.queue => _QueuePanel(
                                        handler: handler,
                                        compactHeader: true,
                                      ),
                                    },
                                  ),
                                ],
                              ),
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
    final timing = ref.watch(
      musicAudioHandlerProvider.select(
        (h) => h.sleepAt != null || h.sleepAfterSong,
      ),
    );
    final current = track == null
        ? null
        : ref.watch(musicCurrentProvider(track.id)).valueOrNull;
    final moreItems = track == null
        ? const <AppMenuEntry>[]
        : _moreMenuItems(context, ref, track, current);
    // Every version of the work, newest first, as far as they show.
    final workId = _nonEmpty(track?.workId) ?? _nonEmpty(current?.workId);
    final work = workId == null
        ? null
        : ref.watch(musicWorkProvider(workId)).valueOrNull;
    final versionList = work == null
        ? const <MusicTrack>[]
        : (musicDetailTracks(ref, work.performances).toList()..sort(
            (a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)),
          ));
    final versions = versionList.length;
    final repeatedly = track != null && versions > 1;
    void openVersions() =>
        unawaited(showMusicVersions(context, track!.title, versionList));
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
                (queue ? 40 : 0) +
                (moreItems.isNotEmpty || repeatedly ? 40 : 0);
            final compact = constraints.maxWidth < needed;
            // Short of room, the versions join the menu instead of taking a
            // button of their own.
            final menu = [
              if (repeatedly && compact) ...[
                AppMenuItem(
                  icon: AppIcons.history,
                  label: '唱过 $versions 次',
                  onSelected: openVersions,
                ),
                if (moreItems.isNotEmpty) const AppMenuDivider(),
              ],
              ...moreItems,
            ];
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
                      if (menu.isNotEmpty)
                        AppMenu(tooltip: '更多操作', items: menu),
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

List<AppMenuEntry> _moreMenuItems(
  BuildContext context,
  WidgetRef ref,
  MusicTrack track,
  FmPerformance? current,
) {
  final replayLink = current?.replayLink;
  final videoLink = current?.videoLink;
  final workId = _nonEmpty(current?.workId) ?? _nonEmpty(track.workId);
  final sessionId = _nonEmpty(current?.sessionId) ?? _nonEmpty(track.sessionId);
  if (replayLink == null &&
      videoLink == null &&
      workId == null &&
      sessionId == null) {
    return const [];
  }
  final links = ref.read(externalLinkServiceProvider);
  final toast = captureAppToast(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final router = GoRouter.maybeOf(context);

  Future<void> openExternal(Uri uri, String failMessage) async {
    final opened = await links.open(uri);
    if (!opened) toast(failMessage);
  }

  void goAfterClose(String path) {
    if (router != null && router.canPop()) {
      router.pop();
    } else if (navigator.canPop()) {
      navigator.pop();
    }
    router?.go(path);
  }

  final hasExternal = replayLink != null || videoLink != null;
  final hasInternal = workId != null || sessionId != null;

  return [
    if (replayLink != null)
      AppMenuItem(
        icon: AppIcons.recordings,
        label: '看录播',
        onSelected: () => unawaited(openExternal(replayLink, '暂时无法打开录播')),
      ),
    if (videoLink != null)
      AppMenuItem(
        icon: AppIcons.watchExternal,
        label: '看视频',
        onSelected: () => unawaited(openExternal(videoLink, '暂时无法打开视频')),
      ),
    if (hasExternal && hasInternal) const AppMenuDivider(),
    if (workId != null)
      AppMenuItem(
        icon: AppIcons.music,
        label: '查看作品',
        onSelected: () => goAfterClose(musicWorkPath(workId)),
      ),
    if (sessionId != null)
      AppMenuItem(
        icon: AppIcons.bilibiliChannel,
        label: '这场直播',
        onSelected: () => goAfterClose(musicSessionPath(sessionId)),
      ),
  ];
}

class _QueuePanel extends ConsumerWidget {
  const _QueuePanel({
    required this.handler,
    this.sheet = false,
    this.compactHeader = false,
  });
  final MusicAudioHandler handler;
  final bool sheet;
  final bool compactHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // What the list is drawn from.
    final count = ref
        .watch(
          musicAudioHandlerProvider.select(
            (h) => (h.queueRevision, h.index, h.tracks.length),
          ),
        )
        .$3;
    final title = compactHeader ? '共 $count 首' : '播放队列 · $count';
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
                    style: compactHeader
                        ? Theme.of(context).textTheme.bodySmall
                        : Theme.of(context).textTheme.titleLarge,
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
    required this.showLyrics,
    required this.onToggleLyrics,
  });
  final MusicAudioHandler handler;
  final MusicTrack track;
  final double availableHeight;
  final bool showLyrics;
  final VoidCallback? onToggleLyrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasNext = ref.watch(
      musicAudioHandlerProvider.select((h) => h.hasNext),
    );
    final hasSources = ref.watch(
      musicAudioHandlerProvider.select((h) => h.sources.length > 1),
    );
    final current = ref.watch(musicCurrentProvider(track.id)).valueOrNull;
    final versionLabel = track.versionLabel.isNotEmpty
        ? track.versionLabel
        : (current?.track.versionLabel ?? '');
    final originalArtist = _nonEmpty(current?.originalArtist);
    final singersLine = [
      if (track.singers.isNotEmpty) track.singers,
      if (track.dateLabel.isNotEmpty) track.dateLabel,
      if (track.isLive && versionLabel.isEmpty) 'Live',
    ].join(' · ');
    final metaLine = [
      if (versionLabel.isNotEmpty) versionLabel,
      if (originalArtist != null) '原唱 $originalArtist',
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Reserve room for the controls before giving space to the cover.
            // Large text can still scroll without reducing its scale.
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final controlsHeight =
                400 + (metaLine.isNotEmpty ? 20 : 0) + 120 * (textScale - 1);
            final size = math.min(
              math.min(constraints.maxWidth, 360.0),
              math.max(96.0, availableHeight - controlsHeight),
            );
            return AnimatedSwitcher(
              duration: appMotion(context, AppTokens.controlMotion),
              switchInCurve: AppCurves.standard,
              switchOutCurve: AppCurves.exit,
              child: showLyrics
                  ? SizedBox(
                      key: const ValueKey('lyrics'),
                      width: double.infinity,
                      height: math.max(size, 180.0),
                      child: AppCard(
                        padding: EdgeInsets.zero,
                        child: _PlayerLyrics(handler: handler),
                      ),
                    )
                  : SizedBox(
                      key: const ValueKey('cover'),
                      width: double.infinity,
                      height: size,
                      child: _PlayerCover(
                        handler: handler,
                        track: track,
                        size: size,
                      ),
                    ),
            );
          },
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final title = Text(
              track.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge,
            );
            final actions = [
              MusicPlaylistButton(track: track),
              MusicDownloadButton(track: track),
              MusicFavoriteButton(track: track),
            ];
            if (hasSources && constraints.maxWidth < 260 * textScale) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _SourceChip(handler: handler),
                      const Spacer(),
                      ...actions,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: title),
                if (hasSources) ...[
                  const SizedBox(width: 8),
                  _SourceChip(handler: handler),
                ],
                ...actions,
              ],
            );
          },
        ),
        if (singersLine.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            singersLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        if (metaLine.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            metaLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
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
              onPressed: hasNext ? handler.skipToPrevious : null,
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
        LayoutBuilder(
          builder: (context, constraints) {
            final searchClip = AppButton.withIcon(
              tonal: true,
              onPressed: () =>
                  openMusicSearch(context, ref, track, replay: false),
              icon: const Icon(AppIcons.search),
              label: const Text('搜切片'),
            );
            final searchReplay = AppButton.withIcon(
              tonal: true,
              onPressed: () =>
                  openMusicSearch(context, ref, track, replay: true),
              icon: const Icon(AppIcons.recordings),
              label: const Text('搜录播'),
            );
            if (onToggleLyrics == null) {
              return Row(
                spacing: 12,
                children: [
                  Expanded(child: searchClip),
                  Expanded(child: searchReplay),
                ],
              );
            }
            final lyricsButton = AppButton.withIcon(
              tonal: true,
              selected: showLyrics,
              onPressed: onToggleLyrics,
              icon: const Icon(AppIcons.subtitles),
              label: const Text('歌词'),
            );
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            if (constraints.maxWidth < 280 * textScale) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  lyricsButton,
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(child: searchClip),
                      Expanded(child: searchReplay),
                    ],
                  ),
                ],
              );
            }
            return Row(
              spacing: 8,
              children: [
                Expanded(flex: 5, child: lyricsButton),
                Expanded(flex: 6, child: searchClip),
                Expanded(flex: 6, child: searchReplay),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Compact pill in the title row for switching audio sources when the current
/// song offers more than one.
class _SourceChip extends ConsumerWidget {
  const _SourceChip({required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (sources, source) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.sources, h.source)),
    );
    if (sources.length <= 1) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = (source ?? sources.first).label;
    return AppMenu(
      items: [
        for (final kind in sources)
          AppMenuItem(
            label: kind.label,
            selected: kind == source,
            onSelected: () => unawaited(handler.useSource(kind)),
          ),
      ],
      builder: (context, toggle, open) => Tooltip(
        message: '切换音源',
        child: AppPressable(
          onTap: toggle,
          shape: AppShape.pill,
          semanticLabel: '音源：$label',
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: AppTokens.touchTarget(context),
            ),
            child: Center(
              widthFactor: 1,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: open
                      ? colors.primaryContainer
                      : colors.surfaceContainerHigh,
                  shape: AppShape.pill,
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 6, 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: open
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        AppIcons.expand,
                        size: 16,
                        color: open
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Loads and displays the playing song's lyrics: synced lines follow the
/// playback position, untimed lines scroll freely.
class _PlayerLyrics extends ConsumerWidget {
  const _PlayerLyrics({required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lyricsAsync = ref.watch(musicLyricsProvider);
    return lyricsAsync.when(
      loading: () => const Center(child: AppLoading.inline()),
      error: (_, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(
                '歌词加载失败',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              AppButton(
                tonal: true,
                onPressed: () => ref.invalidate(musicLyricsProvider),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
      data: (lyrics) {
        if (lyrics == null || lyrics.lines.isEmpty) {
          return Center(
            child: Text(
              '暂无歌词',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          );
        }
        return _LyricsList(handler: handler, lyrics: lyrics);
      },
    );
  }
}

class _LyricsList extends StatefulWidget {
  const _LyricsList({required this.handler, required this.lyrics});
  final MusicAudioHandler handler;
  final MusicLyrics lyrics;

  @override
  State<_LyricsList> createState() => _LyricsListState();
}

class _LyricsListState extends State<_LyricsList> {
  final _scroll = ScrollController();
  late List<GlobalKey> _lineKeys = _makeKeys(widget.lyrics.lines.length);
  late int _activeIndex = widget.lyrics.indexAt(widget.handler.position);
  var _manual = false;
  Timer? _resumeFollow;

  static List<GlobalKey> _makeKeys(int count) =>
      List<GlobalKey>.generate(count, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    widget.handler.positionListenable.addListener(_onPosition);
    if (_activeIndex >= 0) {
      _scheduleScrollTo(_activeIndex, jump: true);
    }
  }

  @override
  void didUpdateWidget(_LyricsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.handler != widget.handler) {
      oldWidget.handler.positionListenable.removeListener(_onPosition);
      widget.handler.positionListenable.addListener(_onPosition);
    }
    if (oldWidget.lyrics != widget.lyrics) {
      _resumeFollow?.cancel();
      _resumeFollow = null;
      _manual = false;
      _lineKeys = _makeKeys(widget.lyrics.lines.length);
      _activeIndex = widget.lyrics.indexAt(widget.handler.position);
      if (_activeIndex >= 0) {
        _scheduleScrollTo(_activeIndex, jump: true);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
        });
      }
    }
  }

  @override
  void dispose() {
    _resumeFollow?.cancel();
    widget.handler.positionListenable.removeListener(_onPosition);
    _scroll.dispose();
    super.dispose();
  }

  void _onPosition() {
    if (!widget.lyrics.timed) return;
    final next = widget.lyrics.indexAt(widget.handler.position);
    if (next == _activeIndex) return;
    setState(() => _activeIndex = next);
    if (!_manual && next >= 0) {
      _scheduleScrollTo(next);
    }
  }

  void _pauseFollow() {
    if (!widget.lyrics.timed) return;
    _manual = true;
    _resumeFollow?.cancel();
    _resumeFollow = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      _manual = false;
      if (_activeIndex >= 0) {
        _scheduleScrollTo(_activeIndex);
      }
    });
  }

  void _seekTo(int index, Duration at) {
    _resumeFollow?.cancel();
    _resumeFollow = null;
    _manual = false;
    final clamped = at < Duration.zero ? Duration.zero : at;
    unawaited(widget.handler.seek(clamped));
    _scheduleScrollTo(index);
  }

  void _scheduleScrollTo(int index, {bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (index < 0 || index >= _lineKeys.length) return;
      final targetContext = _lineKeys[index].currentContext;
      final renderObject = targetContext?.findRenderObject();
      if (renderObject == null || !renderObject.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (viewport == null) return;
      final reveal = viewport.getOffsetToReveal(renderObject, 1 / 3);
      final position = _scroll.position;
      final targetOffset = reveal.offset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((targetOffset - _scroll.offset).abs() < 1) return;
      final duration = appMotion(context, AppTokens.emphasisMotion);
      if (jump || duration == Duration.zero) {
        _scroll.jumpTo(targetOffset);
      } else {
        unawaited(
          _scroll.animateTo(
            targetOffset,
            duration: duration,
            curve: AppCurves.standard,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lines = widget.lyrics.lines;
    final timed = widget.lyrics.timed;
    final activeStyle = theme.textTheme.titleMedium?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w600,
    );
    final inactiveStyle = theme.textTheme.titleMedium?.copyWith(
      color: colors.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    final styleMotion = appMotion(context, AppTokens.controlMotion);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          final bottomPad = math.max(48.0, height * .55);
          final edge = height > 0 ? (20.0 / height).clamp(0.0, 0.15) : 0.0;
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, edge, 1 - edge, 1],
            ).createShader(bounds),
            child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) _pauseFollow();
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if ((notification is ScrollStartNotification &&
                          notification.dragDetails != null) ||
                      (notification is ScrollUpdateNotification &&
                          notification.dragDetails != null) ||
                      (notification is UserScrollNotification &&
                          notification.direction != ScrollDirection.idle)) {
                    _pauseFollow();
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(12, 24, 12, bottomPad),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, line) in lines.indexed)
                              KeyedSubtree(
                                key: _lineKeys[i],
                                child: _LyricLineRow(
                                  text: line.text,
                                  active: timed && i == _activeIndex,
                                  style: timed && i == _activeIndex
                                      ? activeStyle
                                      : inactiveStyle,
                                  duration: styleMotion,
                                  onTap: timed && line.at != null
                                      ? () => _seekTo(i, line.at!)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LyricLineRow extends StatelessWidget {
  const _LyricLineRow({
    required this.text,
    required this.active,
    required this.style,
    required this.duration,
    required this.onTap,
  });
  final String text;
  final bool active;
  final TextStyle? style;
  final Duration duration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: AnimatedDefaultTextStyle(
        duration: duration,
        curve: AppCurves.standard,
        style: style ?? DefaultTextStyle.of(context).style,
        child: Text(text),
      ),
    );
    if (onTap == null) return child;
    return AppPressable(
      onTap: onTap,
      radius: AppTokens.controlRadius,
      pressScale: 0.985,
      hapticOnTap: true,
      selected: active ? true : null,
      child: child,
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
              track: widget.track,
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
