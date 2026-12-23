import '../../music/presentation/music_play_settings.dart';
import '../../music/presentation/music_widgets.dart';
import 'dart:io' show Platform;

import '../../../shared/theme/app_icons.dart';

import 'package:flutter/material.dart';

import '../../tools/presentation/tools_sheet.dart';
import '../../calendar/presentation/calendar_reminder_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/config/app_version.dart';
import '../../release/application/release_providers.dart';
import '../../release/presentation/release_check.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/media_cover.dart';
import '../../../shared/widgets/slant.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/library_models.dart';
import '../../library/domain/library_page.dart';
import '../../library/presentation/saved_content_page.dart';
import '../../handoff/presentation/return_entry_tile.dart';
import '../../preferences/presentation/image_cache_row.dart';
import '../../preferences/presentation/preferences_controls.dart';
import '../../account/application/account_providers.dart';
import '../../account/presentation/local_login_cleanup_tile.dart';
import '../../account/presentation/main_account_tile.dart';
import '../../operations/application/operations_controller.dart';

/// My own content on this device first: the library entries, what I looked
/// at recently, then management and settings. The dynamic_asoul account
/// leads, under the title.
class MinePage extends ConsumerWidget {
  const MinePage({super.key});

  static const _library = [
    ('收藏', 'saved', AppIcons.saved),
    ('稍后看', 'later', AppIcons.watchLater),
    ('历史记录', 'history', AppIcons.history),
    ('继续观看', 'continue', AppIcons.continueWatching),
    ('时间书签', 'bookmarks', AppIcons.bookmark),
    ('应用内更新', 'updates', AppIcons.updates),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasLocalLogin = ref.watch(
      accountControllerProvider.select((account) => account.hasLocalLogin),
    );
    List<Widget> links(List<(String, String, IconData)> entries) => [
      for (final entry in entries)
        _Link(
          label: entry.$1,
          icon: entry.$3,
          onTap: () => context.go('/mine/${entry.$2}'),
        ),
    ];
    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar.root(
        title: const Text('我的'),
        actions: [
          const AppBarIconSlot(child: ThemeToggleButton()),
          AppButton.icon(
            tooltip: '反馈与帮助',
            onPressed: () => context.go('/mine/support'),
            icon: const Icon(AppIcons.feedback),
          ),
          AppButton.icon(
            tooltip: '设置',
            onPressed: () => context.go('/mine/settings'),
            icon: const Icon(AppIcons.settings),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = AppTokens.gutter(constraints.maxWidth);
          // The page starts where every page starts, and every block on it
          // shares one right edge, at most [_contentWidth]: the library, the
          // recent row, and the two groups, side by side once both fit.
          final width = constraints.maxWidth - gutter * 2;
          final paired = width >= _groupWidth * 1.4 + _columnGap;
          final manage = AppSection(
            header: '管理',
            dividerIndent: _Link.textStart,
            expandCard: paired,
            children: links(const [
              ('订阅管理', 'subscriptions', AppIcons.subscribe),
              ('关注日程', 'calendar-follows', AppIcons.calendarFollows),
              ('内容规则', 'rules', AppIcons.rules),
              ('备份与恢复', 'backup', AppIcons.backup),
              ('设置', 'settings', AppIcons.preferences),
            ]),
          );
          final app = AppSection(
            header: '应用',
            dividerIndent: _Link.textStart,
            expandCard: paired,
            children: [
              // Only Android has the floating ball; elsewhere the row would be
              // an empty slot between dividers.
              if (Platform.isAndroid) const ReturnEntryTile(),
              _Link(
                label: '反馈与帮助',
                icon: AppIcons.feedback,
                onTap: () => context.go('/mine/support'),
              ),
              // A text way into the tools, beside the floating button.
              _Link(
                label: '工具与相关站点',
                icon: AppIcons.tools,
                onTap: () => showToolsSheet(context),
              ),
              const _ReleaseLink(),
              const _AnnouncementLink(),
              // Who made it, whom it thanks, and the licences, on one page.
              _Link(
                label: '关于',
                icon: AppIcons.info,
                onTap: () => context.go('/mine/about'),
              ),
            ],
          );
          Widget bounded(double max, Widget child) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: max),
              child: child,
            ),
          );
          return ListView(
            padding: pageInsets(
              context,
              horizontal: gutter,
              top: -AppPageBar.rowExtent,
            ),
            children: [
              const RootHeading(
                title: '我的',
                inBar: true,
                fadeOutOnScroll: true,
              ),
              const SizedBox(height: 8),
              bounded(_contentWidth, const MainAccountCard()),
              // Only while an earlier build's sign-in is still here.
              if (hasLocalLogin) ...[
                const SizedBox(height: AppTokens.sectionGap),
                bounded(
                  _contentWidth,
                  const AppSection(
                    header: '账号',
                    children: [LocalLoginCleanupTile()],
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.sectionGap - 8),
              bounded(
                _contentWidth,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeading(title: '我的内容'),
                    const SizedBox(height: 4),
                    Consumer(
                      builder: (context, ref, _) {
                        final counts = ref
                            .watch(libraryCountsProvider)
                            .valueOrNull;
                        return _LibraryGrid(
                          entries: _library,
                          details: {
                            if (counts != null) ...{
                              'saved': counts.kept > 0
                                  ? '${counts.kept} 项'
                                  : '还没有收藏',
                              'later': counts.later > 0
                                  ? '待处理 ${counts.later}'
                                  : '没有待看的',
                            },
                          },
                          onOpen: (path) => context.go('/mine/$path'),
                        );
                      },
                    ),
                  ],
                ),
              ),
              bounded(_contentWidth, const _RecentSection()),
              const SizedBox(height: AppTokens.sectionGap),
              if (paired)
                bounded(
                  _contentWidth,
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: manage),
                        // The tiles' gap, so the two groups stand under
                        // 收藏 and 稍后看 edge for edge.
                        const SizedBox(width: _columnGap),
                        Expanded(child: app),
                      ],
                    ),
                  ),
                )
              else ...[
                bounded(_contentWidth, manage),
                const SizedBox(height: AppTokens.sectionGap),
                bounded(_contentWidth, app),
              ],
            ],
          );
        },
      ),
    );
  }

  /// The gap between side-by-side tiles and groups, one for the page.
  static const _columnGap = 10.0;
  static const _groupWidth = 531.0;
  static const _contentWidth = _groupWidth * 2 + _columnGap;
}

