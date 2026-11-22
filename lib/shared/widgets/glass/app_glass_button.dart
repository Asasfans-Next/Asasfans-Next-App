import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../app_motion.dart';
import 'app_glass_scope.dart';
import 'app_glass_style.dart';
import 'app_glass_surface.dart';

class _AppGlassGroupScope extends InheritedWidget {
  const _AppGlassGroupScope({required this.slotSize, required super.child});

  final double slotSize;

  @override
  bool updateShouldNotify(_AppGlassGroupScope oldWidget) =>
      slotSize != oldWidget.slotSize;
}

class _AppGlassFloatingScope extends InheritedWidget {
  const _AppGlassFloatingScope({required super.child});

  @override
  bool updateShouldNotify(_AppGlassFloatingScope oldWidget) => false;
}

/// Groups adjacent floating controls onto ONE shared glass capsule so glass is
/// never stacked on glass. Empty [children] renders `SizedBox.shrink()`.
class AppGlassGroup extends StatelessWidget {
  const AppGlassGroup({
    super.key,
    required this.children,
    this.height = 44.0,
    this.spacing = 4.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 4),
  });

  final List<Widget> children;
  final double height;
  final double spacing;
  final EdgeInsetsGeometry padding;

  /// True when [context] is inside an [AppGlassGroup], so child controls
  /// render as inner capsule/circle slots instead of allocating nested glass.
  static bool isInside(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppGlassGroupScope>() != null;

  /// The inner slot size of the enclosing [AppGlassGroup], or null outside one.
  static double? slotSizeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppGlassGroupScope>()?.slotSize;

  /// Marks a floating chrome region (such as [AppPageBar]'s trailing actions)
  /// where standalone [AppButton]s outside an [AppGlassGroup] render as
  /// standalone [AppGlassButton] pills.
  static Widget floatingScope({required Widget child}) =>
      _AppGlassFloatingScope(child: child);

  /// True when [context] sits inside [floatingScope].
  static bool isFloatingStandalone(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppGlassFloatingScope>() !=
      null;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final slotSize = math.max(28.0, height - 8.0);
    final verticalInset = math.max(0.0, (height - slotSize) / 2.0);
    return _AppGlassGroupScope(
      slotSize: slotSize,
      child: AppGlassSurface(
        radius: height / 2,
        shape: const LiquidRoundedRectangle(borderRadius: AppTokens.pillRadius),
        solidShape: AppShape.pill,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: padding.add(
              EdgeInsets.symmetric(vertical: verticalInset),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: spacing,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating control over scrolling content or media (top bar back/actions,
/// image viewer buttons, fanart detail floating bar). Mirrors [AppButton]'s
/// three constructors. Degrades to a bordered solid pill/circle when
/// `!AppGlassScope.of(context).usesLiquid`. Touch hit target >= 48 on mobile.
class AppGlassButton extends StatelessWidget {
  const AppGlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.leading,
    this.tooltip,
    this.primary = false,
    this.selected = false,
    this.size = 44.0,
  }) : iconOnly = false;

  const AppGlassButton.icon({
    super.key,
    required this.onPressed,
    required Widget icon,
    required String this.tooltip,
    this.primary = false,
    this.selected = false,
    this.size = 44.0,
  }) : child = icon,
       leading = null,
       iconOnly = true;

  const AppGlassButton.withIcon({
    super.key,
    required this.onPressed,
    required Widget icon,
    required Widget label,
    this.tooltip,
    this.primary = false,
    this.selected = false,
    this.size = 44.0,
  }) : child = label,
       leading = icon,
       iconOnly = false;

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? leading;
  final String? tooltip;

  /// Deep-rose tinted primary floating CTA (at most one per screen).
  final bool primary;
  final bool selected;
  final bool iconOnly;
  final double size;

  /// Primary floating CTA foreground: white over deep rose guarantees >= 5.1:1
  /// in liquid mode (even over pure white) and 7.2:1 in solid fallback.
  static const Color primaryForeground = Colors.white;

  static Color primaryFill({required bool liquid}) =>
      liquid ? AppTheme.deepRose.withValues(alpha: .86) : AppTheme.deepRose;

  static Color selectedFill(Brightness brightness, {required bool liquid}) {
    final base = brightness == Brightness.dark
        ? AppTokens.selectedDark
        : AppTokens.selectedLight;
    return liquid ? base.withValues(alpha: .84) : base;
  }

  static Color selectedForeground(
    Brightness brightness, {
    required bool liquid,
  }) => brightness == Brightness.dark
      ? const Color(0xFFF6C7D6)
      : (liquid ? AppTheme.ink : AppTheme.deepRose);

  @override
  Widget build(BuildContext context) => _AppGlassButtonBody(
    onPressed: onPressed,
    leading: leading,
    tooltip: tooltip,
    primary: primary,
    selected: selected,
    iconOnly: iconOnly,
    size: size,
    child: child,
  );
}

class _AppGlassButtonBody extends StatefulWidget {
  const _AppGlassButtonBody({
    required this.onPressed,
    required this.child,
    required this.leading,
    required this.tooltip,
    required this.primary,
    required this.selected,
    required this.iconOnly,
    required this.size,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? leading;
  final String? tooltip;
  final bool primary;
  final bool selected;
  final bool iconOnly;
  final double size;

  @override
  State<_AppGlassButtonBody> createState() => _AppGlassButtonBodyState();
}

class _AppGlassButtonBodyState extends State<_AppGlassButtonBody> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;
  bool _showFocusHighlight = false;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void didUpdateWidget(_AppGlassButtonBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null && _pressed) {
      _pressed = false;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Widget _buildInnerContent(
    BuildContext context, {
    required Color foreground,
    required OutlinedBorder outlineShape,
    required bool enabled,
    required bool insideGroup,
    required Color focusRingColor,
  }) {
    final effectiveForeground = enabled
        ? foreground
        : foreground.withValues(alpha: .42);
    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontSize: 14,
      height: 1.25,
      fontWeight: widget.primary || widget.selected
          ? FontWeight.w600
          : FontWeight.w500,
      color: effectiveForeground,
    );

    final innerPadding = widget.iconOnly
        ? EdgeInsets.zero
        : EdgeInsetsDirectional.fromSTEB(
            widget.leading == null
                ? (insideGroup ? 12 : 16)
                : (widget.leading is Icon ? (insideGroup ? 10 : 14) : 6),
            4,
            insideGroup ? 12 : 16,
            4,
          );

    final Widget body = Padding(
      padding: innerPadding,
      child: DefaultTextStyle.merge(
        style: labelStyle ?? TextStyle(color: effectiveForeground),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: IconTheme.merge(
          data: IconThemeData(color: effectiveForeground, size: 20),
          child: widget.leading == null
              ? Center(widthFactor: 1, heightFactor: 1, child: widget.child)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconTheme.merge(
                      data: IconThemeData(
                        color: effectiveForeground,
                        size: 18,
                      ),
                      child: widget.leading!,
                    ),
                    const SizedBox(width: 6),
                    Flexible(child: widget.child),
                  ],
                ),
        ),
      ),
    );

    final highlightAlpha = !enabled
        ? 0.0
        : _pressed
        ? 0.16
        : _hovered
        ? 0.08
        : 0.0;
    final showRing = enabled && _showFocusHighlight;
    if (highlightAlpha == 0.0 && !showRing) return body;

    final overlayBase = foreground.computeLuminance() > 0.5
        ? Colors.white
        : Colors.black;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        color: highlightAlpha > 0
            ? overlayBase.withValues(alpha: highlightAlpha)
            : null,
        shape: outlineShape.copyWith(
          side: showRing
              ? BorderSide(color: focusRingColor, width: 2)
              : BorderSide.none,
        ),
      ),
      child: body,
    );
  }

  @override
  Widget build(BuildContext context) {
    final policy = AppGlassScope.of(context);
    final liquid = policy.usesLiquid;
    final canAnimate = policy.canAnimate;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brightness = colors.brightness;
    final highContrast = MediaQuery.highContrastOf(context);
    final enabled = widget.onPressed != null;
    final groupScope = context
        .dependOnInheritedWidgetOfExactType<_AppGlassGroupScope>();
    final insideGroup = groupScope != null;

    final Color foreground;
    if (widget.primary) {
      foreground = AppGlassButton.primaryForeground;
    } else if (widget.selected) {
      foreground = AppGlassButton.selectedForeground(
        brightness,
        liquid: liquid,
      );
    } else {
      foreground = AppGlassSurface.foregroundColor(brightness);
    }

    final OutlinedBorder outlineShape = widget.iconOnly
        ? AppShape.circle
        : AppShape.pill;
    final Color focusRingColor = widget.primary ? Colors.white : colors.primary;

    final innerContent = _buildInnerContent(
      context,
      foreground: foreground,
      outlineShape: outlineShape,
      enabled: enabled,
      insideGroup: insideGroup,
      focusRingColor: focusRingColor,
    );

    final scaledLabelHeight =
        MediaQuery.textScalerOf(context).scale(14) * 1.3 + 12;

    Widget visual;
    if (insideGroup) {
      final slotBase = math.min(widget.size, groupScope.slotSize);
      final slotHeight = widget.iconOnly
          ? slotBase
          : math.max(slotBase, scaledLabelHeight);
      final Color? slotFill = widget.primary
          ? AppGlassButton.primaryFill(liquid: liquid)
          : widget.selected
          ? AppGlassButton.selectedFill(brightness, liquid: liquid)
          : null;
      final BorderSide slotBorder = highContrast && slotFill != null
          ? BorderSide(color: colors.outline, width: 1.5)
          : BorderSide.none;
      final decoratedSlot = slotFill == null
          ? innerContent
          : DecoratedBox(
              decoration: ShapeDecoration(
                color: enabled ? slotFill : slotFill.withValues(alpha: .45),
                shape: outlineShape.copyWith(side: slotBorder),
              ),
              child: innerContent,
            );
      visual = widget.iconOnly
          ? SizedBox.square(dimension: slotBase, child: decoratedSlot)
          : ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: slotBase,
                minHeight: slotHeight,
              ),
              child: decoratedSlot,
            );
    } else {
      final visualHeight = widget.iconOnly
          ? widget.size
          : math.max(widget.size, scaledLabelHeight);
      final LiquidShape liquidShape = widget.iconOnly
          ? const LiquidOval()
          : const LiquidRoundedRectangle(borderRadius: AppTokens.pillRadius);

      final LiquidGlassSettings? glassSettings;
      final Color? solidColor;
      final Color? solidBorderColor;
      if (widget.primary) {
        final fill = AppGlassButton.primaryFill(liquid: true);
        glassSettings = AppGlassStyle.tintedSettings(
          brightness,
          enabled ? fill : fill.withValues(alpha: .50),
        );
        solidColor = enabled
            ? AppTheme.deepRose
            : AppTheme.deepRose.withValues(alpha: .48);
        solidBorderColor = highContrast
            ? colors.onSurface
            : (brightness == Brightness.dark
                  ? const Color(0xFFB46380)
                  : const Color(0xFF6E2E45));
      } else if (widget.selected) {
        final fill = AppGlassButton.selectedFill(brightness, liquid: true);
        glassSettings = AppGlassStyle.tintedSettings(
          brightness,
          enabled ? fill : fill.withValues(alpha: .50),
        );
        solidColor = enabled
            ? colors.primaryContainer
            : colors.primaryContainer.withValues(alpha: .55);
        solidBorderColor = highContrast
            ? colors.primary
            : AppTheme.dianaPink.withValues(
                alpha: brightness == Brightness.dark ? .55 : .85,
              );
      } else {
        glassSettings = null;
        solidColor = null;
        solidBorderColor = null;
      }

      final surface = AppGlassSurface(
        radius: visualHeight / 2,
        shape: liquidShape,
        solidShape: outlineShape,
        settings: glassSettings,
        solidColor: solidColor,
        solidBorderColor: solidBorderColor,
        foreground: foreground,
        child: widget.iconOnly
            ? SizedBox.square(dimension: widget.size, child: innerContent)
            : ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: widget.size,
                  minHeight: visualHeight,
                ),
                child: innerContent,
              ),
      );

      final touch = AppTokens.touch(context);
      final minHitWidth = touch ? math.max(widget.size, 48.0) : widget.size;
      final minHitHeight = touch ? math.max(visualHeight, 48.0) : visualHeight;
      visual = ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: minHitWidth,
          minHeight: minHitHeight,
        ),
        child: Center(widthFactor: 1, heightFactor: 1, child: surface),
      );
    }

    final scaledVisual = AnimatedScale(
      scale: enabled && _pressed && canAnimate ? 0.96 : 1.0,
      duration: canAnimate ? AppTokens.pressMotion : Duration.zero,
      curve: AppCurves.standard,
      child: visual,
    );

    final interactive = FocusableActionDetector(
      enabled: enabled,
      focusNode: _focusNode,
      includeFocusSemantics: false,
      mouseCursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onFocusChange: (value) {
        if (_focused != value) setState(() => _focused = value);
      },
      onShowFocusHighlight: (value) {
        if (_showFocusHighlight != value) {
          setState(() => _showFocusHighlight = value);
        }
      },
      onShowHoverHighlight: (value) {
        if (_hovered != value) setState(() => _hovered = value);
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: enabled ? widget.onPressed : null,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        child: scaledVisual,
      ),
    );

    if (widget.iconOnly) {
      return Semantics(
        container: true,
        button: true,
        enabled: enabled,
        focusable: enabled,
        focused: _focused,
        selected: widget.selected ? true : null,
        label: widget.tooltip,
        onTap: enabled ? widget.onPressed : null,
        child: Tooltip(
          message: widget.tooltip!,
          excludeFromSemantics: true,
          child: ExcludeSemantics(child: interactive),
        ),
      );
    }

    final withTooltip = widget.tooltip == null
        ? interactive
        : Tooltip(message: widget.tooltip!, child: interactive);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      focusable: enabled,
      focused: _focused,
      selected: widget.selected ? true : null,
      onTap: enabled ? widget.onPressed : null,
      child: withTooltip,
    );
  }
}
