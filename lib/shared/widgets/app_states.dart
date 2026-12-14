import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_tokens.dart';
import '../../core/network/api_failure.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_motion.dart';
import 'glass/app_glass_scope.dart';
import 'member_tone.dart';
import 'retry_button.dart';

enum AppLoadingVariant { spinner, list, cards, masonry, section, box, inline }

/// Unified loading placeholder.
/// `const AppLoading()` renders a centered spinner, `.inline()` renders a
/// compact spinner for busy buttons, and `.list()`, `.cards()`, `.masonry()`,
/// `.section()`, and `.box()` render shimmer skeleton blocks (falling back to a
/// static surface tone when animations are disabled). Page-level variants stay
/// transparent for [AppTokens.loadingDelay] before fading in; `.inline()` shows
/// immediately.
class AppLoading extends StatelessWidget {
  const AppLoading({
    super.key,
    this.variant = AppLoadingVariant.spinner,
    this.itemCount = 4,
    this.width,
    this.height,
    this.radius,
    this.color,
    this.value,
  });

  const AppLoading.list({super.key, this.itemCount = 5})
    : variant = AppLoadingVariant.list,
      width = null,
      height = null,
      radius = null,
      color = null,
      value = null;

  const AppLoading.cards({super.key, this.itemCount = 3})
    : variant = AppLoadingVariant.cards,
      width = null,
      height = null,
      radius = null,
      color = null,
      value = null;

  const AppLoading.masonry({super.key, this.itemCount = 6})
    : variant = AppLoadingVariant.masonry,
      width = null,
      height = null,
      radius = null,
      color = null,
      value = null;

  const AppLoading.section({super.key, this.height = 120})
    : variant = AppLoadingVariant.section,
      itemCount = 1,
      width = null,
      radius = null,
      color = null,
      value = null;

  const AppLoading.box({
    super.key,
    this.width,
    required double this.height,
    this.radius,
  }) : variant = AppLoadingVariant.box,
       itemCount = 1,
       color = null,
       value = null;

  const AppLoading.inline({super.key, double size = 18, this.color, this.value})
    : variant = AppLoadingVariant.inline,
      itemCount = 1,
      width = size,
      height = size,
      radius = null;

  final AppLoadingVariant variant;
  final int itemCount;
  final double? width;
  final double? height;
  final double? radius;
  final Color? color;
  final double? value;

  static final Animatable<double> _shimmerTween = Tween<double>(
    begin: -1.2,
    end: 2.2,
  );
  static const Duration _shimmerDuration = Duration(milliseconds: 1400);

