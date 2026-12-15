import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../account/application/main_account_providers.dart';
import '../../library/application/library_providers.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import 'music_browse_views.dart';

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
    final entries = [
      (
        AppIcons.favoriteOn,
        '我的收藏',
        kept.hasError
            ? '读取失败'
            : kept.valueOrNull == null
            ? '正在读取'
            : '${kept.requireValue.length} 首',
        '嘉然',
        '/music/favorites',
      ),
      // Recent plays are an account's; until they are read from it, only a
      // guest is shown the way to them.
      if (!signedIn) (AppIcons.history, '最近播放', '登录后记录', '乃琳', '/music/recent'),
      (
        AppIcons.downloaded,
        '已下载',
        downloads.loaded ? '${downloads.items.length} 首' : '正在读取',
        '贝拉',
        '/music/downloads',
      ),
    ];
    return MusicSectionScroll(
      section: MusicSection.playlists,
      header: header,
      onRefresh: () async => ref.invalidate(musicCatalogPlaylistsProvider),
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
            child: _EntryCards(entries: entries),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: const MusicCatalogSliver(),
        ),
      ],
    );
  }
}

/// The listener's own places as cards: a tinted badge, the name and how
/// many. Side by side while they fit, one under another when they do not.
class _EntryCards extends StatelessWidget {
  const _EntryCards({required this.entries});

  /// Icon, name, detail, badge tone, route.
  final List<(IconData, String, String, String, String)> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    Widget tile((IconData, String, String, String, String) entry) {
      final (icon, name, detail, tone, path) = entry;
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppPressable(
          onTap: () => context.push(path),
          radius: AppTokens.cardRadius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                ToneBadge(icon: icon, member: tone, size: 36),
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
