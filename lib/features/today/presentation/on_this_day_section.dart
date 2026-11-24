import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../content/application/content_providers.dart';
import '../../content/domain/dynamic_repository.dart';
import '../../content/presentation/dynamic_card.dart';
import '../../handoff/domain/return_context.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/presentation/rule_filter_scope.dart';

/// A small, bounded history shelf with equal-height summaries, no autoplay.
/// It runs to the page edges; [inset] keeps the heading and first card
/// on the page margin while scrolled cards leave at the screen edge.
class OnThisDaySection extends ConsumerStatefulWidget {
  const OnThisDaySection({
    super.key,
    this.inset = EdgeInsets.zero,
    this.showStaleNotice = true,
  });
  final EdgeInsets inset;

  /// Whether this section shows its own refresh-failure banner when a reload
  /// fails while earlier posts stay visible. [TodayPage] sets this to false so
  /// a single page-level banner covers every failed module.
  final bool showStaleNotice;

  @override
  ConsumerState<OnThisDaySection> createState() => _OnThisDaySectionState();
}

class _OnThisDaySectionState extends ConsumerState<OnThisDaySection> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int direction) {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      (_scroll.offset + direction * _scroll.position.viewportDimension * .88)
          .clamp(0, _scroll.position.maxScrollExtent),
      duration: appMotion(context, AppTokens.controlMotion),
      curve: AppCurves.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(onThisDayProvider);
    final sort = ref.watch(onThisDaySortProvider);
    final sortNotifier = ref.read(onThisDaySortProvider.notifier);
    final arrows = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: widget.inset,
          child: Row(
            children: [
              // Large type wraps the sort choice below the title.
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '历史上的今天',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    AppMenu(
                      items: [
                        for (final value in OnThisDaySort.values)
                          AppMenuItem(
                            label: switch (value) {
                              OnThisDaySort.hot => '综合热度',
                              OnThisDaySort.likes => '点赞',
                              OnThisDaySort.comments => '评论',
                            },
                            selected: value == sort,
                            onSelected: () => sortNotifier.state = value,
                          ),
                      ],
                      builder: (context, toggle, _) => AppButton(
                        tooltip: '历史排序',
                        onPressed: toggle,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            Text(switch (sort) {
                              OnThisDaySort.hot => '综合',
                              OnThisDaySort.likes => '点赞',
                              OnThisDaySort.comments => '评论',
                            }),
                            const Icon(AppIcons.expand, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (arrows) ...[
                AppButton.icon(
                  tooltip: '上一张历史',
                  onPressed: () => _move(-1),
                  icon: const Icon(AppIcons.previous),
                ),
                AppButton.icon(
                  tooltip: '下一张历史',
                  onPressed: () => _move(1),
                  icon: const Icon(AppIcons.next),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        AppFadeSwitcher(
          phase: posts.hasValue
              ? #data
              : posts.isLoading
              ? #loading
              : #error,
          child: posts.hasValue
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (posts.hasError && widget.showStaleNotice)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          math.max(0, widget.inset.left - 16),
                          0,
                          math.max(0, widget.inset.right - 16),
                          6,
                        ),
                        child: FeedStaleNotice(
                          failure: posts.error is ApiFailure
                              ? posts.error as ApiFailure
                              : null,
                          onRetry: () => ref.invalidate(onThisDayProvider),
                        ),
                      ),
                    RuleFilterScope(
                      items: posts.requireValue,
                      subjectOf: RuleSubjects.dynamic,
                      builder: (visible) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: widget.inset,
                            child: RuleStatusBar(visibility: visible),
                          ),
                          if (visible.items.isEmpty)
                            Padding(
                              padding: widget.inset.add(
                                const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: Text(
                                '往年今天还没有记录',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            )
                          else
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final room =
                                    constraints.maxWidth -
                                    widget.inset.horizontal;
                                // Narrow shelves show one card and a peek of the
                                // next, snapping card by card.
                                final snap = room < AppTokens.compact;
                                final width = snap
                                    ? room * .86
                                    : math.min(300.0, room);
                                // The endpoint supplies at most eight history items,
                                // so equal heights may measure every card.
                                return SingleChildScrollView(
                                  // This shelf must not restore the page's vertical offset.
                                  key: const PageStorageKey(
                                    'today-history-shelf',
                                  ),
                                  controller: _scroll,
                                  scrollDirection: Axis.horizontal,
                                  padding: widget.inset,
                                  physics: snap
                                      ? _SnapPhysics(width + 12)
                                      : null,
                                  child: IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (final (index, post)
                                            in visible.items.indexed) ...[
                                          if (index > 0)
                                            const SizedBox(width: 12),
                                          SizedBox(
                                            width: width,
                                            child: DynamicCard(
                                              key: ValueKey(post.identity),
                                              post: post,
                                              historyPreview: true,
                                              returnTo: ReturnTarget.today,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              : posts.isLoading
              ? Padding(
                  padding: widget.inset,
                  child: const AppLoading.cards(itemCount: 2),
                )
              : Padding(
                  padding: widget.inset,
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: AppError(
                      compact: true,
                      message: posts.error is ApiFailure
                          ? (posts.error as ApiFailure).message
                          : '内容加载失败',
                      failure: posts.error is ApiFailure
                          ? posts.error as ApiFailure
                          : null,
                      onRetry: () => ref.invalidate(onThisDayProvider),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Settles a drag on the nearest card, like a page view with a peek.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics(this.extent, {super.parent});
  final double extent;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(extent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    var card = position.pixels / extent;
    if (velocity < -tolerance.velocity) {
      card -= .5;
    } else if (velocity > tolerance.velocity) {
      card += .5;
    }
    final target = (card.roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}
