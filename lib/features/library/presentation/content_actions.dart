import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/application/rules_providers.dart';
import '../../rules/domain/content_rules.dart';
import '../../rules/presentation/blocking_actions.dart';
import '../../rules/presentation/rule_common.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';
import '../domain/library_repository.dart';
import 'library_common.dart';
import 'library_paged_list.dart';

/// Everything that can be done with one work. A right click passes the
/// [position] it was made at and gets a menu there; a more button and a long
/// press get the panel, which a wide window opens beside [anchorContext].
Future<void> showContentActions(
  BuildContext context,
  ContentSnapshot item, {
  RuleSubject? ruleSubject,
  List<AppMenuItem> extra = const [],
  Offset? position,
  BuildContext? anchorContext,
}) => position != null
    ? _showContentMenu(
        context,
        item,
        position,
        ruleSubject: ruleSubject,
        extra: extra,
      )
    : showAppSheet<void>(
        context,
        maxWidth: 600,
        detents: actionPanelDetents(context),
        anchorContext: anchorContext,
        builder: (_) => ContentActionsSheet(
          item: item,
          ruleSubject: ruleSubject,
          extra: extra,
        ),
      );

class ContentActionsButton extends StatelessWidget {
  const ContentActionsButton({
    required this.item,
    this.ruleSubject,
    this.extra = const [],
    super.key,
  });
  final ContentSnapshot item;
  final RuleSubject? ruleSubject;

  /// Actions of the caller's own, after the shared ones.
  final List<AppMenuItem> extra;
  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: '收藏与稍后看',
    icon: const Icon(AppIcons.saveItem),
    onPressed: () => showContentActions(
      context,
      item,
      ruleSubject: ruleSubject,
      extra: extra,
      anchorContext: context,
    ),
  );
}

/// One thing to do with a work, as the panel and the menu both list it.
class _ContentAction {
  const _ContentAction({
    required this.icon,
    required this.label,
    required this.run,
    this.on,
    this.switchLabel,
    this.menuLabel,
  });
  final IconData icon;
  final String label;
  final Future<void> Function() run;

  /// Whether it is on now; null for an action without a state.
  final bool? on;

  /// What its switch is called, where that is not [label].
  final String? switchLabel;

  /// What the menu calls it: a menu has no switch to show [on] with.
  final String? menuLabel;
}

/// A work's actions and the writes behind them. Each write says what it
/// stored, with a way back, only after it is stored; a refused one throws.
class _ContentActions {
  const _ContentActions(this.item, this.repository, this.showToast);
  final ContentSnapshot item;
  final LibraryRepository repository;
  final AppToastCallback showToast;

  Future<void> collect(String folderId, String name, bool collected) async {
    await repository.setCollected(item, folderId, collected);
    showLibraryDone(
      showToast,
      collected ? '已收藏到「$name」' : '已从「$name」移出',
      undo: () => repository.setCollected(item, folderId, !collected),
    );
  }

  _ContentAction later(LibraryItemState state) {
    final saved = !state.later;
    return _ContentAction(
      icon: AppIcons.watchLater,
      label: '稍后看',
      on: state.later,
      menuLabel: saved ? '加入稍后看' : '移出稍后看',
      run: () async {
        await repository.setLater(item, saved);
        showLibraryDone(
          showToast,
          saved ? '已加入稍后看' : '已移出稍后看',
          undo: () async {
            await repository.setLater(item, !saved);
            if (state.laterDone) {
              await repository.setLaterDone(item.identity, true);
            }
          },
        );
      },
    );
  }

  _ContentAction subscription(LocalSubscription creator, bool subscribed) {
    final name = creator.name.isEmpty ? 'UP ${creator.mid}' : creator.name;
    Future<void> write(bool subscribe) => subscribe
        ? repository.subscribe(creator)
        : repository.unsubscribe(creator.mid);
    return _ContentAction(
      icon: AppIcons.subscribe,
      label: '订阅 $name',
      on: subscribed,
      switchLabel: '本地订阅',
      menuLabel: subscribed ? '取消订阅 $name' : '订阅 $name',
      run: () async {
        await write(!subscribed);
        showLibraryDone(
          showToast,
          subscribed ? '已取消订阅' : '已订阅',
          undo: () => write(subscribed),
        );
      },
    );
  }

