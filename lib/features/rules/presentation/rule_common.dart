import 'package:flutter/material.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../library/presentation/library_common.dart';
import '../domain/content_rules.dart';
import '../domain/rules_repository.dart';

String ruleError(Object error) =>
    error is RuleFailure ? error.message : libraryError(error);
String ruleKindLabel(RuleKind kind) => switch (kind) {
  RuleKind.content => '内容',
  RuleKind.creator => '作者',
  RuleKind.word => '屏蔽词',
  RuleKind.tag => '精确 Tag',
};
IconData ruleIcon(RuleKind kind) => switch (kind) {
  RuleKind.content => AppIcons.blockContent,
  RuleKind.creator => AppIcons.blockCreator,
  RuleKind.word => AppIcons.keywordRule,
  RuleKind.tag => AppIcons.tag,
};
String ruleScopeLabel(String scope) => switch (scope) {
  'bilibiliVideo' => 'B 站视频',
  'bilibiliDynamic' => 'B 站动态',
  'doubanTopic' => '豆瓣帖子',
  'bilibili' => 'B 站',
  'douban' => '豆瓣',
  _ => '',
};
void showRuleUndo(
  BuildContext context,
  RulesRepository repository,
  RuleChange change, {
  String label = '规则已保存',
}) {
  final showToast = captureAppToast(context);
  showToast(
    label,
    actionLabel: '撤销',
    onAction: () async {
      try {
        final undone = await repository.undo(change);
        showToast(undone ? '已撤销' : '规则已变更，未撤销');
      } catch (error) {
        showToast(ruleError(error));
      }
    },
  );
}
