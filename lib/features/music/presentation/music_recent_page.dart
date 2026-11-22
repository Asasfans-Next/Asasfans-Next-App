import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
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
      final recentStore = ref.read(musicRecentProvider);
      final toast = captureAppToast(context);
      final confirmed = await showAppConfirm(
        context,
        title: '清空最近播放？',
        message: '只清除这台设备上的记录，收藏和下载不受影响。',
        confirmLabel: '清空',
        destructive: true,
      );
      if (!confirmed) return;
      try {
        await recentStore.clear();
      } on Object {
        toast('最近播放清空失败');
      }
    }

    Future<void> removeOne(MusicTrack track) async {
      final recentStore = ref.read(musicRecentProvider);
      final toast = captureAppToast(context);
      try {
        await recentStore.remove(track.id);
      } on Object {
        toast('最近播放移出失败');
      }
    }

    Widget content(BuildContext context) {
      if (!recent.loaded) {
        return SingleChildScrollView(
          padding: pageInsets(context, top: 8),
          child: const AppLoading.list(),
        );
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
                      icon: AppIcons.history,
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
                                onPressed: clear,
                                icon: const Icon(AppIcons.clearAll),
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
                  itemBuilder: (context, index) {
                    final playIndex = plays[index];
                    final track = tracks[playIndex];
                    return musicSongDivided(
                      index,
                      AppSwipeActions(
                        key: ValueKey(track.id),
                        actions: [
                          AppSwipeAction(
                            label: '移出',
                            icon: AppIcons.delete,
                            destructive: true,
                            onTrigger: () => unawaited(removeOne(track)),
                          ),
                        ],
                        child: MusicSongTile(
                          track: track,
                          selected: track.id == currentId,
                          onPlay: () => play(start: playIndex),
                        ),
                      ),
                      count: plays.length,
                    );
                  },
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
