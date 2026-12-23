import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_page_bar.dart';
import 'channel_tabs.dart';
import 'glass/app_glass_scope.dart';

/// A root page's own title, part of its content: it scrolls away with the
/// page instead of floating above it. Child pages keep [AppPageBar].
class RootHeading extends StatelessWidget {
  const RootHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.fadeOutOnScroll = false,
    this.inBar = false,
  });

  final String title;

  /// One line under the title; a widget, so a page can say what it holds
  /// ("今天 2 场安排") with emphasis of its own.
  final Object? subtitle;
  final List<Widget> actions;
  final bool fadeOutOnScroll;

  /// Beside the page bar's buttons, on their row: the list starts that much
  /// higher (`pageInsets(top: -AppPageBar.rowExtent)`).
  final bool inBar;

  static const double _defaultScrollFadeThreshold = 36.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontFamily: AppTheme.titleFamily,
    );
    final subtitle = this.subtitle;
    final subtitleStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Space-separated parts ("9月26日 星期六") wrap between each
        // other at large sizes, never inside one. The title is already
        // display size, so it grows less than body text does (as large
        // titles do on the platforms); everything else scales fully.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Semantics(
            header: true,
            label: title,
            excludeSemantics: true,
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                for (final (index, part) in title.split(' ').indexed)
                  Text(
                    part,
                    // The first part is the title; the rest qualify it.
                    style: index == 0
                        ? titleStyle
                        : titleStyle?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                  ),
              ],
            ),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          DefaultTextStyle.merge(
            style: subtitleStyle,
            child: subtitle is Widget
                ? subtitle
                : Text('$subtitle', style: subtitleStyle),
          ),
        ],
      ],
    );
    final Widget content;
    if (inBar) {
      content = Padding(
        padding: const EdgeInsets.only(
          top: AppPageBar.above,
          bottom: AppPageBar.below,
        ),
        child: Semantics(header: true, child: RootTitle(title)),
      );
    } else if (subtitle != null) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          ...actions,
        ],
      );
    } else {
      // The buttons sit beside the title while both fit on one line; with
      // large text they take a row of their own instead of squeezing it.
      content = SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 8,
          children: [
            heading,
            Wrap(children: actions),
          ],
        ),
      );
    }
    if (!fadeOutOnScroll) return content;
    return _RootHeadingScrollFade(
      threshold: _defaultScrollFadeThreshold,
      child: content,
    );
  }
}

class _RootHeadingScrollFade extends StatefulWidget {
  const _RootHeadingScrollFade({required this.threshold, required this.child});

  final double threshold;
  final Widget child;

  @override
  State<_RootHeadingScrollFade> createState() => _RootHeadingScrollFadeState();
}

class _RootHeadingScrollFadeState extends State<_RootHeadingScrollFade> {
  ScrollNotificationObserverState? _observer;
  double _offset = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final observer = ScrollNotificationObserver.maybeOf(context);
    if (observer != _observer) {
      _observer?.removeListener(_onScroll);
      _observer = observer?..addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    _observer?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;
    final next = math.max(0.0, metrics.pixels - metrics.minScrollExtent);
    final clamped = next.clamp(0.0, widget.threshold);
    if ((clamped - _offset).abs() < 0.5 &&
        clamped != 0.0 &&
        clamped != widget.threshold) {
      return;
    }
    if (clamped != _offset) {
      setState(() => _offset = clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAnimate =
        AppGlassScope.of(context).canAnimate &&
        !MediaQuery.disableAnimationsOf(context);
    final opacity = widget.threshold <= 0
        ? 0.0
        : canAnimate
        ? (1.0 - (_offset / widget.threshold)).clamp(0.0, 1.0)
        : (_offset >= widget.threshold ? 0.0 : 1.0);
    return Opacity(opacity: opacity, child: widget.child);
  }
}

/// A section title with an optional way to see all of it.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.caption,
    this.action,
    this.onAction,
    this.trailing = const [],
  });
  final String title;

  /// A quiet fact after the title: how many, or since when.
  final String? caption;

  /// Short label for the link to the full list, e.g. "日历".
  final String? action;
  final VoidCallback? onAction;

  /// Extra controls before the link (a sort menu, paging arrows).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = theme.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: title,
                  children: [
                    if (caption != null)
                      TextSpan(
                        text: '  $caption',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
                style: theme.textTheme.titleLarge,
              ),
            ),
          ),
          ...trailing,
          // At very large text the link keeps its target but not its words,
          // so the section title is not squeezed into a column.
          if (action != null &&
              onAction != null &&
              MediaQuery.textScalerOf(context).scale(1) >= 1.6)
            AppButton.icon(
              tooltip: action,
              onPressed: onAction,
              icon: Icon(
                AppIcons.disclosure,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else if (action != null && onAction != null)
            // The words end where the section does; the pill's own padding
            // is in the page margin.
            Transform.translate(
              offset: const Offset(14, 0),
              child: AppButton(
                onPressed: onAction,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(action!, style: link),
                    Icon(
                      AppIcons.disclosure,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
