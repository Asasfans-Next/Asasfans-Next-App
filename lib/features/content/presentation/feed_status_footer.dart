import 'package:flutter/material.dart';

import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/fanart_feed_controller.dart' show FeedStatus;

class FeedStatusFooter extends StatelessWidget {
  const FeedStatusFooter({
    required this.status,
    required this.failure,
    required this.onRetry,
    required this.onRefresh,
    super.key,
  });
  final FeedStatus status;
  final ApiFailure? failure;
  final VoidCallback onRetry;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: switch (status) {
      FeedStatus.appending || FeedStatus.loadingFirstPage => const Center(
        child: AppLoading.inline(size: 22),
      ),
      // A failed refresh is said at the top of the list (FeedStaleNotice).
      FeedStatus.appendFailed || FeedStatus.stalled => Center(
        child: ConstrainedBox(
          // One short line and its button, not a row as wide as the window.
          constraints: const BoxConstraints(maxWidth: 480),
          child: status == FeedStatus.stalled
              ? AppError(
                  compact: true,
                  icon: AppIcons.empty,
                  message: '后面没有新的内容了，可以刷新后再试',
                  failure: failure,
                  onRetry: onRefresh,
                  retryLabel: '刷新',
                )
              : AppError(
                  compact: true,
                  message: '加载更多失败：${failure?.message ?? '请重试'}',
                  failure: failure,
                  onRetry: onRetry,
                ),
        ),
      ),
      FeedStatus.endOfList => Center(
        child: Text(
          '没有更多了',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
      _ => const SizedBox(height: 4),
    },
  );
}
