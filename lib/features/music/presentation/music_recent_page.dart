import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../application/music_providers.dart';
import '../../../shared/widgets/member_tone.dart';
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
              primary: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('清空'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await ref.read(musicRecentProvider).clear();
      } on Object {
        messenger?.showSnackBar(const SnackBar(content: Text('最近播放清空失败')));
      }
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
      String dayOf(DateTime at) => CalendarTime.dayHeading(at, today);

      // Each day's plays in a card of their own, under the day.
      final days = <(String, List<int>)>[];
      for (final (index, play) in recent.plays.indexed) {
        final day = dayOf(play.playedAt);
        if (days.isEmpty || days.last.$1 != day) days.add((day, []));
        days.last.$2.add(index);
      }
      final insets = pageInsets(context, top: 8);
      final side = EdgeInsets.symmetric(horizontal: insets.left);
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: insets.copyWith(bottom: 0),
            sliver: SliverToBoxAdapter(
              child: AppCard(
                child: Row(
                  children: [
                    const ToneBadge(
                      icon: Icons.history_rounded,
                      member: '乃琳',
                      size: 56,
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
                                onPressed: clear,
                                icon: const Icon(Icons.delete_sweep_rounded),
                                label: const Text('清空'),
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
          for (final (day, plays) in days) ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(insets.left, 24, insets.right, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  day,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: side,
              sliver: DecoratedSliver(
                decoration: AppCard.decorationOf(context, lift: false),
                sliver: SliverList.builder(
                  itemCount: plays.length,
                  itemBuilder: (context, index) => musicSongDivided(
                    index,
                    MusicSongTile(
                      track: tracks[plays[index]],
                      selected: tracks[plays[index]].id == currentId,
                      onPlay: () => play(start: plays[index]),
                    ),
                  ),
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(child: SizedBox(height: insets.bottom)),
        ],
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('最近播放')),
      body: Builder(builder: content),
    );
  }
}
