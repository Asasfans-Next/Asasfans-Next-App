import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/music_audio_handler.dart';
import '../domain/music_track.dart';
import 'music_personal_playlists.dart';
import 'music_cover.dart';

/// The queue as the web radio shows it: 正在播放, then 接下来 (the songs
/// after it, dragged into order by their handles), then 本队列已播放 (the
/// songs played in this queue, latest first) once there are any.
class MusicQueue extends StatelessWidget {
  const MusicQueue({super.key, required this.handler});
  final MusicAudioHandler handler;

  @override
  Widget build(BuildContext context) {
    final tracks = handler.tracks;
    final at = handler.index;
    final current = at >= 0 && at < tracks.length ? tracks[at] : null;
    final next = at + 1;
    final played = handler.played;
    final colors = Theme.of(context).colorScheme;
    final handle = AppTokens.touch(context) ? 48.0 : 40.0;
    final foot = MediaQuery.paddingOf(context).bottom + 8;

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(color: colors.onSurfaceVariant),
      ),
    );

    // Rounds the chosen row's fill and the swiped row's tray alike.
    Widget row(MusicTrack track, int index, {bool reorderable = false}) {
      final subtitle = [
        if (track.singers.isNotEmpty) track.singers,
        if (track.dateLabel.isNotEmpty) track.dateLabel,
      ].join(' · ');
      void remove() => unawaited(handler.removeTrack(index));
      return Material(
        key: ValueKey(track.id),
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppTokens.controlRadius),
        clipBehavior: Clip.antiAlias,
        child: AppSwipeActions(
          actions: [
            AppSwipeAction(
              label: '从队列移除',
              icon: AppIcons.close,
              destructive: true,
              onTrigger: remove,
            ),
          ],
          // Alt+↑ / Alt+↓ on a focused upcoming song moves it, as the web
          // radio's queue does, for those without a pointer to drag with.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) {
              final up = switch (event.logicalKey) {
                LogicalKeyboardKey.arrowUp => true,
                LogicalKeyboardKey.arrowDown => false,
                _ => null,
              };
              if (!reorderable ||
                  up == null ||
                  event is KeyUpEvent ||
                  !HardwareKeyboard.instance.isAltPressed) {
                return KeyEventResult.ignored;
              }
              final to = up ? index - 1 : index + 1;
              if (to >= next && to < tracks.length) {
                handler.moveInQueue(index, to);
              }
              return KeyEventResult.handled;
            },
            child: AppRow(
              onTap: () => unawaited(handler.skipToQueueItem(index)),
              selected: index == at,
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
                    tooltip: '从队列移除',
                    onPressed: remove,
                    icon: const Icon(AppIcons.close, size: 18),
                  ),
                  if (reorderable)
                    ReorderableDragStartListener(
                      index: index - next,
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
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, foot),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (current != null) ...[
                SliverToBoxAdapter(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      heading('正在播放'),
                      AppButton.withIcon(
                        icon: const Icon(AppIcons.enqueue),
                        label: const Text('存为歌单'),
                        onPressed: () => addToMusicPlaylist(
                          context,
                          tracks.skip(at).map((v) => v.id),
                          scope: '正在播放和接下来',
                        ),
                      ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(child: row(current, at)),
              ],
              SliverToBoxAdapter(child: heading('接下来')),
              if (next >= tracks.length)
                const SliverToBoxAdapter(
                  child: AppEmpty(title: '队列里暂时没有其他歌曲', compact: true),
                )
              else
                // Each song is dragged by its handle, so a tap still plays
                // it and the list still scrolls under a finger.
                SliverReorderableList(
                  itemCount: tracks.length - next,
                  onReorderStart: (_) => unawaited(AppHaptics.medium(context)),
                  onReorderItem: (from, to) =>
                      handler.moveInQueue(next + from, next + to),
                  proxyDecorator: (child, _, animation) => AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (context, child) => Material(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(
                        AppTokens.controlRadius,
                      ),
                      elevation: 6 * animation.value,
                      child: child,
                    ),
                  ),
                  itemBuilder: (context, index) => row(
                    tracks[next + index],
                    next + index,
                    reorderable: true,
                  ),
                ),
              if (played.isNotEmpty) ...[
                SliverToBoxAdapter(child: heading('本队列已播放')),
                SliverList.list(
                  children: [
                    for (final track in played)
                      row(track, tracks.indexOf(track)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
