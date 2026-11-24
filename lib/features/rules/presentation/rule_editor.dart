import 'package:flutter/material.dart';

import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../domain/content_rules.dart';
import '../domain/rules_repository.dart';
import 'rule_common.dart';

Future<RuleChange?> editRule(
  BuildContext context,
  RulesRepository repository, {
  ContentRule? previous,
  RuleDraft? initial,
}) => showAppDialog<RuleChange>(
  context,
  builder: (_) =>
      _RuleEditor(repository: repository, previous: previous, initial: initial),
);

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({required this.repository, this.previous, this.initial});
  final RulesRepository repository;
  final ContentRule? previous;
  final RuleDraft? initial;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late RuleKind _kind;
  late String _scope;
  late TextEditingController _value;

  /// Days from now; 0 for good, [_keep] for the time the rule already ends.
  late int _expiry;
  static const _keep = -1;
  bool _busy = false;
  String? _error;
  RuleDraft get _initial =>
      widget.previous?.draft ??
      widget.initial ??
      const RuleDraft(kind: RuleKind.word, value: '');

  /// Which sources a kind of rule names; none for words and tags.
  static List<String> _scopes(RuleKind kind) => switch (kind) {
    RuleKind.content => const [
      'bilibiliVideo',
      'bilibiliDynamic',
      'doubanTopic',
    ],
    RuleKind.creator => const ['bilibili', 'douban'],
    RuleKind.word || RuleKind.tag => const [],
  };

  @override
  void initState() {
    super.initState();
    _kind = _initial.kind;
    _scope = _initial.scope;
    _value = TextEditingController(text: _initial.value);
    _expiry = _initial.expiresAt == null ? 0 : _keep;
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final expires = _expiry == _keep
          ? _initial.expiresAt
          : _expiry == 0
          ? null
          : DateTime.now().toUtc().add(Duration(days: _expiry));
      final draft = RuleDraft(
        kind: _kind,
        scope: _scope,
        value: _value.text,
        enabled: _initial.enabled,
        expiresAt: expires,
      ).normalized();
      final change = await widget.repository.save(
        draft,
        previous: widget.previous,
      );
      if (mounted) Navigator.pop(context, change);
    } catch (error) {
      if (mounted) setState(() => _error = ruleError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scopes = _scopes(_kind);
    return PopScope(
      canPop: !_busy,
      child: AppDialog(
        title: Text(widget.previous == null ? '添加屏蔽规则' : '编辑规则'),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        content: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFilterSection(
                title: '规则类型',
                child: AppChoiceWrap<RuleKind>(
                  values: RuleKind.values,
                  labelOf: ruleKindLabel,
                  selected: _kind,
                  onChanged: (kind) => setState(() {
                    _kind = kind;
                    _scope = _scopes(kind).firstOrNull ?? '';
                  }),
                ),
              ),
              if (scopes.isNotEmpty)
                AppFilterSection(
                  title: '来源',
                  child: AppChoiceWrap<String>(
                    values: scopes,
                    labelOf: ruleScopeLabel,
                    selected: _scope,
                    onChanged: (scope) => setState(() => _scope = scope),
                  ),
                ),
              const SizedBox(height: 18),
              TextField(
                controller: _value,
                maxLength: 256,
                enabled: !_busy,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: switch (_kind) {
                    RuleKind.content => '内容 ID',
                    RuleKind.creator => '作者 ID',
                    RuleKind.word || RuleKind.tag => ruleKindLabel(_kind),
                  },
                ),
                onSubmitted: (_) => _save(),
              ),
              AppFilterSection(
                title: '有效期',
                child: AppChoiceWrap<int>(
                  values: [if (_initial.expiresAt != null) _keep, 0, 1, 7],
                  labelOf: (days) => switch (days) {
                    _keep => '保持原设置',
                    0 => '长期',
                    _ => '$days 天',
                  },
                  selected: _expiry,
                  onChanged: (days) => setState(() => _expiry = days),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          AppButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          AppButton(
            primary: true,
            onPressed: _busy ? null : _save,
            child: _busy ? const AppLoading.inline(size: 18) : const Text('保存'),
          ),
        ],
      ),
    );
  }
}
