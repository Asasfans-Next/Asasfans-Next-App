import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../account/application/main_account_providers.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../application/music_recent.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_cover.dart';
import 'music_detail_views.dart';
import 'music_song_tile.dart';

/// One song heard, under every id the account kept it by: a renumbered
/// song may be kept under its old id and its new one.
typedef _Played = ({MusicTrack track, int at, Set<String> ids});

/// The account's plays as the radio's current songs, newest first. Removed
/// and unknown songs are left out.
final _played = FutureProvider.autoDispose<List<_Played>?>((ref) async {
  final items = ref.watch(
    musicRecentProvider.select((recent) => recent?.items),
  );
  if (items == null) return null;
  final lookup = ref.watch(musicLookupProvider);
  final songs = await Future.wait([
    for (final item in items) lookup.current(item.id),
  ]);
  final rows = <String, _Played>{};
  for (final (index, item) in items.indexed) {
    final song = songs[index];
    if (song == null) continue;
    if (rows[song.id] case final row?) {
      row.ids.add(item.id);
    } else {
      rows[song.id] = (track: song.track, at: item.at, ids: {item.id});
    }
  }
  return rows.values.toList();
});

/// 今天, 昨天 and 更早 by the day in Beijing, empty ones left out.
List<(String, List<_Played>)> _byDay(List<_Played> rows) {
  DateTime day(DateTime time) {
    final beijing = time.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(beijing.year, beijing.month, beijing.day);
  }

  final today = day(DateTime.now());
  final yesterday = today.subtract(const Duration(days: 1));
  final groups = [
    ('今天', <_Played>[]),
    ('昨天', <_Played>[]),
    ('更早', <_Played>[]),
  ];
  for (final row in rows) {
    final played = day(DateTime.fromMillisecondsSinceEpoch(row.at));
    groups[played == today
            ? 0
            : played == yesterday
            ? 1
            : 2]
        .$2
        .add(row);
  }
  return [
    for (final group in groups)
      if (group.$2.isNotEmpty) group,
  ];
}

class MusicRecentPage extends ConsumerStatefulWidget {
  const MusicRecentPage({super.key});

  @override
  ConsumerState<MusicRecentPage> createState() => _MusicRecentPageState();
}

class _MusicRecentPageState extends ConsumerState<MusicRecentPage> {
  var _saving = false;

