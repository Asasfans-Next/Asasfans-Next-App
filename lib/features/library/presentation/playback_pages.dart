import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';
import 'library_common.dart';
import 'library_paged_list.dart';
import 'saved_content_page.dart';

/// `0:42` under an hour, `1:02:03` beyond it. Never a bare millisecond count.
String formatPosition(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  final mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

/// Position, and the total only when it is actually known. An unknown duration
/// stays absent rather than being shown as a confident zero.
String describeProgress(PlaybackProgress progress) {
  final position = formatPosition(progress.position);
  if (progress.completed) return '已看完 · $position';
  return progress.durationKnown
      ? '$position / ${formatPosition(progress.duration)}'
      : position;
}

class ContinueWatchingPage extends ConsumerWidget {
  const ContinueWatchingPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackProgressProvider);
    final pager = ref.read(playbackProgressProvider.notifier);
    final repository = ref.read(libraryRepositoryProvider);
    final showToast = captureAppToast(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('继续观看'),
        actions: [
          AppButton.icon(
            tooltip: '清空播放进度',
            icon: const Icon(AppIcons.clearAll),
            onPressed: state.items.isEmpty || state.loading
                ? null
                : () async {
                    if (await confirmLibraryAction(
                      context,
                      '清空播放进度？',
                      body: '不会删除书签、收藏、稍后看或历史记录。',
                      confirmLabel: '清空',
                      destructive: true,
                    )) {
                      await libraryWrite(showToast, repository.clearProgress);
                    }
                  },
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryPagedList(
          state: state,
          pager: pager,
          empty: '还没有观看进度',
          dividerIndent: 96,
          itemBuilder: (context, entry) {
            final item = entry.item;
            final progress = entry.progress;
            final fraction = progress.fraction;
            return AppRow(
              leadingWidth: 68,
              leading: SizedBox(
                width: 68,
                height: 48,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(AppIcons.continueWatching),
                    if (fraction != null) ...[
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: fraction, minHeight: 3),
                    ],
                  ],
                ),
              ),
              title: Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  if (item.authorName.isNotEmpty) item.authorName,
                  describeProgress(progress),
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () =>
                  pushRootPage<void>(context, SavedContentPage(item: item)),
              trailing: AppButton.icon(
                tooltip: '移除这条进度',
                icon: const Icon(AppIcons.close),
                onPressed: () => libraryAction(
                  context,
                  () => repository.removeProgress(progress.part),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class BookmarksPage extends ConsumerWidget {
  const BookmarksPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageContext = context;
    final state = ref.watch(playbackBookmarksProvider);
    final pager = ref.read(playbackBookmarksProvider.notifier);
    final repository = ref.read(libraryRepositoryProvider);
    final showToast = captureAppToast(context);

    Future<void> edit(PlaybackBookmark bookmark) async {
      if (!pageContext.mounted) return;
      final edited = await showAppDialog<({String title, String note})>(
        pageContext,
        builder: (_) => _BookmarkDialog(bookmark: bookmark),
      );
      if (edited != null) {
        await libraryWrite(
          showToast,
          () => repository.updateBookmark(
            bookmark.id,
            title: edited.title,
            note: edited.note,
          ),
        );
      }
    }

    Future<void> remove(BookmarkRecord entry) {
      final bookmark = entry.bookmark;
      return libraryWrite(
        showToast,
        () => repository.removeBookmark(bookmark.id),
        done: '已删除书签',
        undo: () => repository.addBookmark(
          entry.item,
          bookmark.part.partId,
          bookmark.start,
          end: bookmark.end,
          title: bookmark.title,
          note: bookmark.note,
        ),
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(title: const Text('时间书签')),
      body: LibraryBody(
        child: LibraryPagedList(
          state: state,
          pager: pager,
          empty: '还没有书签',
          dividerIndent: 96,
          itemBuilder: (context, entry) {
            final bookmark = entry.bookmark;
            final title = bookmark.title.isEmpty
                ? formatPosition(bookmark.start)
                : bookmark.title;
            final range = bookmark.end == null
                ? formatPosition(bookmark.start)
                : '${formatPosition(bookmark.start)} – ${formatPosition(bookmark.end!)}';
            final menu = [
              AppMenuItem(
                icon: AppIcons.edit,
                label: '编辑',
                onSelected: () => unawaited(edit(bookmark)),
              ),
              AppMenuItem(
                icon: AppIcons.delete,
                label: '删除书签',
                destructive: true,
                onSelected: () => unawaited(remove(entry)),
              ),
            ];
            return LibraryRowActions(
              key: ValueKey(bookmark.id),
              menu: menu,
              swipe: [
                AppSwipeAction(
                  label: '删除',
                  icon: AppIcons.delete,
                  destructive: true,
                  onTrigger: () => unawaited(remove(entry)),
                ),
              ],
              child: AppRow(
                leadingWidth: 68,
                leading: const SizedBox(
                  width: 68,
                  height: 48,
                  child: Icon(AppIcons.bookmark),
                ),
                title: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    range,
                    entry.item.title,
                    if (bookmark.note.isNotEmpty) bookmark.note,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => pushRootPage<void>(
                  context,
                  SavedContentPage(item: entry.item),
                ),
                trailing: AppMenu(tooltip: '管理书签', items: menu),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Edits only the text. The time belongs to the player, which is the only place
/// that knows a valid position for this part.
class _BookmarkDialog extends StatefulWidget {
  const _BookmarkDialog({required this.bookmark});
  final PlaybackBookmark bookmark;
  @override
  State<_BookmarkDialog> createState() => _BookmarkDialogState();
}

class _BookmarkDialogState extends State<_BookmarkDialog> {
  late final _title = TextEditingController(text: widget.bookmark.title);
  late final _note = TextEditingController(text: widget.bookmark.note);
  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(formatPosition(widget.bookmark.start)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(labelText: '标题'),
        ),
        TextField(
          controller: _note,
          maxLength: 2000,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '备注'),
        ),
      ],
    ),
    actions: [
      AppButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      AppButton(
        primary: true,
        onPressed: () =>
            Navigator.pop(context, (title: _title.text, note: _note.text)),
        child: const Text('保存'),
      ),
    ],
  );
}