/// The library as tiles: each a place of my own, reached in one tap. The
/// first two (收藏, 稍后看) are what people come back for, so they lead at a
/// larger size, with the latest thing kept there let into their end; the rest
/// follow as compact rows. Labels may take two lines, and large text gets
/// fewer columns, so a name is never cut to a stub.
class _LibraryGrid extends StatelessWidget {
  const _LibraryGrid({
    required this.entries,
    required this.onOpen,
    this.details = const {},
  });
  final List<(String, String, IconData)> entries;
  final ValueChanged<String> onOpen;

  /// What a lead tile holds, under its name, by path.
  final Map<String, String> details;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tile((String, String, IconData) entry) {
      final (label, path, icon) = entry;
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppPressable(
          radius: AppTokens.cardRadius,
          onTap: () => onOpen(path),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                children: [
                  Icon(icon, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: AppTokens.rowLeadingGap),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        const gap = MinePage._columnGap;
        final lead = entries.take(2).toList();
        final rest = entries.skip(2).toList();
        final fits = (constraints.maxWidth / (150 * scale.clamp(1.0, 2.5)))
            .floor();
        final columns = switch (fits) {
          >= 4 => 4,
          >= 2 => 2,
          _ => 1,
        };
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        // Beside its words, as long as they are not set large.
        final picture = scale > 1.3
            ? 0.0
            : ((constraints.maxWidth - gap) / 2 * .52).clamp(0.0, 190.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, entry) in lead.indexed) ...[
                    if (index > 0) const SizedBox(width: gap),
                    Expanded(
                      child: _LeadTile(
                        label: entry.$1,
                        icon: entry.$3,
                        detail: details[entry.$2],
                        query: entry.$2 == 'later'
                            ? const LibraryQuery.later()
                            : const LibraryQuery.collection('default'),
                        pictureWidth: picture,
                        onTap: () => onOpen(entry.$2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: gap),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final entry in rest)
                  SizedBox(width: width, child: tile(entry)),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// One of the two lead tiles: its name and how much it holds, and the latest
/// thing in it with a picture.
class _LeadTile extends ConsumerWidget {
  const _LeadTile({
    required this.label,
    required this.icon,
    required this.query,
    required this.pictureWidth,
    required this.onTap,
    this.detail,
  });
  final String label;
  final IconData icon;
  final String? detail;
  final LibraryQuery query;

  /// None leaves the picture out.
  final double pictureWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final image = pictureWidth == 0
        ? null
        : ref.watch(
            libraryRecordsProvider(query).select(
              (state) => state.items
                  .map((record) => record.item.images.firstOrNull)
                  .nonNulls
                  .firstOrNull,
            ),
          );
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        radius: AppTokens.cardRadius,
        onTap: onTap,
        child: AppShape.clip(
          AppTokens.cardRadius,
          Stack(
            children: [
              if (image != null)
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: 0,
                  width: pictureWidth,
                  child: ExcludeSemantics(
                    child: ClipPath(
                      clipper: const SlantClipper(),
                      child: Image(
                        image: MediaImagePolicy.preview(
                          image,
                          logicalWidth: pictureWidth,
                          devicePixelRatio: MediaQuery.devicePixelRatioOf(
                            context,
                          ),
                        ),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  16,
                  16,
                  image == null ? 12 : pictureWidth,
                  14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Icon(icon),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    // Kept while empty, so the pair stand level.
                    Text(
                      detail ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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
}

/// What I looked at last, to pick it up again. Only the first page of the
/// history is read; the section is absent while there is none.
class _RecentSection extends ConsumerWidget {
  const _RecentSection();
  static const _recentWidth = 112.0;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(
      libraryRecordsProvider(const LibraryQuery.history()),
    );
    final recent = records.items.take(8).toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppTokens.sectionGap - 8),
        SectionHeading(
          title: '最近浏览',
          action: '全部',
          onAction: () => context.go('/mine/history'),
        ),
        SizedBox(
          // A square cover plus two caption lines at the current text size.
          height:
              _recentWidth +
              6 +
              (MediaQuery.textScalerOf(context).scale(12) * 1.35).ceil() * 2 +
              4,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = recent[index].item;
              final image = item.images.firstOrNull;
              return SizedBox(
                width: _recentWidth,
                child: AppPressable(
                  radius: AppTokens.smallRadius,
                  onTap: () =>
                      pushRootPage<void>(context, SavedContentPage(item: item)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppShape.clip(
                        AppTokens.smallRadius,
                        image == null
                            ? AspectRatio(
                                aspectRatio: 1,
                                child: ColoredBox(
                                  color: theme.colorScheme.surfaceContainerHigh,
                                  // The title shows below; the box says what
                                  // kind of thing it was, or a line of its body.
                                  child: item.body.isEmpty
                                      ? Icon(
                                          item.kind == LibraryMediaKind.video
                                              ? AppIcons.video
                                              : AppIcons.article,
                                          color: theme.colorScheme.outline,
                                        )
                                      : Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text(
                                            item.body,
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ),
                                ),
                              )
                            : MediaCover(image: image, aspectRatio: 1),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 检查更新, with what the last check found beside it.
class _ReleaseLink extends ConsumerWidget {
  const _ReleaseLink();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final check = ref.watch(releaseCheckProvider);
    final newer = check?.valueOrNull;
    return _Link(
      label: '检查更新',
      icon: AppIcons.appUpdate,
      detail: switch (check) {
        AsyncLoading() => '正在检查…',
        AsyncData(value: final release?) => '新版本 ${release.version}',
        _ => appVersion,
      },
      highlight: newer != null,
      onTap: check is AsyncLoading ? null : () => checkForUpdates(context, ref),
    );
  }
}

class _AnnouncementLink extends ConsumerWidget {
  const _AnnouncementLink();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(operationsProvider);
    final unread = ref.read(operationsProvider.notifier).unread;
    return _Link(
      label: '公告',
      icon: AppIcons.announcement,
      detail: unread == 0 ? null : '$unread 条未读',
      highlight: unread > 0,
      onTap: () => context.go('/mine/announcements'),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({
    required this.label,
    required this.icon,
    required this.onTap,
    this.trailing = AppIcons.disclosure,
    this.detail,
    this.highlight = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  final IconData trailing;

  /// A short value before the chevron, in the accent with the icon when
  /// [highlight].
  final String? detail;
  final bool highlight;

  /// Where a row's label starts, and so where the hairline above it does.
  static const textStart = 16.0 + 24 + AppTokens.rowLeadingGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppRow(
      leading: Icon(icon, color: highlight ? theme.colorScheme.primary : null),
      title: Text(label),
      value: detail == null
          ? null
          : Text(
              detail!,
              style: highlight
                  ? TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
      showChevron: trailing == AppIcons.disclosure,
      trailing: trailing == AppIcons.disclosure
          ? null
          : Icon(trailing, size: 17),
      onTap: onTap,
    );
  }
}

/// The app's settings, moved off the Mine root: appearance, glass and the
/// home modules. Same controls, same stored values.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  /// Where a row's title starts: 16 in, a 24 icon and a 12 gap.
  static const _textStart = 16.0 + 24 + AppTokens.rowLeadingGap;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: const AppPageBar(title: Text('设置')),
    body: Builder(
      // Inside the body, so MediaQuery carries the page bar height.
      builder: (context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: pageInsets(context, top: 4),
            children: [
              const PreferencesControls(),
              const SizedBox(height: AppTokens.sectionGap),
              AppSection(
                header: '电台',
                dividerIndent: _textStart,
                children: [
                  const Padding(
                    // The level ends where the switch below it does.
                    padding: EdgeInsets.fromLTRB(16, 16, 12, 0),
                    child: MusicVolumeControl(),
                  ),
                  ...musicPlaySettingRows(),
                ],
              ),
              const MusicLyricSections(),
              const SizedBox(height: AppTokens.sectionGap),
              const AppSection(
                header: '日历',
                children: [CalendarReminderSettings()],
              ),
              const SizedBox(height: AppTokens.sectionGap),
              AppSection(
                header: '其他',
                dividerIndent: _textStart,
                children: [
                  const ImageCacheRow(),
                  AppRow(
                    leading: const Icon(AppIcons.info),
                    title: const Text('免责声明'),
                    showChevron: true,
                    onTap: () => context.go('/mine/settings/disclaimer'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The app itself: its name and version, the author's links, the projects
/// it grew from, and the licences.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open(String url) async {
      final toast = captureAppToast(context);
      final opened = await ref
          .read(externalLinkServiceProvider)
          .open(Uri.parse(url));
      if (!opened) {
        toast('无法打开 $url');
      }
    }

    List<Widget> rows(List<(String, String, IconData)> entries) => [
      for (final entry in entries)
        _Link(
          label: entry.$1,
          icon: entry.$3,
          trailing: AppIcons.externalLink,
          onTap: () => open(entry.$2),
        ),
    ];

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('关于')),
      body: Builder(
        // Inside the body, so MediaQuery carries the page bar height.
        builder: (context) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: pageInsets(context, top: 4),
              children: [
                const _AppIdentity(),
                const SizedBox(height: AppTokens.sectionGap),
                AppSection(
                  header: '作者 · LEN5010',
                  dividerIndent: _Link.textStart,
                  children: rows(const [
                    (
                      'GitHub 主页',
                      'https://github.com/LEN5010',
                      AppIcons.developer,
                    ),
                    (
                      '哔哩哔哩主页',
                      'https://space.bilibili.com/107261543',
                      AppIcons.bilibiliChannel,
                    ),
                    (
                      '项目仓库',
                      'https://github.com/Asasfans-Next/Asasfans-Next-App',
                      AppIcons.repository,
                    ),
                  ]),
                ),
                const SizedBox(height: AppTokens.sectionGap),
                AppSection(
                  header: '致谢',
                  dividerIndent: _Link.textStart,
                  children: rows(const [
                    (
                      '原项目 A-SoulFan/as-as-fans',
                      'https://github.com/A-SoulFan/as-as-fans',
                      AppIcons.legacyProject,
                    ),
                    (
                      'jiarandiana0307 维护的 Fork（2025）',
                      'https://github.com/jiarandiana0307/as-as-fans',
                      AppIcons.forkRepo,
                    ),
                    ('枝江站', 'https://asoul.love/', AppIcons.favoriteOn),
                    (
                      'ASOUL 录音棚',
                      'https://studio.asoul.us.kg/',
                      AppIcons.vocalStudio,
                    ),
                  ]),
                ),
                const SizedBox(height: AppTokens.sectionGap),
                AppSection(
                  header: '许可',
                  dividerIndent: _Link.textStart,
                  children: [
                    _Link(
                      label: '开源许可',
                      icon: AppIcons.licenses,
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'Asasfans Next',
                        applicationVersion: appVersion,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.sectionGap),
                AppSection(
                  header: '支持',
                  dividerIndent: _Link.textStart,
                  children: [
                    _Link(
                      label: '赞助支持',
                      icon: AppIcons.favoriteOn,
                      detail: 'len5010.me/sponsor',
                      trailing: AppIcons.externalLink,
                      onTap: () => open('https://len5010.me/sponsor/'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's mark, name and version, at the head of 关于.
class _AppIdentity extends StatelessWidget {
  const _AppIdentity();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Row(
        children: [
          AppShape.clip(
            AppTokens.controlRadius,
            Image.asset('assets/brand/asasfans.png', width: 56, height: 56),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Asasfans Next', style: theme.textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  '版本 $appVersion',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
