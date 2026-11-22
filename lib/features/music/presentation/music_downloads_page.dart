import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/music_providers.dart';
import '../../../shared/widgets/member_tone.dart';
import 'music_widgets.dart';

/// Songs saved on this device, newest first, playable without a network.
class MusicDownloadsPage extends ConsumerWidget {
  const MusicDownloadsPage({super.key});

  // A no-break space, so the figure and its unit keep to one line.
  static String _size(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)}\u00a0GB'
      : '${(bytes / (1 << 20)).toStringAsFixed(bytes >= 100 << 20 ? 0 : 1)}\u00a0MB';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(musicDownloadsProvider);
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final theme = Theme.of(context);
    final items = downloads.items;
    final tracks = [for (final item in items) item.track];
    void play({int start = 0, bool? shuffle}) => unawaited(
      ref
          .read(musicAudioHandlerProvider)
          .playTracks(tracks, start: start, shuffle: shuffle),
    );
    Future<void> deleteAll() async {
      final toast = captureAppToast(context);
      final confirmed = await showAppConfirm(
        context,
        title: '删除全部 ${items.length} 首下载？',
        message: '释放 ${_size(downloads.bytes)}，之后播放这些歌需要联网。',
        confirmLabel: '删除',
        destructive: true,
      );
      if (!confirmed) return;
      final failure = await downloads.deleteAll();
      if (failure != null) {
        toast(failure);
      }
    }

    // Built under the Scaffold, so the insets include the page bar.
    Widget content(BuildContext context) {
      final Widget body;
      if (!downloads.loaded) {
        body = SingleChildScrollView(
          padding: pageInsets(context, top: 8),
          child: const AppLoading.list(),
        );
      } else if (downloads.failed || items.isEmpty) {
        body = Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              downloads.failed ? '无法读取本机已下载的歌' : '还没有下载的歌',
              style: theme.textTheme.titleMedium,
            ),
          ),
        );
      } else {
        final insets = pageInsets(context, top: 8);
        body = CustomScrollView(
          slivers: [
            SliverPadding(
              padding: insets.copyWith(bottom: 12),
              sliver: SliverToBoxAdapter(
                child: AppCard(
                  child: Row(
                    children: [
                      const ToneBadge(
                        icon: AppIcons.downloaded,
                        member: '贝拉',
                        size: 56,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${items.length} 首 · ${_size(downloads.bytes)}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AppButton.withIcon(
                                  primary: true,
                                  onPressed: () => play(shuffle: false),
                                  icon: const Icon(AppIcons.play),
                                  label: const Text('播放全部'),
                                ),
                                AppButton.withIcon(
                                  tonal: true,
                                  onPressed: () => play(shuffle: true),
                                  icon: const Icon(AppIcons.shuffle),
                                  label: const Text('随机播放'),
                                ),
                                AppButton.withIcon(
                                  tonal: true,
                                  onPressed: () => unawaited(deleteAll()),
                                  icon: const Icon(AppIcons.clearAll),
                                  label: const Text('全部删除'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                insets.left,
                0,
                insets.right,
                insets.bottom,
              ),
              sliver: DecoratedSliver(
                decoration: AppCard.decorationOf(context, lift: false),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final track = items[index].track;
                    return musicSongDivided(
                      index,
                      AppSwipeActions(
                        key: ValueKey(track.id),
                        actions: [
                          AppSwipeAction(
                            label: '删除下载',
                            icon: AppIcons.delete,
                            destructive: true,
                            onTrigger: () => unawaited(
                              deleteMusicDownload(context, downloads, track),
                            ),
                          ),
                        ],
                        child: MusicSongTile(
                          track: track,
                          selected: track.id == currentId,
                          onPlay: () => play(start: index),
                        ),
                      ),
                      count: items.length,
                    );
                  },
                ),
              ),
            ),
          ],
        );
      }
      return body;
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('已下载')),
      body: Builder(builder: content),
    );
  }
}
