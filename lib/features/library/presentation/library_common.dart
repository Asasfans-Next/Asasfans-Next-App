import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';

import '../../../core/storage/storage_failure.dart';
import '../../handoff/application/handoff_providers.dart';
import '../../handoff/domain/return_context.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';

String libraryError(Object error) =>
    error is StorageFailure ? error.message : '本地资料暂时无法读写，请重试';

/// Runs one write, saying why when it is refused.
Future<bool> libraryAction(
  BuildContext context,
  Future<void> Function() action,
) => libraryWrite(captureAppToast(context), action);

/// [libraryAction] for a callback that may outlive what it was built in, such
/// as a menu's: it takes a toast captured while that was built. Once stored,
/// [done] says so and [undo] offers a way back.
Future<bool> libraryWrite(
  AppToastCallback showToast,
  Future<void> Function() action, {
  String? done,
  Future<void> Function()? undo,
}) async {
  try {
    await action();
  } catch (error) {
    showToast(libraryError(error));
    return false;
  }
  if (done != null) showLibraryDone(showToast, done, undo: undo);
  return true;
}

/// Says what was stored and, when it can be taken back, offers to.
void showLibraryDone(
  AppToastCallback showToast,
  String message, {
  Future<void> Function()? undo,
}) => showToast(
  message,
  actionLabel: undo == null ? null : '撤销',
  onAction: undo == null
      ? null
      : () async {
          try {
            await undo();
            showToast('已撤销');
          } catch (error) {
            showToast(libraryError(error));
          }
        },
);

/// Hands one item to its external source and records the attempt.
///
/// Every entry point goes through here, so the behaviour of "open this
/// elsewhere" is the same from a card, a detail page, a folder or the schedule.
/// Pass [returnTo] to also register a return session; without it this is an
/// ordinary outbound link that does not claim a restore.
Future<void> openContentSource(
  BuildContext context,
  WidgetRef ref,
  ContentSnapshot item, {
  Uri? url,
  ReturnTarget? returnTo,
  String? channel,
  Map<String, Object?>? query,
  ReturnAnchor? anchor,
}) async {
  final showToast = captureAppToast(context);
  final repository = ref.read(libraryRepositoryProvider);
  final result = await ref
      .read(handoffCoordinatorProvider)
      .open(
        url: url ?? item.sourceUrl,
        target: returnTo ?? ReturnTarget.today,
        channel: returnTo == ReturnTarget.contentChannel ? channel : null,
        query: query,
        anchor: anchor,
        openedContent: item.identity,
      );
  if (!result.accepted) {
    if (result.outcome != HandoffOutcome.duplicate) {
      showToast('无法打开链接');
    }
    return;
  }
  if (!result.contextSaved && returnTo != null) {
    // Say so rather than promising a restore that may not survive a cold start.
    showToast('返回位置未保存，重新打开应用可能回到频道开头');
  }
  try {
    // Only an accepted handoff is an external open. This is not playback.
    await repository.recordHistory(item, HistoryAction.external);
  } catch (_) {
    showToast('历史记录保存失败');
  }
}

Future<String?> requestLibraryName(
  BuildContext context, {
  String initial = '',
  String title = '新建收藏夹',
  int maxLength = 64,
}) => showAppDialog<String>(
  context,
  builder: (_) =>
      _LibraryNameDialog(initial: initial, title: title, maxLength: maxLength),
);

class _LibraryNameDialog extends StatefulWidget {
  const _LibraryNameDialog({
    required this.initial,
    required this.title,
    required this.maxLength,
  });
  final String initial;
  final String title;
  final int maxLength;
  @override
  State<_LibraryNameDialog> createState() => _LibraryNameDialogState();
}

class _LibraryNameDialogState extends State<_LibraryNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: widget.maxLength,
      decoration: const InputDecoration(labelText: '名称'),
      onChanged: (_) => setState(() {}),
      onSubmitted: (value) {
        if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
      },
    ),
    actions: [
      AppButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      AppButton(
        primary: true,
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('保存'),
      ),
    ],
  );
}

Future<bool> confirmLibraryAction(
  BuildContext context,
  String title, {
  String? body,
  String confirmLabel = '确认',
  bool destructive = false,
}) => showAppConfirm(
  context,
  title: title,
  message: body,
  confirmLabel: confirmLabel,
  destructive: destructive,
);

/// How tall an actions panel opens: on a phone about half the window, with
/// the rest a drag away; a wide window's panel has one height.
List<double> actionPanelDetents(BuildContext context) =>
    MediaQuery.sizeOf(context).width < AppTokens.expanded
    ? const [.56, .92]
    : const [.7];

/// A list row's own actions from every entry: a swipe, a long press and a
/// right click. The row's more button takes the same [menu].
class LibraryRowActions extends StatelessWidget {
  const LibraryRowActions({
    required this.menu,
    required this.child,
    this.swipe = const [],
    super.key,
  });
  final List<AppMenuEntry> menu;
  final List<AppSwipeAction> swipe;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open(Offset position) =>
        unawaited(showAppContextMenu(context, position: position, items: menu));
    return AppSwipeActions(
      actions: swipe,
      child: menu.isEmpty
          ? child
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              // A screen reader has the more button, and the swipe's actions
              // as its own.
              excludeFromSemantics: true,
              onLongPressStart: (details) => open(details.globalPosition),
              onSecondaryTapUp: (details) => open(details.globalPosition),
              child: child,
            ),
    );
  }
}

class LibraryAsync<T> extends StatelessWidget {
  const LibraryAsync({
    required this.value,
    required this.retry,
    required this.builder,
    super.key,
  });
  final AsyncValue<T> value;
  final VoidCallback retry;
  final Widget Function(T) builder;
  @override
  Widget build(BuildContext context) => value.when(
    // Re-read after every write; what is shown stays meanwhile.
    skipLoadingOnReload: true,
    loading: () => const AppLoading(),
    error: (error, _) => AppError(
      icon: AppIcons.warning,
      message: libraryError(error),
      onRetry: retry,
    ),
    data: builder,
  );
}

class LibraryBody extends StatelessWidget {
  const LibraryBody({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: child,
    ),
  );
}