  _ContentAction get copyLink => _ContentAction(
    icon: AppIcons.link,
    label: '复制原帖链接',
    run: () async {
      await Clipboard.setData(ClipboardData(text: '${item.sourceUrl}'));
      showToast('已复制链接');
    },
  );
}

Future<void> _showContentMenu(
  BuildContext context,
  ContentSnapshot item,
  Offset position, {
  required RuleSubject? ruleSubject,
  required List<AppMenuItem> extra,
}) async {
  // Read now: by the time an entry is chosen, what was clicked may be gone.
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = container.read(libraryRepositoryProvider);
  final rules = container.read(rulesRepositoryProvider);
  final showToast = captureAppToast(context);
  final host = Navigator.of(context, rootNavigator: true).context;
  final actions = _ContentActions(item, repository, showToast);
  final creator = item.creator;
  final LibraryItemState state;
  final bool subscribed;
  try {
    state = await repository.itemState(item.identity);
    subscribed = creator != null && await repository.isSubscribed(creator.mid);
  } catch (error) {
    showToast(libraryError(error));
    return;
  }
  if (!host.mounted) return;
  AppMenuItem entry(_ContentAction action) => AppMenuItem(
    icon: action.icon,
    label: action.menuLabel ?? action.label,
    onSelected: () => unawaited(libraryWrite(showToast, action.run)),
  );
  final kept = state.folderIds.contains('default');
  await showAppContextMenu(
    host,
    position: position,
    items: [
      AppMenuItem(
        icon: AppIcons.saveItem,
        label: kept ? '移出默认收藏夹' : '收藏到默认收藏夹',
        onSelected: () => unawaited(
          libraryWrite(
            showToast,
            () => actions.collect('default', '默认收藏夹', !kept),
          ),
        ),
      ),
      AppMenuItem(
        icon: AppIcons.saved,
        label: '选择收藏夹',
        onSelected: () {
          if (!host.mounted) return;
          unawaited(
            showContentActions(
              host,
              item,
              ruleSubject: ruleSubject,
              extra: extra,
            ),
          );
        },
      ),
      entry(actions.later(state)),
      if (creator != null) entry(actions.subscription(creator, subscribed)),
      const AppMenuDivider(),
      entry(actions.copyLink),
      AppMenuItem(
        icon: AppIcons.block,
        label: '屏蔽',
        onSelected: () async {
          if (!host.mounted) return;
          final change = await requestContentRule(
            host,
            rules,
            ruleSubject ?? RuleSubjects.saved(item),
          );
          if (change != null && host.mounted) {
            showRuleUndo(host, rules, change, label: '已屏蔽');
          }
        },
      ),
      ...extra,
    ],
  );
}

class ContentActionsSheet extends ConsumerStatefulWidget {
  const ContentActionsSheet({
    required this.item,
    this.ruleSubject,
    this.extra = const [],
    super.key,
  });
  final ContentSnapshot item;
  final RuleSubject? ruleSubject;
  final List<AppMenuItem> extra;
  @override
  ConsumerState<ContentActionsSheet> createState() =>
      _ContentActionsSheetState();
}

