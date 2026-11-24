import 'package:dio/dio.dart' show DioException, DioExceptionType;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/main_account_providers.dart';
import '../data/tappo_api.dart';

/// The account's AsoulTappo desktop pet: shards, collection and the two
/// resonance guarantees, or a way to get the app when there is no save.
class TappoCard extends ConsumerWidget {
  const TappoCard({super.key});

  static const _inset = EdgeInsets.fromLTRB(
    AppTokens.cardPadding,
    0,
    AppTokens.cardPadding,
    AppTokens.cardPadding,
  );

  /// The pet's server is read without the app's own API client, so its errors
  /// arrive as the transport raised them.
  static ApiFailure _failure(Object error) => ApiFailure(switch (error) {
    DioException(
      type: DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout,
    ) =>
      ApiFailureKind.timeout,
    DioException(response: != null) => ApiFailureKind.unavailable,
    DioException() => ApiFailureKind.offline,
    _ => ApiFailureKind.invalidResponse,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final progress = ref.watch(tappoProgressProvider);
    Future<void> download() async {
      final toast = captureAppToast(context);
      final opened = await ref
          .read(externalLinkServiceProvider)
          .open(TappoApi.downloads);
      if (!opened) {
        toast('暂时无法打开下载页');
      }
    }

    final Widget body = switch (progress) {
      // A retry keeps the failure it is replacing, and shows as loading.
      AsyncLoading() || AsyncError(isLoading: true) => const Padding(
        padding: _inset,
        child: AppLoading.box(height: 132),
      ),
      AsyncError(:final error) => AppError(
        compact: true,
        message: '桌宠进度暂时读不到',
        detail: _failure(error).message,
        onRetry: () => ref.invalidate(tappoProgressProvider),
      ),
      AsyncData(value: final save?) => Padding(
        padding: _inset,
        child: _Progress(save: save),
      ),
      _ => Padding(
        padding: _inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '这个账号还没有桌宠存档',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: AppButton.withIcon(
                primary: true,
                onPressed: download,
                icon: const Icon(AppIcons.download),
                label: const Text('下载 AsoulTappo'),
              ),
            ),
          ],
        ),
      ),
    };
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTokens.cardPadding),
            child: Row(
              children: [
                const ToneBadge(icon: AppIcons.companion, member: '贝拉'),
                const SizedBox(width: AppTokens.rowLeadingGap),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'AsoulTappo 桌宠',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
          body,
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.save});
  final TappoProgress save;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final value = theme.textTheme.titleMedium?.copyWith(
      fontFeatures: AppTheme.tabular,
    );
    Widget stat(String name, String number) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: label),
          const SizedBox(height: 2),
          Text(number, style: value),
        ],
      ),
    );
    Widget meter(String name, int current, int total, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(name, style: label)),
            Text(
              '$current / $total',
              style: label?.copyWith(fontFeatures: AppTheme.tabular),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AppShape.clip(
          AppTokens.pillRadius,
          LinearProgressIndicator(
            value: total <= 0 ? 0 : (current / total).clamp(0, 1),
            minHeight: 6,
            color: color,
            backgroundColor: colors.surfaceContainerHigh,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            stat('碎片', '${save.shards}'),
            stat('图鉴', '${save.owned} / ${save.items}'),
            stat('共鸣', '${save.draws} 次'),
          ],
        ),
        meter(
          '大隐藏保底',
          save.legendaryPity,
          save.legendaryHard,
          AppTheme.dianaPink,
        ),
        meter(
          '皮肤保底',
          save.skinPity,
          save.skinHard,
          AppTheme.memberColors['贝拉'] ?? colors.primary,
        ),
      ],
    );
  }
}
