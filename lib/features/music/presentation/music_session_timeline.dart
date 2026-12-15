part of 'music_session_page.dart';

typedef _Block = ({int index, int start, int end});

// Offsets map a part's local media time onto the main replay.
int? _offset(
  FmReplaySource source,
  int start,
  int end, {
  bool reverse = false,
}) {
  if (source.alignedIntervals.isEmpty) {
    return source.alignedOffsetMs ?? (source.primary ? 0 : null);
  }
  int? offset;
  var best = 0;
  for (final interval in source.alignedIntervals) {
    final shift = reverse ? interval.offsetMs : 0;
    final left = interval.sourceStartMs + shift;
    final right = interval.sourceEndMs + shift;
    final overlap = math.min<int>(right, end) - math.max<int>(left, start);
    if (reverse && left <= start && start < right) return interval.offsetMs;
    if (overlap > best) {
      best = overlap;
      offset = interval.offsetMs;
    }
  }
  return offset;
}

bool _contains(FmReplaySource source, int ms) =>
    ms >= source.startMs &&
    (source.endMs == null || ms < source.endMs!) &&
    (source.duration == Duration.zero || ms < source.duration.inMilliseconds);

List<_Block> _songBlocks(FmSession session) {
  final duration = session.replayDuration?.inMilliseconds;
  final blocks = <_Block>[];
  for (final (index, song) in session.performances.indexed) {
    final groups = <(String, String), List<FmReplayAnchor>>{};
    for (final a in song.anchors) {
      if (a.kind.endsWith('_replay') && a.end > a.start) {
        (groups[(a.bvid, a.kind)] ??= []).add(a);
      }
    }
    final main =
        session.replayBvid ??
        session.replays.where((s) => s.primary).firstOrNull?.bvid;
    for (final group in [
      ...groups.values.where((g) => g.first.bvid == main),
      ...groups.values.where((g) => g.first.bvid != main),
    ]) {
      final before = blocks.length;
      final used = <(Duration, Duration)>{};
      for (final a in group) {
        final start = a.start.inMilliseconds;
        final end = a.end.inMilliseconds;
        final source = session.replays
            .where(
              (s) =>
                  s.bvid == a.bvid && s.page == a.page && _contains(s, start),
            )
            .firstOrNull;
        final offset = source == null
            ? (a.bvid == main && a.page == 1 ? 0 : null)
            : _offset(source, start, end);
        if (offset == null) continue;
        final left = math.max(0, start + offset);
        final right = math.min(duration ?? (end + offset), end + offset);
        if (right <= left || !used.add((a.sourceStart, a.sourceEnd))) continue;
        blocks.add((index: index, start: left, end: right));
      }
      if (blocks.length > before) break;
    }
  }
  return blocks..sort((a, b) => a.start.compareTo(b.start));
}

Uri? _replayLink(FmSession session, FmReplaySource? source, String? trackId) {
  if (source == null) {
    if (session.replayUrl case final url? when url.hasAuthority) return url;
    return session.replayBvid == null
        ? null
        : biliVideoLink(session.replayBvid!);
  }
  final first = (source.startMs / 1000).ceil();
  var seconds = first;
  if (trackId != null) {
    final index = session.performances.indexWhere((p) => p.id == trackId);
    if (index < 0) return null;
    final direct = session.performances[index].anchors
        .where(
          (a) =>
              a.bvid == source.bvid &&
              a.page == source.page &&
              a.kind.endsWith('_replay') &&
              _contains(source, a.start.inMilliseconds),
        )
        .firstOrNull;
    if (direct != null) {
      seconds = math.max(first, direct.start.inSeconds);
    } else {
      for (final block in _songBlocks(session).where((b) => b.index == index)) {
        final offset = _offset(source, block.start, block.end, reverse: true);
        if (offset != null && _contains(source, block.start - offset)) {
          seconds = math.max(first, (block.start - offset) ~/ 1000);
          break;
        }
      }
    }
  }
  if (!source.url.hasAuthority) {
    return biliVideoLink(source.bvid, page: source.page, seconds: seconds);
  }
  final params = Map.of(source.url.queryParameters)..remove('t');
  if (source.page > 1) params['p'] = '${source.page}';
  if (seconds > 0) params['t'] = '$seconds';
  return params.isEmpty && source.url.query.isEmpty
      ? source.url
      : source.url.replace(queryParameters: params);
}

