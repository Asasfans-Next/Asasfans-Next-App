import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_glass_scope.dart';
import '../../preferences/application/preferences_controller.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_lyric_versions.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_widgets.dart';

/// Loads and displays the playing song's lyrics: synced lines follow the
/// playback position, untimed lines scroll freely.
class MusicLyricsView extends ConsumerWidget {
  const MusicLyricsView({super.key, required this.handler, this.full = false});
  final bool full;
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
              '这首歌暂无歌词',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          );
        }
        final track = handler.current;
        final cues = lyrics.lines
            .where(
              (l) =>
                  l.at != null &&
                  !l.at!.isNegative &&
                  (handler.duration <= Duration.zero ||
                      l.at! < handler.duration),
            )
            .toList();
        return Column(
          children: [
            if (!full || cues.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (track != null && cues.isNotEmpty)
                    AppButton.icon(
                      tooltip: '下载 SRT 歌词',
                      icon: const Icon(AppIcons.download),
                      onPressed: () => _export(context, track, cues),
                    ),
                  if (!full)
                    AppButton.icon(
                      tooltip: '全屏歌词',
                      icon: const Icon(AppIcons.resetZoom),
                      onPressed: () => showFullLyrics(context),
                    ),
                ],
              ),
            Expanded(
              child: _LyricsList(
                key: ObjectKey(lyrics),
                handler: handler,
                lyrics: lyrics,
              ),
            ),
          ],
        );
      },
    );
  }
}

final _syncSource = FutureProvider.autoDispose<MusicSourceKind?>((ref) {
  final (id, source, available) = ref.watch(
    musicAudioHandlerProvider.select(
      (h) => (h.current?.id, h.source, h.sources),
    ),
  );
  if (id == null || available.length < 2) return null;
  return findSyncSource(
    ref.watch(asfmApiProvider),
    ref.watch(musicStreamRepositoryProvider),
    id,
    source,
    available,
  );
});

class _LyricsList extends ConsumerStatefulWidget {
  const _LyricsList({super.key, required this.handler, required this.lyrics});
  final MusicAudioHandler handler;
  final MusicLyrics lyrics;

  @override
  ConsumerState<_LyricsList> createState() => _LyricsListState();
}

class _LyricsListState extends ConsumerState<_LyricsList> {
  final _scroll = ScrollController();
  var _expanded = false;
  late final List<GlobalKey> _lineKeys = _makeKeys(widget.lyrics.lines.length);
  late int _activeIndex = widget.lyrics.indexAt(widget.handler.position);
  var _manual = false;
  Timer? _resumeFollow;
  Timer? _wordTimer;
  late final ValueNotifier<Duration> _clock;

  static List<GlobalKey> _makeKeys(int count) =>
      List<GlobalKey>.generate(count, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    _clock = ValueNotifier(widget.handler.position);
    if (widget.lyrics.timed &&
        widget.lyrics.lines.any((line) => line.words.isNotEmpty)) {
      _wordTimer = Timer.periodic(const Duration(seconds: 1) ~/ 30, (_) {
        if (widget.handler.playing && TickerMode.valuesOf(context).enabled) {
          _onPosition();
        }
      });
    }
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
  }

  @override
  void dispose() {
    _resumeFollow?.cancel();
    _wordTimer?.cancel();
    _clock.dispose();
    widget.handler.positionListenable.removeListener(_onPosition);
    _scroll.dispose();
    super.dispose();
  }

  void _onPosition() {
    if (!widget.lyrics.timed) return;
    final position = widget.handler.position;
    if (_clock.value == position) return;
    _clock.value = position;
    final next = widget.lyrics.indexAt(position);
    if (next == _activeIndex) return;
    setState(() => _activeIndex = next);
    if (!_manual) {
      _scheduleScrollTo(math.max(0, next));
    }
  }

  void _pauseFollow() {
    if (!widget.lyrics.timed) return;
    if (!_manual) setState(() => _manual = true);
    _resumeFollow?.cancel();
    _resumeFollow = Timer(const Duration(seconds: 4), _follow);
  }

  void _follow() {
    _resumeFollow?.cancel();
    setState(() => _manual = false);
    _scheduleScrollTo(math.max(0, _activeIndex));
  }

  void _seekTo(int index, Duration at) {
    _resumeFollow?.cancel();
    _resumeFollow = null;
    if (_manual) setState(() => _manual = false);
    final clamped = at < Duration.zero ? Duration.zero : at;
    final handler = widget.handler;
    unawaited(() async {
      await handler.seek(clamped);
      // As on the web radio, a tapped line plays from there.
      if (!handler.playing) await handler.play();
    }());
    _scheduleScrollTo(index);
  }

