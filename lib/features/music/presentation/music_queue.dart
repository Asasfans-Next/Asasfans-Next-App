import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_list.dart';
import '../application/music_audio_handler.dart';
import 'music_cover.dart';

class MusicQueue extends StatefulWidget {
  const MusicQueue({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  State<MusicQueue> createState() => _MusicQueueState();
}

class _MusicQueueState extends State<MusicQueue> {
  final _scroll = ScrollController();

  /// What the list scrolls past below its last row.
  double get _foot => MediaQuery.paddingOf(context).bottom + 8;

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
          (position.maxScrollExtent + position.viewportDimension - _foot) /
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
    final handle = AppTokens.touch(context) ? 48.0 : 40.0;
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
      padding: EdgeInsets.fromLTRB(8, 0, 8, _foot),
      buildDefaultDragHandles: false,
      itemCount: order.length,
      onReorderStart: (_) => unawaited(AppHaptics.medium(context)),
      onReorderItem: handler.moveInQueue,
      proxyDecorator: (child, _, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) => Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppTokens.controlRadius),
          elevation: 6 * animation.value,
          child: child,
        ),
      ),
      itemBuilder: (context, at) {
        final index = order[at];
        final track = handler.tracks[index];
        final subtitle = [
          if (track.singers.isNotEmpty) track.singers,
          if (track.dateLabel.isNotEmpty) track.dateLabel,
        ].join(' · ');
        void remove() => unawaited(handler.removeTrack(index));
        // Rounds the chosen row's fill and the swiped row's tray alike.
        return Material(
          key: keys[index],
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(AppTokens.controlRadius),
          clipBehavior: Clip.antiAlias,
          child: AppSwipeActions(
            actions: [
              AppSwipeAction(
                label: '移出队列',
                icon: AppIcons.close,
                destructive: true,
                onTrigger: remove,
              ),
            ],
            child: AppRow(
              onTap: () => unawaited(handler.skipToQueueItem(index)),
              selected: index == handler.index,
              contentPadding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
              leading: MusicCover(
                members: track.members,
                cover: track.cover,
                frame: track.frame,
                size: 40,
                radius: AppTokens.smallRadius,
              ),
              leadingWidth: 40,
              title: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: subtitle.isEmpty
                  ? null
                  : Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton.icon(
                    tooltip: '移出队列',
                    onPressed: remove,
                    icon: const Icon(AppIcons.close, size: 18),
                  ),
                  ReorderableDragStartListener(
                    index: at,
                    child: Tooltip(
                      message: '拖动调整顺序',
                      child: SizedBox.square(
                        dimension: handle,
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
