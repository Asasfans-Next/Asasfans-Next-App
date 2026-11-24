import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/calendar_time.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../handoff/application/handoff_providers.dart';
import '../application/library_pager.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';
import '../domain/library_page.dart';
import 'content_actions.dart';
import 'library_common.dart';
import 'library_paged_list.dart';
import 'saved_content_page.dart';

class CollectionsPage extends ConsumerWidget {
  const CollectionsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageContext = context;
    final folders = ref.watch(libraryFoldersProvider);
    final repository = ref.read(libraryRepositoryProvider);
    final showToast = captureAppToast(context);

    Future<void> rename(CollectionFolder folder) async {
      if (!pageContext.mounted) return;
      final name = await requestLibraryName(
        pageContext,
        initial: folder.name,
        title: '重命名',
      );
      if (name != null) {
        await libraryWrite(
          showToast,
          () => repository.renameFolder(folder.id, name),
        );
      }
    }

    Future<void> delete(CollectionFolder folder) async {
      if (!pageContext.mounted) return;
      final confirmed = await confirmLibraryAction(
        pageContext,
        '删除「${folder.name}」？',
        body: '仅移除此收藏夹，不影响其他收藏夹、稍后看与历史记录。',
        confirmLabel: '删除',
        destructive: true,
      );
      if (confirmed) {
        await libraryWrite(showToast, () => repository.deleteFolder(folder.id));
      }
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('收藏夹'),
        actions: [
          AppButton.withIcon(
            tonal: true,
            tooltip: '新建收藏夹',
            icon: const Icon(AppIcons.newFolder),
            label: const Text('新建'),
            onPressed: () async {
              final name = await requestLibraryName(context);
              if (name != null) {
                await libraryWrite(
                  showToast,
                  () => repository.createFolder(name),
                );
              }
            },
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryPagedList(
          state: folders,
          pager: ref.read(libraryFoldersProvider.notifier),
          empty: '还没有收藏夹',
          emptyHint: '在作品或视频上长按就能收藏',
          dividerIndent: 52,
          itemBuilder: (context, folder) {
            final menu = [
              if (!folder.isDefault) ...[
                AppMenuItem(
                  icon: AppIcons.edit,
                  label: '重命名',
                  onSelected: () => unawaited(rename(folder)),
                ),
                AppMenuItem(
                  icon: AppIcons.delete,
                  label: '删除收藏夹',
                  destructive: true,
                  onSelected: () => unawaited(delete(folder)),
                ),
              ],
            ];
            return LibraryRowActions(
              key: ValueKey(folder.id),
              menu: menu,
              child: AppRow(
                leading: const Icon(AppIcons.saved),
                title: Text(folder.name),
                subtitle: Text('${folder.count} 项'),
                onTap: () => context.push('/mine/saved/${folder.id}'),
                showChevron: folder.isDefault,
                trailing: folder.isDefault
                    ? null
                    : AppMenu(tooltip: '管理收藏夹', items: menu),
              ),
            );
          },
        ),
      ),
    );
  }
}

class CollectionPage extends ConsumerWidget {
  const CollectionPage({required this.folderId, super.key});
  final String folderId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = libraryRecordsProvider(LibraryQuery.collection(folderId));
    final records = ref.watch(provider);
    final folderState = ref.watch(collectionFolderProvider(folderId));
    final folder = folderState.valueOrNull;
    if (folderState.hasValue && !folderState.isLoading && folder == null) {
      return const Scaffold(
        appBar: AppPageBar(title: Text('收藏夹')),
        body: AppEmpty(icon: AppIcons.saved, title: '收藏夹不存在'),
      );
    }
    final name = folder?.name ?? '收藏夹';
    final repository = ref.read(libraryRepositoryProvider);
    final showToast = captureAppToast(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(title: Text(name)),
      body: LibraryBody(
        child: LibraryRecordList(
          state: records,
          pager: ref.read(provider.notifier),
          empty: '收藏夹里还没有内容',
          removeLabel: '移出收藏夹',
          onRemove: (entry) => libraryWrite(
            showToast,
            () => repository.setCollected(entry.item, folderId, false),
            done: '已移出收藏夹',
            undo: () => repository.setCollected(entry.item, folderId, true),
          ),
        ),
      ),
    );
  }
}

class WatchLaterPage extends ConsumerStatefulWidget {
  const WatchLaterPage({super.key});
  @override
  ConsumerState<WatchLaterPage> createState() => _WatchLaterPageState();
}

