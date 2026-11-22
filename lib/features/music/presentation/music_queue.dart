import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../application/music_audio_handler.dart';
import 'music_player_surfaces.dart';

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
          child: AppPressable(
            onTap: () => handler.skipToQueueItem(index),
            radius: AppTokens.controlRadius,
            pressScale: 0.985,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: MusicNowPlaying(
                      track: handler.tracks[index],
                      cover: 40,
                    ),
                  ),
                  AppButton.icon(
                    tooltip: '移出队列',
                    onPressed: () => handler.removeTrack(index),
                    icon: const Icon(AppIcons.close, size: 18),
                  ),
                  ReorderableDragStartListener(
                    index: at,
                    child: Tooltip(
                      message: '拖动调整顺序',
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          AppIcons.dragHandle,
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