class _ContentActionsSheetState extends ConsumerState<ContentActionsSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = libraryError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _block() async {
    if (_busy) return;
    final rules = ref.read(rulesRepositoryProvider);
    final change = await requestContentRule(
      context,
      rules,
      widget.ruleSubject ?? RuleSubjects.saved(widget.item),
    );
    if (change != null && mounted) {
      showRuleUndo(context, rules, change, label: '已屏蔽');
      Navigator.pop(context);
    }
  }

  Future<void> _newFolder(LibraryRepository repository) async {
    final name = await requestLibraryName(context);
    if (name != null && mounted) {
      await _act(() => repository.createFolder(name));
    }
  }

  /// An action runs only from a state that is current: after a write, the row
  /// shows the old one until the store is read again.
  void _run(_ContentAction action, {required bool current}) {
    if (current) unawaited(_act(action.run));
  }

  Widget _row(_ContentAction action, {required bool current}) => AppRow(
    leading: Icon(action.icon),
    title: Text(action.label),
    onTap: action.on == null ? () => _run(action, current: current) : null,
    trailing: switch (action.on) {
      final on? => AppSwitch(
        label: action.switchLabel ?? action.label,
        value: on,
        onChanged: (_) => _run(action, current: current),
      ),
      null => null,
    },
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final item = widget.item;
    final itemProvider = libraryItemStateProvider(item.identity);
    final itemState = ref.watch(itemProvider);
    final folders = ref.watch(libraryFoldersProvider);
    final repository = ref.read(libraryRepositoryProvider);
    final actions = _ContentActions(item, repository, captureAppToast(context));
    final current = !_busy && !itemState.isLoading;

    Widget subscription(LocalSubscription creator) {
      final provider = isSubscribedProvider(creator.mid);
      final subscribed = ref.watch(provider);
      return subscribed.when(
        skipLoadingOnReload: true,
        loading: () => const AppRow(
          leading: Icon(AppIcons.subscribe),
          title: Text('订阅'),
          trailing: AppLoading.inline(size: 20),
        ),
        error: (error, _) => AppRow(
          leading: const Icon(AppIcons.subscribe),
          title: Text(libraryError(error)),
          trailing: AppButton.icon(
            tooltip: '重试订阅',
            onPressed: () => ref.invalidate(provider),
            icon: const Icon(AppIcons.refresh),
          ),
        ),
        data: (value) => _row(
          actions.subscription(creator, value),
          current: current && !subscribed.isLoading,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanelHeader(
          title: item.title,
          actions: [if (_busy) const AppLoading.inline(size: 18)],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                ),
              ),
            ),
          ),
        Expanded(
          child: LibraryAsync(
            value: itemState,
            retry: () => ref.invalidate(itemProvider),
            builder: (state) => LibraryPagedList(
              state: folders,
              pager: ref.read(libraryFoldersProvider.notifier),
              empty: '还没有收藏夹',
              dividerIndent: 52,
              header: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSection(
                      children: [
                        _row(actions.later(state), current: current),
                        if (item.creator case final creator?)
                          subscription(creator),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppSection(
                      children: [
                        _row(actions.copyLink, current: !_busy),
                        AppRow(
                          leading: const Icon(AppIcons.block),
                          title: const Text('屏蔽'),
                          onTap: _block,
                        ),
                        for (final action in widget.extra)
                          AppRow(
                            leading: Icon(action.icon),
                            title: Text(action.label),
                            enabled: action.enabled,
                            onTap: () {
                              if (_busy) return;
                              Navigator.pop(context);
                              action.onSelected?.call();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const SizedBox(width: 4),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              '收藏夹',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                        AppButton.withIcon(
                          tonal: true,
                          icon: const Icon(AppIcons.newFolder),
                          label: const Text('新建收藏夹'),
                          onPressed: current
                              ? () => _newFolder(repository)
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              itemBuilder: (context, folder) {
                final kept = state.folderIds.contains(folder.id);
                return MergeSemantics(
                  child: Semantics(
                    checked: kept,
                    child: AppRow(
                      leading: const Icon(AppIcons.saved),
                      title: Text(folder.name),
                      onTap: () {
                        if (!current || folders.loading) return;
                        unawaited(
                          kept
                              ? AppHaptics.selection(context)
                              : AppHaptics.light(context),
                        );
                        unawaited(
                          _act(
                            () =>
                                actions.collect(folder.id, folder.name, !kept),
                          ),
                        );
                      },
                      trailing: Icon(
                        kept ? AppIcons.confirmed : AppIcons.unchecked,
                        color: kept ? colors.primary : colors.outline,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
