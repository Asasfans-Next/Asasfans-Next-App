import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../library/presentation/library_common.dart';
import '../application/content_providers.dart';
import '../domain/saved_channel.dart';

/// Saves the current query under a name and reopens it later.
///
/// The spec is captured when the user saves, so later edits to the live filters
/// do not silently rewrite a stored channel.
class SavedChannelBar extends ConsumerWidget {
  const SavedChannelBar({
    required this.feed,
    required this.currentSpec,
    required this.onOpen,
    this.menuItem = false,
    super.key,
  });

  final ChannelFeed feed;
  final bool menuItem;

  /// Built on demand rather than passed as a value, so the bar always saves the
  /// filters as they stand at the moment the user confirms.
  final ChannelSpec Function() currentSpec;
  final void Function(ChannelSpec) onOpen;

  /// Builds an [AppMenuItem] for the saved-channels dialog, capturing the
  /// repository up front so the callback never touches [WidgetRef] after the
  /// menu closes.
  static AppMenuItem menuEntry(
    BuildContext context,
    WidgetRef ref, {
    required ChannelFeed feed,
    required ChannelSpec Function() currentSpec,
    required void Function(ChannelSpec) onOpen,
  }) {
    final repository = ref.read(savedChannelRepositoryProvider);
    return AppMenuItem(
      label: '保存频道',
      icon: AppIcons.savedChannels,
      onSelected: () {
        if (!context.mounted) return;
        unawaited(
          _openWith(
            context,
            repository: repository,
            feed: feed,
            currentSpec: currentSpec,
            onOpen: onOpen,
          ),
        );
      },
    );
  }

  static Future<void> _saveWith(
    BuildContext context, {
    required SavedChannelRepository repository,
    required ChannelFeed feed,
    required ChannelSpec Function() currentSpec,
  }) async {
    final name = await showAppDialog<String>(
      context,
      builder: (_) => const _NameDialog(),
    );
    if (name == null || !context.mounted) return;
    final spec = currentSpec();
    await libraryAction(context, () => repository.save(name, feed, spec));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => menuItem
      ? MenuItemButton(
          closeOnActivate: false,
          onPressed: () async {
            await _open(context, ref);
            if (context.mounted) MenuController.maybeOf(context)?.close();
          },
          leadingIcon: const Icon(AppIcons.savedChannels),
          child: const Text('保存频道'),
        )
      : AppButton.icon(
          tooltip: '保存频道',
          icon: const Icon(AppIcons.savedChannels),
          onPressed: () => _open(context, ref),
        );

  Future<void> _open(BuildContext context, WidgetRef ref) => _openWith(
    context,
    repository: ref.read(savedChannelRepositoryProvider),
    feed: feed,
    currentSpec: currentSpec,
    onOpen: onOpen,
  );

  static Future<void> _openWith(
    BuildContext context, {
    required SavedChannelRepository repository,
    required ChannelFeed feed,
    required ChannelSpec Function() currentSpec,
    required void Function(ChannelSpec) onOpen,
  }) async {
    final choice = await showAppDialog<(SavedChannel?, bool)>(
      context,
      builder: (dialogContext) => Consumer(
        builder: (context, ref, _) {
          final channels = ref.watch(savedChannelsProvider(feed));
          return AppDialog(
            scrollable: true,
            contentPadding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
            title: Row(
              children: [
                const Expanded(child: Text('保存频道')),
                AppButton.icon(
                  tooltip: '关闭频道',
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(AppIcons.close),
                ),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppRow(
                    leading: const Icon(AppIcons.saveItem),
                    title: const Text('保存当前筛选'),
                    onTap: () => Navigator.pop(dialogContext, (null, false)),
                  ),
                  if (channels.isLoading) const LinearProgressIndicator(),
                  if (channels.hasError)
                    AppRow(
                      title: Text(libraryError(channels.error!)),
                      trailing: AppButton.icon(
                        tooltip: '重试频道',
                        icon: const Icon(AppIcons.refresh),
                        onPressed: () =>
                            ref.invalidate(savedChannelsProvider(feed)),
                      ),
                    ),
                  for (final channel
                      in channels.valueOrNull ?? const <SavedChannel>[])
                    AppRow(
                      title: Text(channel.name),
                      onTap: () =>
                          Navigator.pop(dialogContext, (channel, false)),
                      trailing: AppButton.icon(
                        tooltip: '删除频道「${channel.name}」',
                        icon: const Icon(AppIcons.delete),
                        onPressed: () =>
                            Navigator.pop(dialogContext, (channel, true)),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (choice == null || !context.mounted) return;
    final channel = choice.$1;
    if (channel == null) {
      await _saveWith(
        context,
        repository: repository,
        feed: feed,
        currentSpec: currentSpec,
      );
      return;
    }
    if (!choice.$2) {
      onOpen(channel.spec);
      return;
    }
    if (await confirmLibraryAction(
          context,
          '删除频道「${channel.name}」？',
          body: '只删除这个查询条件，不影响内容、收藏或规则。',
          confirmLabel: '删除',
          destructive: true,
        ) &&
        context.mounted) {
      await libraryAction(context, () => repository.remove(channel.id));
    }
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog();
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: const Text('保存当前筛选'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 64,
      decoration: const InputDecoration(
        labelText: '频道名称',
        helperText: '同名频道会被覆盖',
      ),
      onSubmitted: (value) => Navigator.pop(context, value.trim()),
    ),
    actions: [
      AppButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      ValueListenableBuilder(
        valueListenable: _controller,
        builder: (context, value, _) => AppButton(
          onPressed: value.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, value.text.trim()),
          child: const Text('保存'),
        ),
      ),
    ],
  );
}