  @override
  void initState() {
    super.initState();
    // Read again on every visit; what was read before stays meanwhile.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(musicRecentProvider)?.load());
    });
  }

  Future<void> _save(Future<void> Function() action, String failed) async {
    final toast = captureAppToast(context);
    setState(() => _saving = true);
    try {
      await action();
    } on Object catch (_) {
      toast(failed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear(MusicRecent recent) async {
    final confirmed = await showAppConfirm(
      context,
      title: '清空最近播放？',
      message: '这个账号在所有设备上的最近播放都会删除，不能恢复。',
      confirmLabel: '清空',
      destructive: true,
    );
    // Another account by now has another store; this one is closed.
    if (!confirmed || ref.read(musicRecentProvider) != recent) return;
    await _save(recent.clear, '清空失败，请重试');
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(musicRecentProvider);
    final signedIn = ref.watch(
      mainAccountControllerProvider.select((state) => state.session != null),
    );
    final items = recent?.items;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('最近播放'),
        actions: [
          if (recent != null && (items?.isNotEmpty ?? false))
            AppMenu(
              tooltip: '最近播放操作',
              items: [
                AppMenuItem(
                  icon: AppIcons.delete,
                  label: '清空最近播放',
                  destructive: true,
                  enabled: !_saving,
                  onSelected: () => unawaited(_clear(recent)),
                ),
              ],
            ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (!signedIn) {
            return AppEmpty(
              icon: AppIcons.history,
              title: '登录后查看最近播放',
              detail: '每首听满 10 秒就会记到账号里，换设备也能看到。',
              actionLabel: '登录',
              onAction: () => context.push('/mine/account'),
            );
          }
          if (recent == null) {
            return AppEmpty(
              icon: AppIcons.history,
              title: '绑定邮箱后查看最近播放',
              actionLabel: '绑定邮箱',
              onAction: () => context.push('/mine/account'),
            );
          }
          if (items == null) {
            return recent.status == MusicRecentStatus.error
                ? AppError(message: '最近播放读取失败', onRetry: recent.load)
                : const AppLoading();
          }
          return _RecentList(
            recent: recent,
            saving: _saving,
            onHistory: (enabled) =>
                _save(() => recent.setHistoryEnabled(enabled), '设置保存失败，请重试'),
            onForget: (ids) => _save(() => recent.forget(ids), '删除失败，请重试'),
          );
        },
      ),
    );
  }
}

class _RecentList extends ConsumerWidget {
  const _RecentList({
    required this.recent,
    required this.saving,
    required this.onHistory,
    required this.onForget,
  });
  final MusicRecent recent;
  final bool saving;
  final ValueChanged<bool> onHistory;
  final ValueChanged<Set<String>> onForget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(_played);
    final rows = state.valueOrNull ?? const <_Played>[];
    final tracks = [for (final row in rows) row.track];
    final history = AppSection(
      margin: EdgeInsets.zero,
      footer: recent.historyEnabled
          ? null
          : const Text('记录已关闭：之后播放的演唱不会加进来，已有的记录保留。'),
      children: [
        AppRow(
          leading: const Icon(AppIcons.history),
          title: const Text('记录最近播放'),
          onTap: saving ? null : () => onHistory(!recent.historyEnabled),
          trailing: AppSwitch(
            label: '记录最近播放',
            value: recent.historyEnabled,
            onChanged: saving ? null : onHistory,
          ),
        ),
      ],
    );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: pageInsets(context, top: 8),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      musicHeading(
                        context,
                        (size) => MusicCover.fromTrack(
                          tracks.firstOrNull,
                          size: size,
                        ),
                        '最近播放',
                        [if (state.hasValue) '${rows.length} 首'],
                      ),
                      MusicPlayActions(
                        allowAdd: false,
                        tracks: state.hasValue ? tracks : [],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                sliver: SliverToBoxAdapter(child: history),
              ),
              ...state.when(
                skipLoadingOnReload: true,
                loading: () => [
                  const SliverToBoxAdapter(child: AppLoading.list()),
                ],
                error: (_, _) => [
                  SliverToBoxAdapter(
                    child: AppError(
                      message: '曲目信息读取失败',
                      onRetry: () => ref.invalidate(_played),
                    ),
                  ),
                ],
                data: (_) => rows.isEmpty
                    ? [
                        SliverToBoxAdapter(
                          child: AppEmpty(
                            title: '还没有最近播放',
                            detail: recent.historyEnabled
                                ? '每首听满 10 秒就会出现在这里。'
                                : null,
                            actionLabel: '浏览曲库',
                            onAction: () => openMusicSection(
                              context,
                              ref,
                              MusicSection.songs,
                              songs: musicSongQuery,
                            ),
                          ),
                        ),
                      ]
                    : [
                        for (final (label, group) in _byDay(rows))
                          _Day(
                            label: label,
                            rows: group,
                            tracks: tracks,
                            onForget: onForget,
                          ),
                      ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.label,
    required this.rows,
    required this.tracks,
    required this.onForget,
  });
  final String label;
  final List<_Played> rows;

  /// Every song on the page, in order: a tap plays on through them all.
  final List<MusicTrack> tracks;
  final ValueChanged<Set<String>> onForget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          sliver: SliverToBoxAdapter(
            child: Row(
              spacing: 8,
              children: [
                Text(label, style: theme.textTheme.titleMedium),
                Text(
                  '${rows.length} 首',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        DecoratedSliver(
          decoration: AppCard.decorationOf(context, lift: false),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return musicSongDivided(
                index,
                Consumer(
                  builder: (context, ref, _) => MusicSongTile(
                    track: row.track,
                    selected: ref.watch(
                      musicAudioHandlerProvider.select(
                        (h) => h.current?.id == row.track.id,
                      ),
                    ),
                    onPlay: () =>
                        playMusicList(ref, tracks, tracks.indexOf(row.track)),
                    menu: [
                      AppMenuItem(
                        icon: AppIcons.close,
                        label: '从最近播放中删除',
                        onSelected: () => onForget(row.ids),
                      ),
                    ],
                  ),
                ),
                count: rows.length,
              );
            },
          ),
        ),
      ],
    );
  }
}
