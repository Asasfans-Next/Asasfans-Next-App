import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/config/app_version.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/operations_controller.dart';
import '../domain/app_operations.dart';

class SupportPage extends ConsumerWidget {
  const SupportPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final support =
        ref.watch(operationsProvider).data.support ?? AppSupport.defaults;
    AppRow link(String label, IconData icon, String tone, Uri uri) => AppRow(
      leading: ToneBadge(icon: icon, member: tone),
      title: Text(label),
      trailing: const Icon(AppIcons.externalLink),
      onTap: () => _open(context, ref, uri),
    );
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('反馈与帮助')),
      // Inside the body, so MediaQuery carries the page bar height.
      body: Builder(
        builder: (context) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: pageInsets(context, top: 4),
              children: [
                AppSection(
                  header: '反馈问题',
                  children: [
                    AppRow(
                      leading: const ToneBadge(
                        icon: AppIcons.copy,
                        member: '乃琳',
                      ),
                      title: const Text('复制反馈模板'),
                      onTap: () => _copyTemplate(context),
                    ),
                    link('提交反馈', AppIcons.feedback, '嘉然', support.feedback),
                  ],
                ),
                if (support.contact != null || support.help != null) ...[
                  const SizedBox(height: AppTokens.sectionGap),
                  AppSection(
                    header: '联系与帮助',
                    children: [
                      if (support.contact case final uri?)
                        link('联系开发者', AppIcons.contact, '贝拉', uri),
                      if (support.help case final uri?)
                        link('帮助与下载', AppIcons.help, '心宜', uri),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyTemplate(BuildContext context) async {
    final toast = captureAppToast(context);
    await Clipboard.setData(
      ClipboardData(
        text:
            'App：Asasfans Next $appVersion\n系统：${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n\n问题描述：\n\n操作步骤：\n\n预期结果：\n',
      ),
    );
    toast('已复制反馈模板');
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Uri uri) async {
    final toast = captureAppToast(context);
    final opened = await ref.read(externalLinkServiceProvider).open(uri);
    if (!opened) {
      toast('无法打开链接');
    }
  }
}
