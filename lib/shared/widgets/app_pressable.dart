import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme/app_tokens.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'glass/app_glass_scope.dart';

/// Shared interactive surface replacing `InkWell` across cards, rows, and
/// custom regions: zero Material ink splash, press-in scale (`0.97` + subtle
/// dim in 120ms), spring release via [AppSprings.snappy], desktop hover plate,
/// and traditional keyboard focus ring (`FocusHighlightMode.traditional`).
class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onLongPressAt,
    this.onSecondaryTap,
    this.onSecondaryTapAt,
    this.onHover,
    this.onHighlightChanged,
    this.onFocusChange,
    this.shape,
    this.radius,
    this.pressScale = 0.97,
    this.enableHoverPlate = true,
    this.enableFocusRing = true,
    this.focusNode,
    this.canRequestFocus = true,
    this.semanticLabel,
    this.selected,
    this.hapticOnTap = false,
    this.hapticOnLongPress = true,
    this.hitTestBehavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Long-press callback receiving global pointer position (for context menus).
  final ValueChanged<Offset>? onLongPressAt;
  final VoidCallback? onSecondaryTap;

  /// Right-click callback receiving global pointer position (for context menus).
  final ValueChanged<Offset>? onSecondaryTapAt;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onHighlightChanged;
  final ValueChanged<bool>? onFocusChange;
  final ShapeBorder? shape;
  final double? radius;

  /// Set to `1.0` to disable scale-on-press (e.g., tall reading prose).
  final double pressScale;
  final bool enableHoverPlate;
  final bool enableFocusRing;
  final FocusNode? focusNode;
  final bool canRequestFocus;
  final String? semanticLabel;
  final bool? selected;
  final bool hapticOnTap;
  final bool hapticOnLongPress;
  final HitTestBehavior hitTestBehavior;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController =
      AnimationController.unbounded(value: 0, vsync: this);
  bool _hovered = false;
  bool _pressed = false;
  bool _showFocusHighlight = false;
  bool _longPressHolding = false;
  Offset? _lastLongPressGlobal;

  bool get _hasPrimaryAction => widget.onTap != null;
  bool get _hasLongPress =>
      widget.onLongPress != null || widget.onLongPressAt != null;
  bool get _hasSecondaryTap =>
      widget.onSecondaryTap != null || widget.onSecondaryTapAt != null;
  bool get _interactive =>
      _hasPrimaryAction || _hasLongPress || _hasSecondaryTap;

  bool _canAnimate(BuildContext context) =>
      AppGlassScope.of(context).canAnimate &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(AppPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_interactive && (_pressed || _hovered || _longPressHolding)) {
      _longPressHolding = false;
      if (_hovered) {
        _hovered = false;
        widget.onHover?.call(false);
      }
      if (_pressed) {
        _pressed = false;
        widget.onHighlightChanged?.call(false);
      }
      _pressController.stop();
      _pressController.value = 0;
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _setPressed(bool next) {
    if (_pressed == next) return;
    _pressed = next;
    widget.onHighlightChanged?.call(next);
    if (!mounted) return;
    if (next) {
      if (!_canAnimate(context)) {
        _pressController.stop();
        _pressController.value = 1;
      } else {
        unawaited(
          _pressController.animateTo(
            1,
            duration: AppTokens.pressMotion,
            curve: AppCurves.standard,
          ),
        );
      }
    } else {
      unawaited(
        _pressController.springTo(context, 0, spring: AppSprings.snappy),
      );
    }
  }

  Offset _centerGlobal() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(renderObject.size.center(Offset.zero));
    }
    return Offset.zero;
  }

  void _triggerTap() {
    if (widget.onTap == null) return;
    if (widget.hapticOnTap) {
      unawaited(AppHaptics.selection(context));
    }
    widget.onTap!();
  }

  void _triggerLongPress(Offset globalPosition) {
    if (!_hasLongPress) return;
    if (widget.hapticOnLongPress) {
      unawaited(AppHaptics.medium(context));
    }
    widget.onLongPress?.call();
    widget.onLongPressAt?.call(globalPosition);
  }

  void _handleKeyboardActivate() {
    if (_hasPrimaryAction) {
      _triggerTap();
    } else if (_hasLongPress) {
      _triggerLongPress(_centerGlobal());
    }
  }

  ShapeBorder _resolveShape() {
    if (widget.shape != null) return widget.shape!;
    if (widget.radius != null) return AppShape.border(widget.radius!);
    return AppShape.control;
  }

  ShapeBorder _withFocusRing(ShapeBorder base, Color ringColor) {
    if (base is OutlinedBorder) {
      return base.copyWith(side: BorderSide(color: ringColor, width: 2));
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final interactive = _interactive;
    final canFocus = interactive && widget.canRequestFocus;
    final resolvedShape = _resolveShape();

    Widget content = AnimatedBuilder(
      animation: _pressController,
      child: widget.child,
      builder: (context, child) {
        final rawPress = _pressController.value;
        final clampedPress = rawPress.clamp(0.0, 1.0);
        final scale = interactive && widget.pressScale != 1.0
            ? 1.0 - (1.0 - widget.pressScale) * rawPress
            : 1.0;

        final hoverAlpha = interactive && widget.enableHoverPlate && _hovered
            ? (dark ? 0.06 : 0.04)
            : 0.0;
        final dimAlpha =
            interactive && widget.enableHoverPlate && clampedPress > 0
            ? (dark ? 0.10 : 0.06) * clampedPress
            : 0.0;
        final showRing =
            interactive && widget.enableFocusRing && _showFocusHighlight;

        final fgShape = showRing
            ? _withFocusRing(resolvedShape, colors.primary)
            : resolvedShape;

        // Keep an identical wrapper chain across rest, press, hover, and focus
        // so child subtrees (FocusNodes, Heroes, inputs) never remount.
        return Transform.scale(
          scale: scale,
          child: CustomPaint(
            foregroundPainter: showRing && resolvedShape is! OutlinedBorder
                ? _ShapeStrokePainter(
                    shape: resolvedShape,
                    color: colors.primary,
                    textDirection: Directionality.maybeOf(context),
                  )
                : null,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                color: dimAlpha > 0
                    ? colors.onSurface.withValues(alpha: dimAlpha)
                    : null,
                shape: fgShape,
              ),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: hoverAlpha > 0
                      ? colors.onSurface.withValues(alpha: hoverAlpha)
                      : null,
                  shape: resolvedShape,
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );

    content = GestureDetector(
      behavior: interactive
          ? widget.hitTestBehavior
          : HitTestBehavior.deferToChild,
      onTapDown: _hasPrimaryAction ? (_) => _setPressed(true) : null,
      onTapUp: _hasPrimaryAction ? (_) => _setPressed(false) : null,
      onTapCancel: _hasPrimaryAction
          ? () {
              if (!_longPressHolding) _setPressed(false);
            }
          : null,
      onTap: _hasPrimaryAction ? _triggerTap : null,
      onLongPressDown: _hasLongPress
          ? (_) {
              _longPressHolding = true;
              _setPressed(true);
            }
          : null,
      onLongPressStart: _hasLongPress
          ? (details) => _lastLongPressGlobal = details.globalPosition
          : null,
      onLongPress: _hasLongPress
          ? () {
              final pos = _lastLongPressGlobal ?? _centerGlobal();
              _lastLongPressGlobal = null;
              _longPressHolding = false;
              _setPressed(false);
              _triggerLongPress(pos);
            }
          : null,
      onLongPressEnd: _hasLongPress
          ? (_) {
              _longPressHolding = false;
              _setPressed(false);
            }
          : null,
      onLongPressCancel: _hasLongPress
          ? () {
              _longPressHolding = false;
              _setPressed(false);
            }
          : null,
      onSecondaryTapUp: _hasSecondaryTap
          ? (details) {
              widget.onSecondaryTap?.call();
              widget.onSecondaryTapAt?.call(details.globalPosition);
            }
          : null,
      child: content,
    );

    content = MouseRegion(
      cursor: interactive && _hasPrimaryAction
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: interactive
          ? (_) {
              if (!_hovered) {
                setState(() => _hovered = true);
                widget.onHover?.call(true);
              }
            }
          : null,
      onExit: interactive
          ? (_) {
              if (_hovered) {
                setState(() => _hovered = false);
                widget.onHover?.call(false);
              }
            }
          : null,
      child: FocusableActionDetector(
        enabled: canFocus,
        focusNode: widget.focusNode,
        onShowFocusHighlight: canFocus
            ? (show) {
                if (_showFocusHighlight != show) {
                  setState(() => _showFocusHighlight = show);
                }
              }
            : null,
        onFocusChange: canFocus ? widget.onFocusChange : null,
        actions: canFocus
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    _handleKeyboardActivate();
                    return null;
                  },
                ),
                ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                  onInvoke: (_) {
                    _handleKeyboardActivate();
                    return null;
                  },
                ),
              }
            : null,
        child: content,
      ),
    );

    if (widget.semanticLabel == null && widget.selected == null) {
      return content;
    }

    return Semantics(
      label: widget.semanticLabel,
      selected: widget.selected,
      button: widget.semanticLabel != null && _hasPrimaryAction ? true : null,
      child: content,
    );
  }
}

class _ShapeStrokePainter extends CustomPainter {
  const _ShapeStrokePainter({
    required this.shape,
    required this.color,
    required this.textDirection,
  });

  final ShapeBorder shape;
  final Color color;
  final TextDirection? textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getOuterPath(
      Offset.zero & size,
      textDirection: textDirection,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ShapeStrokePainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.color != color ||
      oldDelegate.textDirection != textDirection;
}