class _WatchLaterPageState extends ConsumerState<WatchLaterPage> {
  bool _pendingOnly = true;
  @override
  Widget build(BuildContext context) {
    final provider = libraryRecordsProvider(
      LibraryQuery.later(pendingOnly: _pendingOnly),
    );
    final records = ref.watch(provider);
    final repository = ref.read(libraryRepositoryProvider);
    final showToast = captureAppToast(context);
    // Done items sort last, so the loaded page may not show any yet.
    final done = ref.watch(
      libraryCountsProvider.select((counts) => counts.valueOrNull?.laterDone),
    );
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('稍后看'),
        actions: [
          if (!_pendingOnly && (done ?? 0) > 0)
            AppButton.icon(
              tooltip: '清除已处理',
              icon: const Icon(AppIcons.clearHandled),
              onPressed: () async {
                if (await confirmLibraryAction(
                  context,
                  '清除已处理的内容？',
                  body: '只移出标为已处理的稍后看，不影响收藏和历史记录。',
                  confirmLabel: '清除',
                  destructive: true,
                )) {
                  await libraryWrite(showToast, repository.clearLaterDone);
                }
              },
            ),
        ],
      ),
      body: LibraryBody(
        child: LibraryRecordList(
          header: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Wrap(
              spacing: 8,
              children: [
                AppChoice(
                  label: const Text('待处理'),
                  selected: _pendingOnly,
                  onSelected: (_) => setState(() => _pendingOnly = true),
                ),
                AppChoice(
                  label: const Text('全部'),
                  selected: !_pendingOnly,
                  onSelected: (_) => setState(() => _pendingOnly = false),
                ),
              ],
            ),
          ),
          state: records,
          pager: ref.read(provider.notifier),
          empty: _pendingOnly ? '没有待处理的内容' : '稍后看里还没有内容',
          emptyHint: _pendingOnly ? null : '在作品或视频上长按，打开稍后看',
          removeLabel: '移出稍后看',
          onRemove: (entry) => libraryWrite(
            showToast,
            () => repository.setLater(entry.item, false),
            done: '已移出稍后看',
            undo: () async {
              await repository.setLater(entry.item, true);
              if (entry.done) {
                await repository.setLaterDone(entry.item.identity, true);
              }
            },
          ),
          onDone: (entry) => libraryWrite(
            showToast,
            () => repository.setLaterDone(entry.item.identity, !entry.done),
            done: entry.done ? '已恢复待处理' : '已标为已处理',
            undo: () =>
                repository.setLaterDone(entry.item.identity, entry.done),
          ),
        ),
      ),
    );
  }
}

class LibraryHistoryPage extends ConsumerStatefulWidget {
  const LibraryHistoryPage({super.key});
  @override
  ConsumerState<LibraryHistoryPage> createState() => _LibraryHistoryPageState();
}

class _LibraryHistoryPageState extends ConsumerState<LibraryHistoryPage> {
  HistoryAction? _filter;
  @override
  Widget build(BuildContext context) {
    final provider = libraryRecordsProvider(
      LibraryQuery.history(action: _filter),
    );
    final repository = ref.read(libraryRepositoryProvider);
    final records = ref.watch(provider);
    final showToast = captureAppToast(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('历史记录'),
        actions: [
          AppButton.icon(
            tooltip: '清空当前历史',
            icon: const Icon(AppIcons.clearAll),
            onPressed: records.items.isEmpty || records.loading
                ? null
                : () async {
                    final action = _filter;
                    // Read now: the page may be gone once the clear is.
                    final handoff = ref.read(handoffCoordinatorProvider);
                    final confirmed = await confirmLibraryAction(
                      context,
                      '清空${action == null ? '全部' : historyLabel(action)}记录？',
                      body: '不会删除收藏、稍后看或播放进度。',
                      confirmLabel: '清空',
                      destructive: true,
                    );
                    if (confirmed &&
                        await libraryWrite(
                          showToast,
                          () => repository.clearHistory(action: action),
                        )) {
                      // 继续挑选 is browsing history too; clearing it goes.
                      handoff.forgetBrowsing();
                    }
                  },
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryRecordList(
          header: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                for (final action in [null, ...HistoryAction.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AppChoice(
                      label: Text(action == null ? '全部' : historyLabel(action)),
                      selected: _filter == action,
                      onSelected: (_) => setState(() => _filter = action),
                    ),
                  ),
              ],
            ),
          ),
          state: records,
          pager: ref.read(provider.notifier),
          today: ref.watch(localDateProvider),
          empty: '暂无记录',
          emptyHint: '打开过的作品、去 B 站看过的内容会记在这里，只存在这台设备上',
          removeLabel: '删除这条记录',
          swipeLabel: '删除',
          // No undo: recording the visit again would say it happened now.
          onRemove: (entry) => libraryWrite(
            showToast,
            () => repository.removeHistory(entry.item.identity, entry.action!),
          ),
        ),
      ),
    );
  }
}

