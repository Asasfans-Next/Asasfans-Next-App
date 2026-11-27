import 'package:flutter/material.dart';

import '../../../app/theme/app_tokens.dart';
import '../app_motion.dart';
import 'app_glass_scope.dart';

enum AppScrollEdgeSide { top, bottom }

/// Scroll-under edge veil behind floating top and bottom chrome.
/// Renders a lightweight linear page-color gradient with zero backdrop
/// sampling, always wrapped in [IgnorePointer].
class AppScrollEdge extends StatelessWidget {
  const AppScrollEdge({
    super.key,
    required this.side,
    required this.extent,
    this.visible = true,
    this.color,
  });

  final AppScrollEdgeSide side;
  final double extent;
  final bool visible;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (extent <= 0) {
      return const IgnorePointer(child: SizedBox.shrink());
    }

    final canAnimate =
        AppGlassScope.of(context).canAnimate &&
        !MediaQuery.disableAnimationsOf(context);
    final duration = canAnimate ? AppTokens.controlMotion : Duration.zero;
    final baseColor = color ?? Theme.of(context).scaffoldBackgroundColor;
    final isTop = side == AppScrollEdgeSide.top;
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
}
