import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../library/presentation/library_common.dart';
import '../application/rules_providers.dart';
import '../domain/content_rules.dart';
import 'rule_common.dart';
import 'rule_editor.dart';

class RulesPage extends ConsumerStatefulWidget {
  const RulesPage({super.key});
  @override
  ConsumerState<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends ConsumerState<RulesPage> {
  bool _busy = false;
  RuleKind? _filter;
  Future<void> _act(
    Future<RuleChange> Function() action, {
    String label = '规则已保存',
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final repository = ref.read(rulesRepositoryProvider);
    try {
      final change = await action();
      if (mounted) showRuleUndo(context, repository, change, label: label);
    } catch (error) {
      if (mounted) {
        showAppToast(context, ruleError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([ContentRule? previous]) async {
    final repository = ref.read(rulesRepositoryProvider);
    final change = await editRule(context, repository, previous: previous);
    if (change != null && mounted) showRuleUndo(context, repository, change);
  }

  Future<void> _prioritize(bool value) async {
    final repository = ref.read(rulesRepositoryProvider);
    setState(() => _busy = true);
    await libraryAction(
      context,
      () => repository.setSubscriptionPriority(value),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final policy = ref.watch(rulesControllerProvider);
    final repository = ref.read(rulesRepositoryProvider);
    final snapshot = policy.snapshot;
    final rules =
        snapshot?.rules
            .where((r) => _filter == null || r.draft.kind == _filter)
            .toList() ??
        <ContentRule>[];
    final disabled = _busy || !policy.ready;
    Widget ruleRow(ContentRule rule) {
      final draft = rule.draft;
      final expiry = draft.expiresAt?.toLocal();
      return AppRow(
        leading: Icon(ruleIcon(draft.kind)),
        title: Text(draft.value, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            ruleKindLabel(draft.kind),
            if (draft.scope.isNotEmpty) ruleScopeLabel(draft.scope),
            if (expiry != null)
              policy.now.isBefore(draft.expiresAt!)
                  ? '至 ${expiry.year}-${expiry.month}-${expiry.day} ${expiry.hour.toString().padLeft(2, '0')}:${expiry.minute.toString().padLeft(2, '0')}'
                  : '已到期',
          ].join(' · '),
          style: const TextStyle(fontFeatures: AppTheme.tabular),
        ),
        onTap: disabled ? null : () => _edit(rule),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppSwitch(
              label: '启用规则',
              value: draft.enabled,
              onChanged: disabled
                  ? null
                  : (value) => _act(
                      () => repository.save(
                        RuleDraft(
                          kind: draft.kind,
                          scope: draft.scope,
                          value: draft.value,
                          enabled: value,
                          expiresAt: draft.expiresAt,
                        ),
                        previous: rule,
                      ),
                    ),
            ),
            AppButton.icon(
              tooltip: '删除规则',
              icon: const Icon(AppIcons.delete),
              onPressed: disabled
                  ? null
                  : () => _act(() => repository.remove(rule), label: '规则已删除'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('内容规则'),
        actions: [
          AppButton.icon(
            tooltip: '刷新规则',
            onPressed: _busy
                ? null
                : () => ref.read(rulesControllerProvider.notifier).reload(),
            icon: const Icon(AppIcons.refresh),
          ),
        ],
      ),
      body: Builder(
        // Inside the body, so MediaQuery carries the page bar height.
        builder: (context) => LibraryBody(
          child: ListView(
            padding: pageInsets(context, horizontal: 12, top: 4),
            children: [
              AppSection(
                children: [
                  AppRow(
                    leading: const Icon(AppIcons.prioritizeSubscribed),
                    title: const Text('订阅优先'),
                    trailing: AppSwitch(
                      label: '订阅优先',
                      value: snapshot?.prioritizeSubscribed ?? false,
                      onChanged: disabled ? null : _prioritize,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const SizedBox(width: 4),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('屏蔽规则', style: theme.textTheme.titleLarge),
                    ),
                  ),
                  if (_busy) ...[
                    const AppLoading.inline(size: 18),
                    const SizedBox(width: 12),
                  ],
                  AppButton.withIcon(
                    primary: true,
                    tooltip: '添加规则',
                    icon: const Icon(AppIcons.add),
                    label: const Text('添加规则'),
                    onPressed: disabled ? null : _edit,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final kind in [null, ...RuleKind.values])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: AppChoice(
                          label: Text(
                            kind == null ? '全部' : ruleKindLabel(kind),
                          ),
                          selected: _filter == kind,
                          onSelected: (_) => setState(() => _filter = kind),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (policy.failure case final failure?)
                AppError(
                  icon: AppIcons.warning,
                  message: ruleError(failure),
                  onRetry: () =>
                      ref.read(rulesControllerProvider.notifier).reload(),
                )
              else if (snapshot == null)
                const AppLoading.list()
              else if (rules.isEmpty)
                AppEmpty(
                  icon: AppIcons.rules,
                  title: _filter == null
                      ? '没有屏蔽规则'
                      : '没有${ruleKindLabel(_filter!)}规则',
                )
              else
                // Kept on screen while a change is read back.
                AppSection(children: [for (final rule in rules) ruleRow(rule)]),
            ],
          ),
        ),
      ),
    );
  }
}
