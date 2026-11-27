// Reference integration: LoveIwara (MIT), see third_party/LoveIwara-LICENSE.
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_tokens.dart';
import '../app_motion.dart';
import 'app_glass_scope.dart';
import 'app_glass_style.dart';

/// One bounded chrome surface. The actual content is inside AdaptiveGlass,
/// matching the reference integration, rather than above an empty glass layer.
class AppGlassSurface extends StatefulWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.radius = 24,
    this.wash,
    this.shape,
    this.solidShape,
    this.settings,
    this.solidColor,
    this.solidBorderColor,
    this.foreground,
  });

  final Widget child;
  final double radius;

  /// Colour laid over the surface beneath its content, such as the playing
  /// song's. A new wash fades in over the old one.
  final Gradient? wash;

  /// Optional liquid geometry override (e.g. [LiquidOval] or stadium pill).
  /// Defaults to `LiquidRoundedSuperellipse(borderRadius: radius)`.
  final LiquidShape? shape;

  /// Optional solid-fallback border geometry (e.g. [CircleBorder] or [StadiumBorder]).
  final OutlinedBorder? solidShape;

  /// Optional glass settings override (such as deep-rose tinted primary CTA).
  final LiquidGlassSettings? settings;
  final Color? solidColor;
  final Color? solidBorderColor;
  final Color? foreground;

  static Color surfaceColor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF222225) : Colors.white;

  /// The [wash] of a panel of words: the page's own colour over most of the
  /// glass, so what is behind the panel stays behind what it says.
  static Gradient backing(ColorScheme colors) {
    final color = colors.surface.withValues(alpha: .78);
    return LinearGradient(colors: [color, color]);
  }

  static Color foregroundColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFFF1F0F3)
      : const Color(0xFF25252B);

  @override
  State<AppGlassSurface> createState() => _AppGlassSurfaceState();
}

class _AppGlassSurfaceState extends State<AppGlassSurface> {
  // Material changes reparent this subtree rather than recreating its form,
  // focus or scroll state. There is only one mounted copy of the content.
  final contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      final liquid = AppGlassScope.of(context).usesLiquid;
      final brightness = Theme.of(context).brightness;
      final highContrast = MediaQuery.highContrastOf(context);
      final foreground =
          widget.foreground ?? AppGlassSurface.foregroundColor(brightness);
      final keyed = KeyedSubtree(
        key: contentKey,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: widget.child,
          ),
        ),
      );
      // The liquid shape clips its child already; the solid one does not.
      Widget washed(BorderRadius? corners) => widget.wash == null
          ? keyed
          : AnimatedContainer(
              duration: appMotion(context, AppTokens.controlMotion),
              decoration: BoxDecoration(
                gradient: widget.wash,
                borderRadius: corners,
              ),
              child: keyed,
            );
      if (liquid) {
        final content = washed(null);
        final shadows = AppGlassStyle.shadows(brightness);
        final decoration = ShapeDecoration(
          shape: widget.solidShape ?? AppShape.border(widget.radius),
          shadows: shadows,
        );
        return DecoratedBox(
          decoration: decoration,
          child: AdaptiveGlass(
            quality: AppGlassStyle.qualityOf(context),
            shape:
                widget.shape ??
                LiquidRoundedSuperellipse(borderRadius: widget.radius),
            settings: widget.settings ?? AppGlassStyle.settings(brightness),
            clipExpansion: const EdgeInsets.all(16),
            child: content,
          ),
        );
      }
      // Clear mode is an ordinary solid control that still reads as floating.
      final borderColor =
          widget.solidBorderColor ??
          (highContrast
              ? Theme.of(context).colorScheme.outline
              : (brightness == Brightness.dark
                    ? const Color(0xFF38363E)
                    : const Color(0xFFE2DFE6)));
      final borderWidth = highContrast ? 1.5 : 1.0;
      final effectiveShape =
          (widget.solidShape ?? AppShape.border(widget.radius)).copyWith(
            side: BorderSide(color: borderColor, width: borderWidth),
          );
      final content = InheritedGlassSurfaceStyle(
        surfaceStyle: GlassSurfaceStyle.solid,
        child: washed(BorderRadius.circular(widget.radius)),
      );
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: widget.solidColor ?? AppGlassSurface.surfaceColor(brightness),
          shape: effectiveShape,
          shadows: AppGlassStyle.shadows(brightness),
        ),
        child: content,
      );
    },
  );
}
