import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_tokens.dart';
import '../app_motion.dart';
import 'app_glass_scope.dart';
import 'glass_policy.dart';

enum AppScrollEdgeSide { top, bottom }

/// Scroll-under edge veil behind floating top/bottom chrome.
/// Uses progressive blur + subtle page tint when `AppGlassScope.of(context).usesLiquid`
/// (activated in Wave 1.9; Wave 1 & solid mode render the clean linear page-color
/// gradient with zero backdrop sampling). Always wrapped in `IgnorePointer`.
class AppScrollEdge extends StatelessWidget {
  const AppScrollEdge({
    super.key,
    required this.side,
    required this.extent,
    this.visible = true,
    this.color,
    this.progressiveBlur,
  });

  /// Wave 1 keeps `false` so existing baseline pages retain their clean linear
  /// page-color gradient; flipped to `true` in Wave 1.9.
  static const bool defaultProgressiveBlur = false;

  final AppScrollEdgeSide side;
  final double extent;
  final bool visible;
  final Color? color;

  /// Optional override (for galleries and Wave 1.9 comparisons). When null,
  /// uses [defaultProgressiveBlur]. Still degrades to the solid linear gradient
  /// whenever `!AppGlassScope.of(context).usesLiquid`.
  final bool? progressiveBlur;

  @override
  Widget build(BuildContext context) {
    if (extent <= 0) {
      return const IgnorePointer(child: SizedBox.shrink());
    }

    final policy = AppGlassScope.of(context);
    final duration = policy.canAnimate
        ? AppTokens.controlMotion
        : Duration.zero;
    final baseColor = color ?? Theme.of(context).scaffoldBackgroundColor;
    final isTop = side == AppScrollEdgeSide.top;
    final useBlur =
        (progressiveBlur ?? defaultProgressiveBlur) && policy.usesLiquid;

    if (!useBlur) {
      final gradient = isTop
          ? LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.58, 1.0],
              colors: [
                baseColor.withValues(alpha: .95),
                baseColor.withValues(alpha: .82),
                baseColor.withValues(alpha: 0),
              ],
            )
          : LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              stops: const [0.0, 0.55, 1.0],
              colors: [
                baseColor.withValues(alpha: .78),
                baseColor.withValues(alpha: .42),
                baseColor.withValues(alpha: 0),
              ],
            );

      return IgnorePointer(
        child: SizedBox(
          width: double.infinity,
          height: extent,
          child: AnimatedOpacity(
            opacity: visible ? 1.0 : 0.0,
            duration: duration,
            curve: AppCurves.standard,
            child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
          ),
        ),
      );
    }

    final maxSigma = policy.glassTier == GlassTier.premium ? 18.0 : 14.0;
    return IgnorePointer(
      child: SizedBox(
        width: double.infinity,
        height: extent,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: visible ? 1.0 : 0.0),
          duration: duration,
          curve: AppCurves.standard,
          builder: (context, progress, _) {
            if (progress <= 0.0) {
              return const SizedBox.expand();
            }
            final veil = isTop
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.55, 1.0],
                    colors: [
                      baseColor.withValues(alpha: .54 * progress),
                      baseColor.withValues(alpha: .24 * progress),
                      baseColor.withValues(alpha: 0),
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: const [0.0, 0.55, 1.0],
                    colors: [
                      baseColor.withValues(alpha: .48 * progress),
                      baseColor.withValues(alpha: .20 * progress),
                      baseColor.withValues(alpha: 0),
                    ],
                  );
            return Stack(
              fit: StackFit.expand,
              children: [
                ProgressiveBlur(
                  maxSigma: maxSigma * progress,
                  falloff: 1.6,
                  direction: isTop
                      ? ProgressiveBlurDirection.topToBottom
                      : ProgressiveBlurDirection.bottomToTop,
                ),
                DecoratedBox(decoration: BoxDecoration(gradient: veil)),
              ],
            );
          },
        ),
      ),
    );
  }
}