  /// A line can be tapped when it falls inside the audio being played; a
  /// clip that ends before the lyrics do would otherwise skip the song.
  bool _canSeek(MusicLyricLine line) {
    final at = line.at;
    if (at == null || at.isNegative) return false;
    final length = widget.handler.duration;
    return length <= Duration.zero || at < length;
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
    final settings = ref.watch(
      preferencesControllerProvider.select((state) => state.values.musicLyrics),
    );
    final source = timed ? null : ref.watch(_syncSource).valueOrNull;
    final track = widget.handler.current;
    final text = theme.textTheme;
    final base = [
      text.titleSmall,
      text.titleMedium,
      text.titleLarge,
      text.headlineSmall,
    ][settings.size];
    final activeStyle = base?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w600,
    );
    final inactiveStyle = base?.copyWith(
      color: colors.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    final styleMotion = appMotion(context, AppTokens.controlMotion);
    final folded = !timed && !settings.showText && !_expanded;
    final sync = source == null
        ? null
        : AppButton(
            tonal: true,
            onPressed: () => widget.handler.useSource(source),
            child: Text('使用${source.label}同步歌词'),
          );
    if (folded) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            spacing: 8,
            children: [
              ?sync,
              AppButton(
                tonal: true,
                onPressed: () => setState(() => _expanded = true),
                child: const Text('显示文本歌词'),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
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
                        if (sync != null)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 20),
                              child: Center(child: sync),
                            ),
                          ),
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
                                      line: line,
                                      clock: _clock,
                                      centered: settings.centered,
                                      distance: _activeIndex < 0 || _manual
                                          ? 0
                                          : (i - _activeIndex).abs().clamp(
                                              0,
                                              4,
                                            ),
                                      versions:
                                          line.at == null ||
                                              line.at!.isNegative ||
                                              track == null
                                          ? null
                                          : () => _showVersions(
                                              context,
                                              ref,
                                              track,
                                              widget.lyrics,
                                              i,
                                            ),
                                      active: timed && i == _activeIndex,
                                      style: timed && i == _activeIndex
                                          ? activeStyle
                                          : inactiveStyle,
                                      duration: styleMotion,
                                      onTap: _canSeek(line)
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
        ),
        if (_manual && _activeIndex >= 0)
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppButton(
                tonal: true,
                onPressed: _follow,
                child: const Text('回到当前句'),
              ),
            ),
          ),
      ],
    );
  }
}

class _LyricLineRow extends StatelessWidget {
  const _LyricLineRow({
    required this.line,
    required this.clock,
    required this.active,
    required this.centered,
    required this.distance,
    required this.versions,
    required this.style,
    required this.duration,
    required this.onTap,
  });
  final MusicLyricLine line;
  final ValueListenable<Duration> clock;
  final bool active;
  final bool centered;
  final int distance;
  final VoidCallback? versions;
  final TextStyle? style;
  final Duration duration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = AnimatedOpacity(
      opacity: 1 - distance * .11,
      duration: duration,
      child: AnimatedScale(
        scale: 1 - distance * .035,
        duration: duration,
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: AnimatedDefaultTextStyle(
            duration: duration,
            curve: AppCurves.standard,
            style: style ?? DefaultTextStyle.of(context).style,
            child: active && line.words.isNotEmpty
                ? ValueListenableBuilder<Duration>(
                    valueListenable: clock,
                    builder: (context, position, _) {
                      final elapsed = (position - line.at!).inMilliseconds;
                      final colors = Theme.of(context).colorScheme;
                      return Text.rich(
                        TextSpan(
                          children: [
                            for (final word in line.words)
                              TextSpan(
                                text: word.text,
                                style: TextStyle(
                                  color: elapsed < word.startMs
                                      ? colors.onSurfaceVariant
                                      : elapsed < word.startMs + word.durationMs
                                      ? colors.primary
                                      : colors.onSurface,
                                ),
                              ),
                          ],
                        ),
                        semanticsLabel: line.text,
                        textAlign: centered ? TextAlign.center : TextAlign.left,
                      );
                    },
                  )
                : Text(
                    line.text,
                    textAlign: centered ? TextAlign.center : TextAlign.left,
                  ),
          ),
        ),
      ),
    );
    if (onTap == null) return child;
    return AppPressable(
      onTap: onTap,
      onLongPress: versions,
      onSecondaryTap: versions,
      radius: AppTokens.controlRadius,
      pressScale: 0.985,
      hapticOnTap: true,
      selected: active ? true : null,
      child: Row(
        children: [
          if (centered && versions != null)
            SizedBox(width: AppTokens.touchTarget(context)),
          Expanded(child: child),
          if (versions != null)
            AppButton.icon(
              tooltip: '按这句换版本',
              icon: const Icon(AppIcons.more),
              onPressed: versions,
            ),
        ],
      ),
    );
  }
}

void showFullLyrics(BuildContext context) {
  final duration = appMotion(context, AppTokens.controlMotion);
  Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (_, _, _) => const _FullLyrics(),
    ),
  );
}

