import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../application/music_providers.dart';
import 'music_widgets.dart';

/// Songs that began to play on this device, newest first, each once.
class MusicRecentPage extends ConsumerWidget {
  const MusicRecentPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(musicRecentProvider);
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final theme = Theme.of(context);
    final tracks = [for (final play in recent.plays) play.track];
    void play({int start = 0, bool? shuffle}) => unawaited(
      ref
          .read(musicAudioHandlerProvider)
          .playTracks(tracks, start: start, shuffle: shuffle),
    );
    Future<void> clear() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('清空最近播放？'),
          content: const Text('只清除这台设备上的记录，收藏和下载不受影响。'),
          actions: [
            AppButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            AppButton(
              selected: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('清空'),
            ),
          ],
        ),
      );
      if (confirmed == true) ref.read(musicRecentProvider).clear();
    }

    Widget content(BuildContext context) {
      if (!recent.loaded) {
        return const Center(child: CircularProgressIndicator());
      }
      if (tracks.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text('还没有播放过的歌', style: theme.textTheme.titleMedium),
          ),
        );
      }
      // The day each run of plays was on, over it.
      final today = ref.watch(localDateProvider);
      String dayOf(DateTime at) {
        final day = CalendarTime.dayOf(at);
        return switch (today.difference(day).inDays) {
          0 => '今天',
          1 => '昨天',
          _ when day.year == today.year => '${day.month}月${day.day}日',
          _ => '${day.year}年${day.month}月${day.day}日',
        };
      }

      final rows = <Object>[];
      for (final (index, play) in recent.plays.indexed) {
        final day = dayOf(play.playedAt);
        if (index == 0 || dayOf(recent.plays[index - 1].playedAt) != day) {
          rows.add(day);
        }
        rows.add(index);
      }
      return ListView.separated(
        padding: pageInsets(context, top: 8),
        itemCount: rows.length + 1,
        separatorBuilder: (_, index) => SizedBox(height: index == 0 ? 12 : 8),
        itemBuilder: (context, index) {
          if (index > 0 && rows[index - 1] is String) {
            final day = rows[index - 1] as String;
            return Padding(
              padding: EdgeInsets.only(top: index == 1 ? 0 : 8),
              child: Text(
                day,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
            );
          }
          if (index == 0) {
            return AppCard(
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.dianaPink.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const SizedBox.square(
                      dimension: 64,
                      child: Icon(
                        Icons.history_rounded,
                        size: 32,
                        color: AppTheme.dianaPink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${tracks.length} 首',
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
                              selected: true,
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
                              onPressed: clear,
                              icon: const Icon(Icons.delete_sweep_outlined),
                              label: const Text('清空'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final at = rows[index - 1] as int;
          final track = tracks[at];
          return MusicSongTile(
            track: track,
            selected: track.id == currentId,
            onPlay: () => play(start: at),
          );
        },
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('最近播放')),
      body: Builder(builder: content),
    );
  }
}
