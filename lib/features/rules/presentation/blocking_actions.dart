import 'package:flutter/material.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../library/presentation/library_common.dart';
import '../domain/content_rules.dart';
import '../domain/rules_repository.dart';
import 'rule_common.dart';
import 'rule_editor.dart';

Future<RuleChange?> requestContentRule(
  BuildContext context,
  RulesRepository repository,
  RuleSubject subject,
) => showAppSheet<RuleChange>(
  context,
  maxWidth: 600,
  detents: actionPanelDetents(context),
  builder: (_) => _BlockingActions(repository: repository, subject: subject),
);

class _BlockingActions extends StatefulWidget {
  const _BlockingActions({required this.repository, required this.subject});
  final RulesRepository repository;
  final RuleSubject subject;
  @override
  State<_BlockingActions> createState() => _BlockingActionsState();
}

class _BlockingActionsState extends State<_BlockingActions> {
  bool _busy = false;
  String? _error;
  Future<void> _save(RuleDraft draft) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final change = await widget.repository.save(draft);
      if (mounted) Navigator.pop(context, change);
    } catch (error) {
      if (mounted) setState(() => _error = ruleError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subject = widget.subject;
    final canBlockCreator =
        subject.creatorId.trim().isNotEmpty &&
        (subject.creatorScope != 'bilibili' ||
            RegExp(r'^[1-9]\d{0,19}$').hasMatch(subject.creatorId));
    final tags =
        subject.tags
            ?.map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toSet()
            .toList() ??
        <String>[];
    AppRow row(IconData icon, String label, VoidCallback onTap) => AppRow(
      leading: Icon(icon),
      title: Text(label),
      enabled: !_busy,
      onTap: onTap,
    );
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPanelHeader(
            title: subject.displayTitle,
            canClose: !_busy,
            actions: [if (_busy) const AppLoading.inline(size: 18)],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                12,
                12,
                12,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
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
                AppSection(
                  children: [
                    row(
                      AppIcons.blockContent,
                      '屏蔽此内容',
                      () => _save(
                        RuleDraft(
                          kind: RuleKind.content,
                          scope: subject.identity.source.name,
                          value: subject.identity.value,
                        ),
                      ),
                    ),
                    if (canBlockCreator) ...[
                      row(
                        AppIcons.blockCreator,
                        '屏蔽此作者',
                        () => _save(
                          RuleDraft(
                            kind: RuleKind.creator,
                            scope: subject.creatorScope,
                            value: subject.creatorId,
                          ),
                        ),
                      ),
                      row(
                        AppIcons.muteCreator,
                        '静音此作者 1 天',
                        () => _save(
                          RuleDraft(
                            kind: RuleKind.creator,
                            scope: subject.creatorScope,
                            value: subject.creatorId,
                            expiresAt: DateTime.now().toUtc().add(
                              const Duration(days: 1),
                            ),
                          ),
                        ),
                      ),
                    ],
                    row(AppIcons.keywordRule, '添加屏蔽词', () async {
                      final change = await editRule(context, widget.repository);
                      if (change != null && context.mounted) {
                        Navigator.pop(context, change);
                      }
                    }),
                  ],
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in tags)
                        AppButton.withIcon(
                          tonal: true,
                          icon: const Icon(AppIcons.tag),
                          label: Text(tag),
                          onPressed: _busy
                              ? null
                              : () => _save(
                                  RuleDraft(kind: RuleKind.tag, value: tag),
                                ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
