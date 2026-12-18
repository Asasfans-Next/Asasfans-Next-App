import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../account/application/main_account_providers.dart';
import '../../library/application/library_providers.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../application/music_recent.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_cover.dart';
import '../application/personal_playlists.dart';
import 'music_personal_playlists.dart';

final _latestFavorite = FutureProvider.autoDispose((ref) async {
  final repository = ref.watch(libraryRepositoryProvider);
  final ids = await ref.watch(musicFavoriteIdsProvider.future);
  if (ids.isEmpty) return null;
  return (await repository.musicFavorites(limit: 1)).firstOrNull;
});

/// 歌单: the places songs are kept for the listener, then the radio's
/// playlists.
class MusicPlaylistsView extends ConsumerWidget {
  const MusicPlaylistsView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kept = ref.watch(musicFavoriteIdsProvider);
    final downloads = ref.watch(musicDownloadsProvider);
    final signedIn = ref.watch(
      mainAccountControllerProvider.select((state) => state.session != null),
    );
    final recent = ref.watch(musicRecentProvider);
    final recentItems = recent?.items;
    final favorite = ref.watch(_latestFavorite).valueOrNull;
    final recentId = recentItems?.firstOrNull?.id;
    final entries = [
      (
        favorite == null
            ? const ToneBadge(icon: AppIcons.favoriteOn, member: '嘉然', size: 36)
            : MusicCover.fromTrack(favorite, size: 44),
        '我的收藏',
        kept.hasError
            ? '读取失败'
            : kept.valueOrNull == null
            ? '正在读取'
            : '${kept.requireValue.length} 首',
        '/music/favorites',
      ),
      (
        recentId == null
            ? const ToneBadge(icon: AppIcons.history, member: '乃琳', size: 36)
            : MusicCover(trackId: recentId, members: const [], size: 44),
        '最近播放',
        !signedIn
            ? '登录后记录'
            : recent == null
            ? '绑定邮箱后记录'
            : recentItems != null
            ? '${recentItems.length} 首'
            : recent.status == MusicRecentStatus.error
            ? '读取失败'
            : '正在读取',
        '/music/recent',
      ),
      (
        const ToneBadge(icon: AppIcons.downloaded, member: '贝拉', size: 36),
        '已下载',
        downloads.failed
            ? '读取失败'
            : downloads.loaded
            ? '${downloads.items.length} 首'
            : '正在读取',
        '/music/downloads',
      ),
    ];
    final search = ref.watch(musicPlaylistSearchProvider);
    final category = ref.watch(musicPlaylistCategoryProvider);
    return MusicSectionScroll(
      resetKey: (search, category),
      section: MusicSection.playlists,
      header: header,
      onRefresh: () async {
        ref.invalidate(playlistShelfProvider);
        ref.invalidate(musicCatalogPlaylistsProvider);
      },
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
            child: Column(
              spacing: 16,
              children: [
                _EntryCards(entries: entries),
                PersonalPlaylistShelf(search: search),
                MusicSearchField(
                  value: search,
                  hintText: '搜索歌单',
                  onChanged: (value) =>
                      ref.read(musicPlaylistSearchProvider.notifier).state =
                          value,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: _CatalogSliver(search: search, category: category),
        ),
      ],
    );
  }
}

/// The listener's own places as cards: cover, the name and how
/// many. Side by side while they fit, one under another when they do not.
class _EntryCards extends StatelessWidget {
  const _EntryCards({required this.entries});

  /// Artwork, name, detail, route.
  final List<(Widget, String, String, String)> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    Widget tile((Widget, String, String, String) entry) {
      final (leading, name, detail, path) = entry;
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppPressable(
          onTap: () => context.push(path),
          radius: AppTokens.cardRadius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final abreast =
            constraints.maxWidth / entries.length >= 150 * scale + 10;
        if (!abreast && constraints.maxWidth / entries.length >= 97 * scale) {
          return Row(
            spacing: 6,
            children: [
              for (final (leading, name, detail, path) in entries)
                Expanded(
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: AppPressable(
                      radius: AppTokens.cardRadius,
                      onTap: () => context.push(path),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        child: Column(
                          spacing: 4,
                          children: [
                            SizedBox.square(
                              dimension: 44,
                              child: Center(child: leading),
                            ),
                            Text(name, style: theme.textTheme.titleSmall),
                            Text(
                              detail,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        if (!abreast) {
          return Column(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final entry in entries) tile(entry)],
          );
        }
        return IntrinsicHeight(
          child: Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in entries) Expanded(child: tile(entry)),
            ],
          ),
        );
      },
    );
  }
}

class _CatalogSliver extends ConsumerWidget {
  const _CatalogSliver({required this.search, required this.category});
  final String search;
  final String? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = musicSearchTerm(search)?.toLowerCase();
    if (term == null) return SliverToBoxAdapter(child: musicTooManyWords());
    return ref
        .watch(musicCatalogPlaylistsProvider)
        .when(
          loading: () => const SliverToBoxAdapter(child: AppLoading.cards()),
          error: (_, _) => SliverToBoxAdapter(
            child: AppError(
              message: '歌单加载失败',
              onRetry: () => ref.invalidate(musicCatalogPlaylistsProvider),
            ),
          ),
          data: (items) {
            final groups = <String, List<FmCatalogPlaylist>>{};
            for (final item in items) {
              final group = groups[item.category] ??= [];
              if ([
                item.title,
                item.description,
                item.category,
              ].any((text) => text.toLowerCase().contains(term))) {
                group.add(item);
              }
            }
            final selected = groups.containsKey(category) ? category : null;
            final visible = groups.entries.where(
              (group) =>
                  group.value.isNotEmpty &&
                  (selected == null || selected == group.key),
            );
            return SliverList.list(
              children: [
                musicToolRow(context, 0, [
                  for (final key in <String?>[null, ...groups.keys])
                    AppChoice(
                      label: Text(
                        key == null
                            ? '全部'
                            : key.isEmpty
                            ? '其他'
                            : key,
                      ),
                      selected: key == selected,
                      onSelected: (_) {
                        ref.read(musicPlaylistCategoryProvider.notifier).state =
                            key;
                        ref.read(musicPlaylistSearchProvider.notifier).state =
                            search;
                      },
                    ),
                ]),
                if (visible.isEmpty)
                  const AppEmpty(title: '没有找到歌单', detail: '试试其他歌单名称。'),
                for (final group in visible) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 10),
                    child: Text(
                      group.key.isEmpty ? '其他' : group.key,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = AppTokens.itemGap;
                      final columns =
                          ((constraints.maxWidth + gap) ~/ (144 + gap)).clamp(
                            1,
                            items.length,
                          );
                      final width =
                          (constraints.maxWidth + gap) / columns - gap;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final item in group.value)
                              SizedBox(
                                width: width.clamp(0, 200),
                                child: MusicPlaylistCard(
                                  title: item.title,
                                  detail: '${item.songCount} 首',
                                  cover: item.cover,
                                  onTap: () =>
                                      context.push(musicCatalogPath(item.id)),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            );
          },
        );
  }
}