class _FullLyrics extends ConsumerWidget {
  const _FullLyrics();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(musicAudioHandlerProvider.select((h) => h.current));
    final handler = ref.watch(musicAudioHandlerProvider.notifier);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (track != null && !handler.loading) {
            unawaited(handler.playing ? handler.pause() : handler.play());
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (track != null && AppGlassScope.of(context).usesLiquid)
                ExcludeSemantics(
                  child: RepaintBoundary(
                    child: Opacity(
                      opacity: .24,
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 40,
                          sigmaY: 40,
                          tileMode: ui.TileMode.clamp,
                        ),
                        child: FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: MusicCover(
                            size: 360,
                            members: track.members,
                            trackId: track.id,
                            cover: track.cover,
                            frame: track.frame,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppTokens.expanded,
                    ),
                    child: Column(
                      children: [
                        AppPanelHeader(title: track?.title ?? '歌词'),
                        Expanded(
                          child: MusicLyricsView(handler: handler, full: true),
                        ),
                        if (track != null)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                MusicPlayButton(handler: handler, size: 48),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: MusicProgress(handler: handler),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _stamp(Duration time) {
  final ms = (time.inMicroseconds / 1000).round();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(ms ~/ 3600000)}:${two(ms ~/ 60000 % 60)}:${two(ms ~/ 1000 % 60)},${(ms % 1000).toString().padLeft(3, '0')}';
}

String _srt(List<MusicLyricLine> lines) {
  final cues = StringBuffer();
  for (final (i, line) in lines.indexed) {
    final start = line.at!;
    var end = start + const Duration(seconds: 8);
    if (i + 1 < lines.length && lines[i + 1].at! < end) end = lines[i + 1].at!;
    if (i > 0) cues.writeln();
    cues
      ..writeln(i + 1)
      ..writeln('${_stamp(start)} --> ${_stamp(end)}')
      ..writeln(line.text.trim());
  }
  return cues.toString();
}

Future<void> _export(
  BuildContext context,
  MusicTrack track,
  List<MusicLyricLine> lines,
) async {
  final name = [
    track.title,
    if (track.dateLabel.isNotEmpty) track.dateLabel,
  ].join(' ').replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_');
  final file = XFile.fromData(
    utf8.encode(_srt(lines)),
    name: '$name.srt',
    mimeType: 'application/x-subrip',
  );
  try {
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final box = context.findRenderObject()! as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [file],
          fileNameOverrides: ['$name.srt'],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } else {
      final path = await getSaveLocation(
        suggestedName: '$name.srt',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'SRT', extensions: ['srt']),
        ],
      );
      if (path != null) await file.saveTo(path.path);
    }
  } on Exception {
    if (context.mounted) showAppToast(context, '歌词导出失败，请重试');
  }
}

void _showVersions(
  BuildContext context,
  WidgetRef ref,
  MusicTrack track,
  MusicLyrics lyrics,
  int index,
) {
  final handler = ref.read(musicAudioHandlerProvider);
  final source = handler.source;
  final fromReplay = handler.fromReplay;
  final preference = ref.read(preferencesControllerProvider).values.musicSource;
  final api = ref.read(asfmApiProvider);
  final streams = ref.read(musicStreamRepositoryProvider);
  final current = ref.read(musicCurrentProvider(track.id)).valueOrNull;
  final workId = current?.workId ?? track.workId;
  Future<LyricMatches> load() async {
    if (workId == null || workId.isEmpty) {
      return (matches: <LyricVersion>[], failed: false);
    }
    return findLyricVersions(
      api,
      streams,
      workId: workId,
      id: current?.id ?? track.id,
      preferred: source,
      preference: preference,
      fromReplay: fromReplay,
      lines: lyrics.lines,
      index: index,
    );
  }

  Future<LyricMatches>? request;
  showAppSheet<void>(
    context,
    detents: const [.5, 1],
    maxWidth: 560,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Column(
        children: [
          const AppPanelHeader(title: '按这句换版本'),
          Expanded(
            child: FutureBuilder<LyricMatches>(
              future: request ??= load(),
              builder: (context, result) {
                if (result.connectionState != ConnectionState.done) {
                  return const Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [AppLoading.inline(), Text('正在查找版本…')],
                    ),
                  );
                }
                final matches = result.data?.matches ?? const <LyricVersion>[];
                final failed = result.data?.failed ?? true;
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (matches.isNotEmpty)
                      AppSection(
                        children: [
                          for (final match in matches)
                            AppRow(
                              leading: const Icon(AppIcons.play),
                              title: Text(
                                [
                                  match.track.dateLabel,
                                  match.track.versionLabel,
                                  match.track.singers,
                                ].where((s) => s.isNotEmpty).join(' · '),
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                unawaited(
                                  handler.playPerformance(
                                    match.track,
                                    at: match.at,
                                    source: match.source,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    if (failed)
                      AppButton(
                        tonal: true,
                        onPressed: () => setState(() => request = null),
                        child: const Text('有版本加载失败，重试'),
                      )
                    else if (matches.isEmpty)
                      const Center(child: Text('没有其他版本唱到这一句')),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