String _clock(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

String historyLabel(HistoryAction action) => switch (action) {
  HistoryAction.detail => '浏览详情',
  HistoryAction.external => '外部打开',
  HistoryAction.playback => '观看',
};

class LibraryRecordList extends StatelessWidget {
  const LibraryRecordList({
    required this.state,
    required this.pager,
    required this.empty,
    required this.removeLabel,
    required this.onRemove,
    this.swipeLabel = '移出',
    this.onDone,
    this.header,
    this.emptyHint,
    this.today,
    super.key,
  });
  final Widget? header;

  /// When given, the list is headed by day and each row says only its time.
  final DateTime? today;
  final LibraryListState<LibraryRecord> state;
  final LibraryPager<LibraryRecord> pager;
  final String empty;
  final String? emptyHint;
  final String removeLabel;

  /// [removeLabel] as short as a swipe's button needs it.
  final String swipeLabel;
  final void Function(LibraryRecord) onRemove;
  final void Function(LibraryRecord)? onDone;
  @override
  Widget build(BuildContext context) {
    final listContext = context;
    return LibraryPagedList(
      state: state,
      pager: pager,
      empty: empty,
      emptyHint: emptyHint,
      header: header,
      dividerIndent: LibraryRecordTile.textIndent(context),
      sectionOf: switch (today) {
        final today? => (LibraryRecord entry) => CalendarTime.dayHeading(
          entry.at,
          today,
        ),
        null => null,
      },
      itemBuilder: (context, entry) {
        final onDone = this.onDone;
        final doneIcon = entry.done ? AppIcons.watchLater : AppIcons.check;
        final doneLabel = entry.done ? '恢复待处理' : '标为已处理';
        final menu = [
          AppMenuItem(
            icon: AppIcons.saveItem,
            label: '收藏与稍后看',
            onSelected: () {
              if (listContext.mounted) {
                unawaited(showContentActions(listContext, entry.item));
              }
            },
          ),
          if (onDone != null)
            AppMenuItem(
              icon: doneIcon,
              label: doneLabel,
              onSelected: () => onDone(entry),
            ),
          AppMenuItem(
            icon: AppIcons.delete,
            label: removeLabel,
            destructive: true,
            onSelected: () => onRemove(entry),
          ),
        ];
        return LibraryRowActions(
          key: ValueKey((entry.item.identity, entry.action)),
          menu: menu,
          swipe: [
            if (onDone != null)
              AppSwipeAction(
                label: doneLabel,
                icon: doneIcon,
                onTrigger: () => onDone(entry),
              ),
            AppSwipeAction(
              label: swipeLabel,
              icon: AppIcons.delete,
              destructive: true,
              onTrigger: () => onRemove(entry),
            ),
          ],
          child: LibraryRecordTile(
            entry: entry,
            detail: today == null ? null : _clock(entry.at.toLocal()),
            trailing: AppMenu(tooltip: '管理内容', items: menu),
          ),
        );
      },
    );
  }
}

/// One saved item: its picture, title, author and when; a tap opens the
/// saved copy. [detail] stands in for the date line's own facts. Without a
/// [trailing] button of its own, a long press and a right click still offer
/// what can be done with the work.
class LibraryRecordTile extends StatelessWidget {
  const LibraryRecordTile({
    required this.entry,
    this.trailing,
    this.detail,
    this.keyword,
    super.key,
  });
  final LibraryRecord entry;
  final Widget? trailing;
  final String? detail;

  /// What a search found this by, marked in the title.
  final String? keyword;

  /// Large text in a narrow window: the words get the room, and a picture
  /// keeps a small square.
  static bool _tight(BuildContext context) =>
      MediaQuery.sizeOf(context).width <
      MediaQuery.textScalerOf(context).scale(240);

  static double _pictureWidth(BuildContext context) =>
      _tight(context) ? 40 : 68;

  /// Where the words start, for the hairline between two rows.
  static double textIndent(BuildContext context) =>
      AppTokens.rowInset.left +
      _pictureWidth(context) +
      AppTokens.rowLeadingGap;

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final image = item.images.firstOrNull;
    final date = entry.at.toLocal();
    final width = _pictureWidth(context);
    return AppRow(
      leadingWidth: width,
      leading: SizedBox(
        width: width,
        height: _tight(context) ? 40 : 48,
        child: image == null
            ? Icon(
                item.kind == LibraryMediaKind.video
                    ? AppIcons.video
                    : AppIcons.article,
              )
            : AppShape.clip(
                AppTokens.smallRadius,
                Image.network(
                  image.toString(),
                  fit: BoxFit.cover,
                  cacheWidth: 200,
                  errorBuilder: (_, _, _) => const Icon(AppIcons.imageError),
                ),
              ),
      ),
      title: Text.rich(
        keywordMarks(
          item.title,
          keyword,
          TextStyle(color: Theme.of(context).colorScheme.primary),
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          if (item.authorName.isNotEmpty) item.authorName,
          if (entry.action != null) historyLabel(entry.action!),
          if (entry.done) '已处理',
          detail ?? '${date.year}-${date.month}-${date.day} ${_clock(date)}',
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => pushRootPage<void>(context, SavedContentPage(item: item)),
      onLongPress: trailing == null
          ? () => unawaited(showContentActions(context, item))
          : null,
      onSecondaryTapAt: trailing == null
          ? (position) =>
                unawaited(showContentActions(context, item, position: position))
          : null,
      trailing: trailing,
    );
  }
}

class SubscriptionsPage extends ConsumerWidget {
  const SubscriptionsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscriptions = ref.watch(localSubscriptionsProvider);
    final repository = ref.read(libraryRepositoryProvider);
    final links = ref.read(externalLinkServiceProvider);
    final showToast = captureAppToast(context);

    Future<void> open(LocalSubscription creator) async {
      if (!await links.open(creator.sourceUrl)) showToast('无法打开链接');
    }

    Future<void> unsubscribe(LocalSubscription creator) => libraryWrite(
      showToast,
      () => repository.unsubscribe(creator.mid),
      done: '已取消订阅',
      undo: () => repository.subscribe(creator),
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('本地订阅'),
        actions: [
          AppButton.withIcon(
            tonal: true,
            tooltip: '添加 UP',
            icon: const Icon(AppIcons.subscribe),
            label: const Text('添加'),
            onPressed: () async {
              final creator = await showAppDialog<LocalSubscription>(
                context,
                builder: (_) => const _SubscriptionDialog(),
              );
              if (creator != null) {
                await libraryWrite(
                  showToast,
                  () => repository.subscribe(creator),
                );
              }
            },
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryPagedList(
          state: subscriptions,
          pager: ref.read(localSubscriptionsProvider.notifier),
          empty: '还没有订阅',
          dividerIndent: 68,
          itemBuilder: (context, creator) {
            final menu = [
              AppMenuItem(
                icon: AppIcons.externalLink,
                label: '打开 UP 主页',
                onSelected: () => unawaited(open(creator)),
              ),
              AppMenuItem(
                icon: AppIcons.unsubscribe,
                label: '取消订阅',
                destructive: true,
                onSelected: () => unawaited(unsubscribe(creator)),
              ),
            ];
            return LibraryRowActions(
              key: ValueKey(creator.mid),
              menu: menu,
              swipe: [
                AppSwipeAction(
                  label: '取消订阅',
                  icon: AppIcons.unsubscribe,
                  destructive: true,
                  onTrigger: () => unawaited(unsubscribe(creator)),
                ),
              ],
              child: AppRow(
                leadingWidth: 40,
                leading: CircleAvatar(
                  foregroundImage: creator.avatar == null
                      ? null
                      : ResizeImage(
                          NetworkImage(creator.avatar.toString()),
                          width: 120,
                        ),
                  onForegroundImageError: creator.avatar == null
                      ? null
                      : (_, _) {},
                  child: const Icon(AppIcons.user),
                ),
                title: Text(
                  creator.name.isEmpty ? 'UP ${creator.mid}' : creator.name,
                ),
                subtitle: Text('UID ${creator.mid}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppButton.icon(
                      tooltip: '在 B 站打开 UP 主页',
                      icon: const Icon(AppIcons.externalLink),
                      onPressed: () => unawaited(open(creator)),
                    ),
                    AppMenu(tooltip: '管理订阅', items: menu),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SubscriptionDialog extends StatefulWidget {
  const _SubscriptionDialog();
  @override
  State<_SubscriptionDialog> createState() => _SubscriptionDialogState();
}

class _SubscriptionDialogState extends State<_SubscriptionDialog> {
  final _mid = TextEditingController();
  final _name = TextEditingController();
  @override
  void dispose() {
    _mid.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: const Text('添加 UP'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _mid,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 20,
            decoration: const InputDecoration(labelText: 'Bilibili UID'),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _name,
            maxLength: 64,
            decoration: const InputDecoration(labelText: '名称（可选）'),
          ),
        ],
      ),
    ),
    actions: [
      AppButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      AppButton(
        primary: true,
        onPressed: LocalSubscription.validMid(_mid.text.trim())
            ? () => Navigator.pop(
                context,
                LocalSubscription(
                  mid: _mid.text.trim(),
                  name: _name.text.trim(),
                ),
              )
            : null,
        child: const Text('订阅'),
      ),
    ],
  );
}
