import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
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
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('删除全部 ${items.length} 首下载？'),
          content: Text('释放 ${_size(downloads.bytes)}，之后播放这些歌需要联网。'),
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
      final failure = await downloads.deleteAll();
      if (failure != null && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
    }

    // Built under the Scaffold, so the insets include the page bar.
    Widget content(BuildContext context) {
      final Widget body;
      if (!downloads.loaded) {
        body = const Center(child: CircularProgressIndicator());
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
                        icon: Icons.download_done_rounded,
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
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('播放全部'),
                                ),
                                AppButton.withIcon(
                                  tonal: true,
                                  onPressed: () => play(shuffle: true),
                                  icon: const Icon(Icons.shuffle_rounded),
                                  label: const Text('随机播放'),
                                ),
                                AppButton.withIcon(
                                  tonal: true,
                                  onPressed: () => unawaited(deleteAll()),
                                  icon: const Icon(Icons.delete_sweep_rounded),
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
                  itemBuilder: (context, index) => musicSongDivided(
                    index,
                    MusicSongTile(
                      track: items[index].track,
                      selected: items[index].track.id == currentId,
                      onPlay: () => play(start: index),
                    ),
                  ),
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