  bool _canAnimate(BuildContext context) =>
      AppGlassScope.of(context).canAnimate &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  Widget build(BuildContext context) {
    switch (variant) {
      case AppLoadingVariant.spinner:
        return _DelayedFadeIn(
          child: Center(child: CircularProgressIndicator(color: color)),
        );
      case AppLoadingVariant.inline:
        final dim = width ?? height ?? 18;
        return SizedBox(
          width: dim,
          height: height ?? dim,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: color,
            value: value,
          ),
        );
      case AppLoadingVariant.list:
      case AppLoadingVariant.cards:
      case AppLoadingVariant.masonry:
      case AppLoadingVariant.section:
      case AppLoadingVariant.box:
        final animate = _canAnimate(context);
        return _DelayedFadeIn(
          child: Semantics(
            label: '正在加载',
            excludeSemantics: true,
            child: RepeatingAnimationBuilder<double>(
              animatable: _shimmerTween,
              duration: _shimmerDuration,
              paused: !animate,
              builder: (context, sweep, _) {
                final phase = animate ? sweep : null;
                return switch (variant) {
                  AppLoadingVariant.list => _buildListSkeleton(context, phase),
                  AppLoadingVariant.cards => _buildCardsSkeleton(
                    context,
                    phase,
                  ),
                  AppLoadingVariant.masonry => _buildMasonrySkeleton(
                    context,
                    phase,
                  ),
                  AppLoadingVariant.section => _buildSectionSkeleton(
                    context,
                    phase,
                  ),
                  AppLoadingVariant.box => _SkeletonBone(
                    width: width ?? double.infinity,
                    height: height ?? 48,
                    radius: radius ?? AppTokens.controlRadius,
                    phase: phase,
                  ),
                  AppLoadingVariant.spinner ||
                  AppLoadingVariant.inline => const SizedBox.shrink(),
                };
              },
            ),
          ),
        );
    }
  }

  Widget _buildListSkeleton(BuildContext context, double? phase) {
    final colors = Theme.of(context).colorScheme;
    final count = math.max(1, itemCount);
    const titleFactors = [0.58, 0.46, 0.66, 0.52, 0.62];
    const subFactors = [0.36, 0.42, 0.30, 0.38, 0.34];

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: AppTokens.rowInset.left + 32 + AppTokens.rowLeadingGap,
                color: colors.outlineVariant,
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Row(
                  children: [
                    _SkeletonBone(
                      width: 32,
                      height: 32,
                      radius: AppTokens.smallRadius,
                      phase: phase,
                    ),
                    const SizedBox(width: AppTokens.rowLeadingGap),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: titleFactors[i % titleFactors.length],
                            child: _SkeletonBone(
                              height: 14,
                              radius: AppTokens.nestedThumbRadius,
                              phase: phase,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FractionallySizedBox(
                            widthFactor: subFactors[i % subFactors.length],
                            child: _SkeletonBone(
                              height: 10,
                              radius: AppTokens.nestedThumbRadius,
                              phase: phase,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _SkeletonBone(
                      width: 28,
                      height: 12,
                      radius: AppTokens.nestedThumbRadius,
                      phase: phase,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardsSkeleton(BuildContext context, double? phase) {
    final count = math.max(1, itemCount);
    const bodyFactors = [0.88, 0.72, 0.92];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: AppTokens.itemGap),
          AppCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _SkeletonBone(
                      width: 34,
                      height: 34,
                      radius: AppTokens.pillRadius,
                      phase: phase,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: 0.42,
                            child: _SkeletonBone(
                              height: 13,
                              radius: AppTokens.nestedThumbRadius,
                              phase: phase,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FractionallySizedBox(
                            widthFactor: 0.26,
                            child: _SkeletonBone(
                              height: 10,
                              radius: AppTokens.nestedThumbRadius,
                              phase: phase,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SkeletonBone(
                  width: double.infinity,
                  height: 13,
                  radius: AppTokens.nestedThumbRadius,
                  phase: phase,
                ),
                const SizedBox(height: 8),
                FractionallySizedBox(
                  widthFactor: bodyFactors[i % bodyFactors.length],
                  child: _SkeletonBone(
                    height: 13,
                    radius: AppTokens.nestedThumbRadius,
                    phase: phase,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMasonrySkeleton(BuildContext context, double? phase) {
    final count = math.max(2, itemCount);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final columns = screenWidth >= AppTokens.expanded
        ? 3
        : screenWidth < 340
        ? 1
        : 2;
    const ratios = [4 / 5, 1.0, 3 / 4, 5 / 6, 4 / 5, 6 / 7];

    final colLists = List.generate(columns, (_) => <Widget>[]);
    for (var i = 0; i < count; i++) {
      final col = i % columns;
      if (colLists[col].isNotEmpty) {
        colLists[col].add(const SizedBox(height: AppTokens.itemGap));
      }
      colLists[col].add(
        AppCard(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: ratios[i % ratios.length],
                child: _SkeletonBone(
                  width: double.infinity,
                  height: double.infinity,
                  radius: AppShape.inner(AppTokens.cardRadius, 10),
                  phase: phase,
                ),
              ),
              const SizedBox(height: 10),
              FractionallySizedBox(
                widthFactor: i.isEven ? 0.78 : 0.62,
                child: _SkeletonBone(
                  height: 13,
                  radius: AppTokens.nestedThumbRadius,
                  phase: phase,
                ),
              ),
              const SizedBox(height: 6),
              FractionallySizedBox(
                widthFactor: 0.44,
                child: _SkeletonBone(
                  height: 10,
                  radius: AppTokens.nestedThumbRadius,
                  phase: phase,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var c = 0; c < columns; c++) ...[
          if (c > 0) const SizedBox(width: AppTokens.itemGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: colLists[c],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSectionSkeleton(BuildContext context, double? phase) {
    final targetHeight = math.max(76.0, height ?? 120.0);
    return SizedBox(
      height: targetHeight,
      width: double.infinity,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                _SkeletonBone(
                  width: 28,
                  height: 28,
                  radius: AppTokens.smallRadius,
                  phase: phase,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: 0.48,
                    child: _SkeletonBone(
                      height: 14,
                      radius: AppTokens.nestedThumbRadius,
                      phase: phase,
                    ),
                  ),
                ),
              ],
            ),
            _SkeletonBone(
              width: double.infinity,
              height: 12,
              radius: AppTokens.nestedThumbRadius,
              phase: phase,
            ),
            FractionallySizedBox(
              widthFactor: 0.68,
              child: _SkeletonBone(
                height: 12,
                radius: AppTokens.nestedThumbRadius,
                phase: phase,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps page-level loading placeholders transparent for
/// [AppTokens.loadingDelay] while preserving their layout box, then fades them
/// in over [AppTokens.controlMotion] (or reveals them immediately when
/// animations are disabled).
class _DelayedFadeIn extends StatefulWidget {
  const _DelayedFadeIn({required this.child});

  final Widget child;

  @override
  State<_DelayedFadeIn> createState() => _DelayedFadeInState();
}

class _DelayedFadeInState extends State<_DelayedFadeIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _opacity;
  Timer? _timer;
  var _instantReveal = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.controlMotion,
    );
    _opacity = CurvedAnimation(parent: _controller, curve: AppCurves.standard);
    _timer = Timer(AppTokens.loadingDelay, _reveal);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _instantReveal =
        appMotion(context, AppTokens.controlMotion) == Duration.zero;
    if (_instantReveal && _controller.isAnimating) {
      _controller.value = 1;
    }
  }

  void _reveal() {
    if (!mounted) return;
    if (_instantReveal) {
      _controller.value = 1;
    } else {
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}

class _SkeletonBone extends StatelessWidget {
  const _SkeletonBone({
    this.width,
    required this.height,
    required this.radius,
    required this.phase,
  });

  final double? width;
  final double height;
  final double radius;
  final double? phase;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final baseColor = dark
        ? colors.surfaceContainerHighest.withValues(alpha: .88)
        : colors.surfaceContainerHigh.withValues(alpha: .82);
    final peakColor = dark
        ? Color.lerp(baseColor, Colors.white, .12)!
        : Color.lerp(baseColor, Colors.white, .58)!;
    final side = highContrast
        ? BorderSide(color: colors.outlineVariant)
        : BorderSide.none;
    final shape = radius >= AppTokens.pillRadius
        ? StadiumBorder(side: side)
        : AppShape.border(radius, side: side);

    final sweep = phase;
    final decoration = sweep == null
        ? ShapeDecoration(color: baseColor, shape: shape)
        : ShapeDecoration(
            shape: shape,
            gradient: LinearGradient(
              begin: Alignment(sweep - 0.85, -0.15),
              end: Alignment(sweep + 0.85, 0.15),
              colors: [baseColor, peakColor, baseColor],
              stops: const [0.0, 0.5, 1.0],
            ),
          );

    return DecoratedBox(
      decoration: decoration,
      child: SizedBox(width: width, height: height),
    );
  }
}

/// Concise empty state: one icon badge, one sentence, and an optional labeled
/// [AppButton] (zero explanatory fine print by default per `AGENTS.md`).
class AppEmpty extends StatelessWidget {
  const AppEmpty({
    super.key,
    this.icon = AppIcons.empty,
    required this.title,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  factory AppEmpty.filtered({
    Key? key,
    required String noun,
    required bool filtered,
    required VoidCallback onClear,
    required VoidCallback onRefresh,
    String clearLabel = '清除条件',
  }) => filtered
      ? AppEmpty(
          key: key,
          icon: AppIcons.noResults,
          title: '没有符合条件的$noun',
          actionLabel: clearLabel,
          onAction: onClear,
        )
      : AppEmpty(
          key: key,
          icon: AppIcons.empty,
          title: '这里暂时还没有$noun',
          actionLabel: '刷新',
          onAction: onRefresh,
        );

  final IconData icon;
  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAction = onAction != null && actionLabel != null;
    final hasDetail = detail != null && detail!.isNotEmpty;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.cardPadding,
          vertical: 14,
        ),
        child: Row(
          children: [
            ToneBadge(icon: icon, member: '嘉然', size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyMedium),
                  if (hasDetail) ...[
                    const SizedBox(height: 2),
                    Text(detail!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            if (hasAction) ...[
              const SizedBox(width: 8),
              AppButton(
                tonal: true,
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToneBadge(icon: icon, member: '嘉然', size: 52),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (hasDetail) ...[
              const SizedBox(height: 4),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (hasAction) ...[
              const SizedBox(height: 16),
              AppButton(
                primary: true,
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Concise failure state: one icon badge, one sentence, and a cooldown-aware
/// labeled retry button via [RetryButton].
class AppError extends StatelessWidget {
  const AppError({
    super.key,
    this.icon = AppIcons.offline,
    required this.message,
    this.detail,
    this.failure,
    this.onRetry,
    this.retryLabel = '重试',
    this.compact = false,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final ApiFailure? failure;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDetail = detail != null && detail!.isNotEmpty;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.cardPadding,
          vertical: 14,
        ),
        child: Row(
          children: [
            ToneBadge(icon: icon, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: theme.textTheme.bodyMedium),
                  if (hasDetail) ...[
                    const SizedBox(height: 2),
                    Text(detail!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: 8),
              RetryButton(
                failure: failure,
                onRetry: onRetry,
                label: retryLabel,
              ),
            ],
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToneBadge(icon: icon, size: 52),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (hasDetail) ...[
              const SizedBox(height: 4),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              RetryButton(
                failure: failure,
                onRetry: onRetry,
                label: retryLabel,
                filled: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