class _Timeline extends ConsumerStatefulWidget {
  const _Timeline({
    super.key,
    required this.tracks,
    required this.blocks,
    required this.duration,
  });
  final List<MusicTrack> tracks;
  final List<_Block> blocks;
  final int duration;
  @override
  ConsumerState<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends ConsumerState<_Timeline> {
  _Block? selected;
  late final nodes = [for (final _ in widget.blocks) FocusNode()];

  @override
  void dispose() {
    for (final node in nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void focus(int index) {
    nodes[index].requestFocus();
    Scrollable.ensureVisible(nodes[index].context!, alignment: .5);
  }

  @override
  Widget build(BuildContext context) {
    final (current, playing) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.current?.id, h.playing)),
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final digits = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: AppTheme.tabular,
    );
    final active = widget.blocks
        .where((b) => widget.tracks[b.index].id == current)
        .toList();
    const hour = Duration.millisecondsPerHour;
    final step = widget.duration > 4 * hour ? hour : hour ~/ 2;
    return AppCard(
      child: Column(
        spacing: 12,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final width = math.max(
                box.maxWidth,
                widget.duration / step * 220,
              );
              double x(int ms) => ms / widget.duration * width;
              final ends = <double>[];
              final children = <Widget>[];
              final tickHeight = MediaQuery.textScalerOf(context).scale(20) + 8;
              children.add(
                Positioned(
                  left: 0,
                  right: 0,
                  top: tickHeight,
                  child: const Divider(height: 1),
                ),
              );
              for (var ms = 0; ms == 0 || x(ms) < width - 72; ms += step) {
                children.add(
                  Positioned(
                    left: x(ms),
                    top: 0,
                    child: Text(_clock(ms), style: digits),
                  ),
                );
                children.add(
                  Positioned(
                    left: x(ms),
                    top: tickHeight,
                    bottom: 0,
                    child: VerticalDivider(
                      width: 1,
                      color: colors.outlineVariant,
                    ),
                  ),
                );
              }
              children.add(
                Positioned(
                  right: 0,
                  top: 0,
                  child: Text(_clock(widget.duration), style: digits),
                ),
              );
              for (final (i, b) in widget.blocks.indexed) {
                final track = widget.tracks[b.index];
                final start = x(b.start);
                final end = x(b.end);
                const hitWidth = 64.0;
                final left = math
                    .min(start, (start + end - hitWidth) / 2)
                    .clamp(0.0, width - hitWidth);
                final right = math.max(end, left + hitWidth);
                var lane = ends.indexWhere((v) => v <= left);
                if (lane < 0) {
                  lane = ends.length;
                  ends.add(right);
                } else {
                  ends[lane] = right;
                }
                final highlighted = selected == b;
                final isCurrent = track.id == current;
                void select() => setState(() => selected = b);
                children.add(
                  Positioned(
                    left: left,
                    width: right - left,
                    top: tickHeight + lane * 48,
                    height: 48,
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(
                          LogicalKeyboardKey.arrowLeft,
                        ): () =>
                            focus(math.max(0, i - 1)),
                        const SingleActivator(
                          LogicalKeyboardKey.arrowRight,
                        ): () =>
                            focus(math.min(nodes.length - 1, i + 1)),
                        const SingleActivator(LogicalKeyboardKey.home): () =>
                            focus(0),
                        const SingleActivator(LogicalKeyboardKey.end): () =>
                            focus(nodes.length - 1),
                      },
                      child: AppPressable(
                        focusNode: nodes[i],
                        onFocusChange: (v) {
                          if (v) select();
                        },
                        onTap: select,
                        semanticLabel:
                            '${track.title}，${_clock(b.start)} 至 ${_clock(b.end)}，${track.singers}',
                        selected: highlighted,
                        shape: AppShape.small,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              shape: AppShape.small,
                              color: highlighted
                                  ? colors.primary
                                  : isCurrent
                                  ? colors.primaryContainer
                                  : colors.surfaceContainerHigh,
                            ),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: highlighted
                                        ? colors.onPrimary
                                        : isCurrent
                                        ? colors.onPrimaryContainer
                                        : colors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }
              if (active.isNotEmpty) {
                children.add(
                  ValueListenableBuilder<Duration>(
                    valueListenable: ref
                        .read(musicAudioHandlerProvider)
                        .positionListenable,
                    builder: (context, position, _) {
                      var ms = position.inMilliseconds;
                      var at = active.last.end;
                      for (final b in active) {
                        if (ms < b.end - b.start) {
                          at = b.start + ms;
                          break;
                        }
                        ms -= b.end - b.start;
                      }
                      return Positioned(
                        left: math.min(width - 2, x(at)),
                        top: tickHeight,
                        bottom: 0,
                        width: 2,
                        child: const IgnorePointer(
                          child: ColoredBox(color: AppTheme.brand),
                        ),
                      );
                    },
                  ),
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: tickHeight + math.max(1, ends.length) * 48,
                  child: Stack(children: children),
                ),
              );
            },
          ),
          if (selected case final b?)
            Builder(
              builder: (context) {
                final track = widget.tracks[b.index];
                final pause = playing && current == track.id;
                return Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(track.title, style: theme.textTheme.titleSmall),
                          Text(
                            [
                              '${_clock(b.start)} 至 ${_clock(b.end)}',
                              if (track.singers.isNotEmpty) track.singers,
                            ].join(' · '),
                            style: digits,
                          ),
                        ],
                      ),
                    ),
                    if (musicTrackPlayable(ref, track))
                      AppButton.withIcon(
                        tonal: true,
                        onPressed: () => playMusicList(
                          ref,
                          widget.tracks,
                          b.index,
                          fromReplay: true,
                        ),
                        icon: Icon(pause ? AppIcons.pause : AppIcons.play),
                        label: Text(pause ? '暂停' : '播放'),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
