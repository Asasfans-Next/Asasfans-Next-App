import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/preferences_controller.dart';

class StartupDisclaimerGate extends ConsumerWidget {
  const StartupDisclaimerGate({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    if (state.values.disclaimerAccepted) return child;
    if (state.ready) return const DisclaimerPage(requireConfirmation: true);
    return Scaffold(
      body: state.failure == null
          ? const AppLoading()
          : AppError(
              icon: AppIcons.error,
              message: state.failure!.message,
              onRetry: ref.read(preferencesControllerProvider.notifier).reload,
            ),
    );
  }
}

class DisclaimerPage extends ConsumerStatefulWidget {
  const DisclaimerPage({this.requireConfirmation = false, super.key});
  final bool requireConfirmation;

  @override
  ConsumerState<DisclaimerPage> createState() => _DisclaimerPageState();
}

class _DisclaimerPageState extends ConsumerState<DisclaimerPage> {
  Timer? _timer;
  int _remaining = 3;

  @override
  void initState() {
    super.initState();
    if (widget.requireConfirmation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          setState(() => _remaining--);
          if (_remaining == 0) timer.cancel();
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.requireConfirmation ? _gate(context) : _page();

  Widget _page() => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: const AppPageBar(title: Text('免责声明')),
    // Inside the body, so MediaQuery carries the page bar height.
    body: Builder(
      builder: (context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: pageInsets(context),
            children: const [
              AppCard(padding: EdgeInsets.all(20), child: _DisclaimerText()),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _gate(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(preferencesControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: AppTokens.gutter(MediaQuery.sizeOf(context).width),
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AppCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 14,
                      runSpacing: 16,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppShape.clip(
                          AppTokens.controlRadius,
                          Image.asset(
                            'assets/brand/asasfans.png',
                            width: 48,
                            height: 48,
                            excludeFromSemantics: true,
                          ),
                        ),
                        Text('免责声明', style: theme.textTheme.headlineSmall),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const _DisclaimerText(),
                    if (state.failure != null) ...[
                      const SizedBox(height: 20),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          state.failure!.message,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: AppButton(
                        primary: true,
                        onPressed: _remaining == 0 && state.canEdit
                            ? ref
                                  .read(preferencesControllerProvider.notifier)
                                  .acceptDisclaimer
                            : null,
                        child: Text(
                          _remaining > 0 ? '我已阅读（$_remaining 秒）' : '我已阅读',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DisclaimerText extends StatelessWidget {
  const _DisclaimerText();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge?.copyWith(height: 1.65);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: '二创数据来自开发者运营的 '),
              TextSpan(
                text: 'len5010.top',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
              const TextSpan(text: '。'),
            ],
          ),
          style: style,
        ),
        Text('站点使用 AI 大模型自动清洗数据，部分二创可能存在人物识别、分类等错误。', style: style),
      ],
    );
  }
}
