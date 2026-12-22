import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../feedback/application/feedback_providers.dart';
import '../../feedback/domain/feedback_report.dart';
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
                const _FeedbackForm(),
                const SizedBox(height: AppTokens.sectionGap),
                AppSection(
                  header: '联系与帮助',
                  children: [
                    if (support.contact case final uri?)
                      link('联系开发者', AppIcons.contact, '贝拉', uri),
                    if (support.help case final uri?)
                      link('帮助与下载', AppIcons.help, '心宜', uri),
                    link(
                      'GitHub Issues',
                      AppIcons.feedback,
                      '乃琳',
                      support.feedback,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Uri uri) async {
    final toast = captureAppToast(context);
    final opened = await ref.read(externalLinkServiceProvider).open(uri);
    if (!opened) {
      toast('无法打开链接');
    }
  }
}

/// Words about the app, sent from here; they stay until they are received.
class _FeedbackForm extends ConsumerStatefulWidget {
  const _FeedbackForm();

  @override
  ConsumerState<_FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends ConsumerState<_FeedbackForm> {
  final _detail = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final toast = captureAppToast(context);
    setState(() => _sending = true);
    try {
      await ref
          .read(feedbackRepositoryProvider)
          .submit(FeedbackReport.app(_detail.text));
      toast('已收到反馈');
      if (mounted) _detail.clear();
    } on ApiFailure catch (failure) {
      toast(feedbackFailure(failure));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        TextField(
          controller: _detail,
          enabled: !_sending,
          minLines: 5,
          maxLines: 12,
          maxLength: 1000,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: '遇到的问题或建议',
            counterText: '',
          ),
        ),
        AppButton(
          primary: true,
          onPressed: _sending || _detail.text.trim().isEmpty ? null : _send,
          child: Text(_sending ? '发送中' : '发送'),
        ),
      ],
    ),
  );
}
