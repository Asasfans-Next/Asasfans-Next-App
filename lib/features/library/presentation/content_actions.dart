import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/application/rules_providers.dart';
import '../../rules/domain/content_rules.dart';
import '../../rules/presentation/blocking_actions.dart';
import '../../rules/presentation/rule_common.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/app_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/library_providers.dart';
import '../domain/library_models.dart';
import 'library_common.dart';
import 'library_paged_list.dart';

Future<void> showContentActions(
  BuildContext context,
  ContentSnapshot item, {
  RuleSubject? ruleSubject,
  List<AppMenuItem> extra = const [],
}) => showAppPanel<void>(
  context: context,

  maxWidth: 600,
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
    onPressed: () =>
        showContentActions(context, item, ruleSubject: ruleSubject, extra: extra),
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

  /// What the last action did, said once it is stored and never before.
  String? _done;

  Future<void> _act(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await action();
      if (mounted) setState(() => _done = done);
    } catch (error) {
      if (mounted) setState(() => _error = libraryError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemState = ref.watch(libraryItemStateProvider(widget.item.identity));
    final folders = ref.watch(libraryFoldersProvider);
    final subscriptionProvider = isSubscribedProvider(
      widget.item.creator?.mid ?? '',
    );
    final subscriptions = ref.watch(subscriptionProvider);
    final repository = ref.read(libraryRepositoryProvider);
    final disabled = _busy || itemState.isLoading || folders.loading;
    return SizedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPanelHeader(title: widget.item.title),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          // The result where it happened: a short line that is read out,
          // appearing only after the change is stored.
          AnimatedSwitcher(
            duration: appMotion(context, AppTokens.controlMotion),
            child: _done == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    key: ValueKey(_done),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Semantics(
                      liveRegion: true,
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.confirmed,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_done!)),
                        ],
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: LibraryAsync(
              value: itemState,
              retry: () => ref.invalidate(
                libraryItemStateProvider(widget.item.identity),
              ),
              builder: (state) => LibraryPagedList(
                state: folders,
                pager: ref.read(libraryFoldersProvider.notifier),
                empty: '还没有收藏夹',
                header: Column(
                  children: [
                    AppRow(
                      title: const Text('稍后看'),
                      leading: const Icon(AppIcons.watchLater),
                      trailing: AppSwitch(
                        label: '稍后看',
                        value: state.later,
                        onChanged: disabled
                            ? null
                            : (value) => _act(
                                () => repository.setLater(widget.item, value),
                                done: value ? '已加入稍后看' : '已移出稍后看',
                              ),
                      ),
                    ),
                    if (widget.item.creator case final creator?)
                      subscriptions.when(
                        loading: () => const AppRow(
                          title: Text('订阅'),
                          trailing: AppLoading.inline(size: 20),
                        ),
                        error: (error, _) => AppRow(
                          title: Text(libraryError(error)),
                          trailing: AppButton.icon(
                            tooltip: '重试订阅',
                            onPressed: () =>
                                ref.invalidate(subscriptionProvider),
                            icon: const Icon(AppIcons.refresh),
                          ),
                        ),
                        data: (subscribed) => AppRow(
                          title: Text(
                            creator.name.isEmpty
                                ? '订阅 UP ${creator.mid}'
                                : '订阅 ${creator.name}',
                          ),
                          leading: const Icon(AppIcons.subscribe),
                          trailing: AppSwitch(
                            label: '本地订阅',
                            value: subscribed,
                            onChanged: _busy || subscriptions.isLoading
                                ? null
                                : (value) => _act(
                                    () => value
                                        ? repository.subscribe(creator)
                                        : repository.unsubscribe(creator.mid),
                                  ),
                          ),
                        ),
                      ),
                    AppRow(
                      leading: const Icon(AppIcons.link),
                      title: const Text('复制原帖链接'),
                      enabled: !_busy,
                      onTap: () => _act(
                        () => Clipboard.setData(
                          ClipboardData(text: '${widget.item.sourceUrl}'),
                        ),
                        done: '已复制链接',
                      ),
                    ),
                    AppRow(
                      leading: const Icon(AppIcons.block),
                      title: const Text('屏蔽'),
                      enabled: !_busy,
                      onTap: () async {
                        final rules = ref.read(rulesRepositoryProvider);
                        final change = await requestContentRule(
                          context,
                          rules,
                          widget.ruleSubject ?? RuleSubjects.saved(widget.item),
                        );
                        if (change != null && context.mounted) {
                          showRuleUndo(context, rules, change, label: '已屏蔽');
                          Navigator.pop(context);
                        }
                      },
                    ),
                    for (final action in widget.extra)
                      AppRow(
                        leading: Icon(action.icon),
                        title: Text(action.label),
                        enabled: !_busy && action.enabled,
                        onTap: () {
                          Navigator.pop(context);
                          action.onSelected?.call();
                        },
                      ),
                    const Divider(),
                    AppRow(
                      leading: const Icon(AppIcons.newFolder),
                      title: const Text('新建收藏夹'),
                      enabled: !disabled,
                      onTap: () async {
                        final name = await requestLibraryName(context);
                        if (name != null && mounted) {
                          await _act(() async {
                            await repository.createFolder(name);
                          });
                        }
                      },
                    ),
                  ],
                ),
                itemBuilder: (context, folder) => CheckboxListTile(
                  title: Text(folder.name),
                  value: state.folderIds.contains(folder.id),
                  onChanged: disabled
                      ? null
                      : (value) => _act(
                          () => repository.setCollected(
                            widget.item,
                            folder.id,
                            value ?? false,
                          ),
                          done: (value ?? false)
                              ? '已收藏到“${folder.name}”'
                              : '已从“${folder.name}”移出',
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
