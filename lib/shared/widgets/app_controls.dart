import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/app_tokens.dart';
import '../theme/app_icons.dart';
import 'app_dialog.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'glass/app_glass_button.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_glass_style.dart';
import 'glass/app_glass_surface.dart';

bool _canAnimate(BuildContext context) =>
    AppGlassScope.of(context).canAnimate &&
    !MediaQuery.disableAnimationsOf(context);

/// Ordinary page actions. Every control is a pill, or a circle when it is
/// only an icon; containers (cards, menus, panels) keep rounded corners, so
/// what can be pressed reads apart from what holds content. Four kinds:
/// [primary] (solid deep rose, at most one per area), [selected] (a choice
/// that is on: pink tint), [tonal] (a choice that is off, or a secondary
/// action: grey tint) and plain (text or icon on the surface beneath).
///
/// Material and geometry are independent: repeated controls never allocate
/// glass layers, even when navigation uses glass.
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.selected = false,
    this.primary = false,
    this.tooltip,
    this.leading,
    this.filled = false,
    this.tonal = false,
  }) : iconOnly = false;

  const AppButton.icon({
    super.key,
    required this.onPressed,
    required Widget icon,
    required this.tooltip,
    this.selected = false,
    this.filled = false,
    this.tonal = false,
  }) : child = icon,
       leading = null,
       iconOnly = true,
       primary = false;

  const AppButton.withIcon({
    super.key,
    required this.onPressed,
    required Widget icon,
    required Widget label,
    this.selected = false,
    this.primary = false,
    this.tooltip,
    this.filled = false,
    this.tonal = false,
  }) : child = label,
       leading = icon,
       iconOnly = false;

  final Widget? leading;
  final VoidCallback? onPressed;
  final Widget child;
  final bool selected;

  /// The one action an area leads with: solid deep rose (Diana pink in
  /// dark mode).
  final bool primary;
  final String? tooltip;
  final bool iconOnly;

  /// Sits beside a search field: the field's fill and height.
  final bool filled;

  /// One of a set of options, or a secondary action: a quiet fill while
  /// unselected, so it reads as a button rather than loose words.
  final bool tonal;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton>
    with SingleTickerProviderStateMixin {
  late final WidgetStatesController _states = WidgetStatesController()
    ..addListener(_handleStatesChanged);
  late final AnimationController _pressController =
      AnimationController.unbounded(value: 0, vsync: this);
  bool _pressed = false;

  void _handleStatesChanged() {
    final nextPressed =
        widget.onPressed != null && _states.value.contains(WidgetState.pressed);
    if (_pressed == nextPressed) return;
    _pressed = nextPressed;
    if (!mounted) return;
    if (nextPressed) {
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

  @override
  void didUpdateWidget(AppButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null && _pressed) {
      _pressed = false;
      _pressController.stop();
      _pressController.value = 0;
    }
  }

  @override
  void dispose() {
    _states
      ..removeListener(_handleStatesChanged)
      ..dispose();
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insideGlassGroup = AppGlassGroup.isInside(context);
    final floatingStandalone =
        !insideGlassGroup && AppGlassGroup.isFloatingStandalone(context);
    if (insideGlassGroup || floatingStandalone) {
      if (widget.iconOnly && widget.tooltip != null) {
        return AppGlassButton.icon(
          onPressed: widget.onPressed,
          icon: widget.child,
          tooltip: widget.tooltip!,
          primary: widget.primary,
          selected: widget.selected,
        );
      }
      if (!widget.iconOnly && widget.leading != null) {
        return AppGlassButton.withIcon(
          onPressed: widget.onPressed,
          icon: widget.leading!,
          label: widget.child,
          tooltip: widget.tooltip,
          primary: widget.primary,
          selected: widget.selected,
        );
      }
      if (!widget.iconOnly) {
        return AppGlassButton(
          onPressed: widget.onPressed,
          tooltip: widget.tooltip,
          primary: widget.primary,
          selected: widget.selected,
          child: widget.child,
        );
      }
    }

    final colors = Theme.of(context).colorScheme;
    final groupSlot = insideGlassGroup
        ? AppGlassGroup.slotSizeOf(context)
        : null;
    final target =
        groupSlot ??
        (widget.filled
            ? AppSegments.heightFor(context)
            : AppTokens.controlTarget(context));
    final background = widget.primary
        ? colors.primary
        : widget.selected
        ? colors.primaryContainer
        : insideGlassGroup
        ? Colors.transparent
        : widget.filled
        ? Theme.of(context).inputDecorationTheme.fillColor
        : widget.tonal
        ? colors.surfaceContainerHigh
        : Colors.transparent;
    final foreground = widget.primary
        ? colors.onPrimary
        : widget.selected
        ? colors.onPrimaryContainer
        : insideGlassGroup
        ? AppGlassSurface.foregroundColor(colors.brightness)
        : colors.onSurface;
    final baseStyle = TextButton.styleFrom(
      minimumSize: Size(target, target),
      // Desktop compact density would shrink the circle below the field.
      fixedSize: (widget.filled || insideGlassGroup) && widget.iconOnly
          ? Size.square(target)
          : null,
      visualDensity: widget.filled || insideGlassGroup
          ? VisualDensity.standard
          : null,
      padding: widget.iconOnly
          ? (insideGlassGroup ? EdgeInsets.zero : const EdgeInsets.all(4))
          // An avatar sits in the pill's rounded end; an icon a little in.
          : EdgeInsetsDirectional.fromSTEB(
              widget.leading == null ? 14 : (widget.leading is Icon ? 12 : 4),
              4,
              14,
              4,
            ),
      foregroundColor: foreground,
      backgroundColor: background,
      disabledForegroundColor: colors.onSurface.withValues(alpha: .38),
      disabledBackgroundColor: background == Colors.transparent
          ? Colors.transparent
          : colors.onSurface.withValues(alpha: .08),
      // From the theme, so labels keep its typeface and fallbacks.
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: 14,
        height: 1.3,
        fontWeight: widget.primary || widget.selected
            ? FontWeight.w600
            : FontWeight.w500,
      ),
      shape: widget.iconOnly ? AppShape.circle : AppShape.pill,
      splashFactory: NoSplash.splashFactory,
      // The theme's choice: padded (48 dp hit area around the 40 dp look)
      // on touch platforms, compact on pointer platforms, and compact where
      // a surrounding control is the touch surface (see ContentSearchControl).
      tapTargetSize: insideGlassGroup
          ? MaterialTapTargetSize.shrinkWrap
          : Theme.of(context).materialTapTargetSize,
      animationDuration: _canAnimate(context)
          ? AppTokens.pressMotion
          : Duration.zero,
    );
    final style = baseStyle.copyWith(
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return foreground.withValues(alpha: .10);
        }
        if (states.contains(WidgetState.hovered)) {
          return foreground.withValues(alpha: .06);
        }
        return Colors.transparent;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused) &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional) {
          return BorderSide(
            color: widget.primary ? colors.onSurface : colors.primary,
            width: 2,
          );
        }
        return null;
      }),
    );
    final inner = TextButton(
      statesController: _states,
      onPressed: widget.onPressed,
      style: style,
      child: IconTheme.merge(
        data: const IconThemeData(size: 20),
        child: widget.leading == null
            ? widget.child
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme.merge(
                    data: const IconThemeData(size: 18),
                    child: widget.leading!,
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: widget.child),
                ],
              ),
      ),
    );
    // Keep Transform.scale in the tree at v == 0 as well so TextButton never
    // remounts or loses its FocusNode across press transitions.
    final scaled = AnimatedBuilder(
      animation: _pressController,
      child: inner,
      builder: (context, child) {
        final v = _pressController.value;
        return Transform.scale(
          scale: !_pressed && v.abs() <= 1e-3 ? 1.0 : 1.0 - 0.03 * v,
          child: child,
        );
      },
    );
    return widget.tooltip == null
        ? scaled
        : Tooltip(message: widget.tooltip!, child: scaled);
  }
}

/// Selection choices share the ordinary action geometry, with explicit state.
class AppChoice extends StatelessWidget {
  const AppChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
  });
  final Widget label;
  final Widget? avatar;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: AppButton(
      selected: selected,
      tonal: true,
      leading: avatar,
      onPressed: onSelected == null
          ? null
          : () {
              unawaited(AppHaptics.selection(context));
              onSelected!(!selected);
            },
      child: label,
    ),
  );
}

class AppSegments<T> extends StatefulWidget {
  const AppSegments({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.glassDragThumb,
  });

  /// Dragging the thumb on standard/premium tiers morphs it into a slightly
  /// enlarged glass pill (Wave 1.9+, `docs/ui-overhaul.md` 3.5).
  static const bool useGlassDragThumb = true;

  final List<T> values;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool? glassDragThumb;

  static double heightFor(BuildContext context) => math.max(
    math.max(AppTokens.controlHeight, AppTokens.controlTarget(context)),
    MediaQuery.textScalerOf(context).scale(14) * 1.3 + 16,
  );

  @override
  State<AppSegments<T>> createState() => _AppSegmentsState<T>();
}

class _AppSegmentsState<T> extends State<AppSegments<T>>
    with TickerProviderStateMixin {
  late final AnimationController _thumbController =
      AnimationController.unbounded(
        value: _fractionFor(widget.selected),
        vsync: this,
      );
  late final AnimationController _dragController =
      AnimationController.unbounded(value: 0, vsync: this);
  bool _dragging = false;
  int _dragIndex = 0;

  double _fractionFor(T value) {
    final count = widget.values.length;
    if (count <= 1) return 0;
    final idx = widget.values.indexOf(value);
    return (idx < 0 ? 0 : idx) / (count - 1);
  }

  int _indexFromFraction(double fraction) {
    final count = widget.values.length;
    if (count <= 1) return 0;
    return (fraction * (count - 1)).round().clamp(0, count - 1);
  }

  @override
  void didUpdateWidget(AppSegments<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging &&
        (widget.selected != oldWidget.selected ||
            widget.values.length != oldWidget.values.length)) {
      unawaited(
        _thumbController.springTo(
          context,
          _fractionFor(widget.selected),
          spring: AppSprings.snappy,
        ),
      );
    }
  }

  @override
  void dispose() {
    _thumbController.dispose();
    _dragController.dispose();
    super.dispose();
  }

  void _handleDragStart(
    DragStartDetails details,
    double trackWidth,
    TextDirection direction,
  ) {
    if (widget.onChanged == null || widget.values.length <= 1) return;
    _dragging = true;
    _dragIndex = math.max(0, widget.values.indexOf(widget.selected));
    if (!_canAnimate(context)) {
      _dragController.stop();
      _dragController.value = 1;
    } else {
      unawaited(
        _dragController.animateTo(
          1,
          duration: AppTokens.pressMotion,
          curve: AppCurves.standard,
        ),
      );
    }
    _updateDragPosition(details.localPosition.dx, trackWidth, direction);
  }

  void _updateDragPosition(
    double localDx,
    double trackWidth,
    TextDirection direction,
  ) {
    final count = widget.values.length;
    if (count <= 1) return;
    final innerWidth = math.max(1.0, trackWidth - 8);
    final thumbWidth = innerWidth / count;
    final maxTravel = math.max(1.0, innerWidth - thumbWidth);
    final effectiveX = direction == TextDirection.rtl
        ? trackWidth - localDx
        : localDx;
    final fraction = ((effectiveX - 4 - thumbWidth / 2) / maxTravel).clamp(
      0.0,
      1.0,
    );
    _thumbController.stop();
    _thumbController.value = fraction;
    final nearest = _indexFromFraction(fraction);
    if (nearest != _dragIndex) {
      _dragIndex = nearest;
      unawaited(AppHaptics.selection(context));
    }
  }

  void _handleDragEnd(
    DragEndDetails details,
    double trackWidth,
    TextDirection direction,
  ) {
    if (!_dragging) return;
    _dragging = false;
    final count = widget.values.length;
    final innerWidth = math.max(1.0, trackWidth - 8);
    final thumbWidth = innerWidth / count;
    final maxTravel = math.max(1.0, innerWidth - thumbWidth);
    final rawVel = details.primaryVelocity ?? 0;
    final signedVel = direction == TextDirection.rtl ? -rawVel : rawVel;
    final normVel = signedVel / maxTravel;

    var targetIndex = _indexFromFraction(_thumbController.value);
    if (signedVel.abs() > 260) {
      targetIndex = (targetIndex + (signedVel > 0 ? 1 : -1)).clamp(
        0,
        count - 1,
      );
    }
    if (targetIndex != _dragIndex) {
      unawaited(AppHaptics.selection(context));
    }
    _thumbController
        .springTo(
          context,
          count <= 1 ? 0 : targetIndex / (count - 1),
          spring: AppSprings.snappy,
          velocity: normVel,
        )
        .whenCompleteOrCancel(() {
          // The choice was not taken: back to the one that is.
          if (!mounted ||
              _dragging ||
              widget.values.indexOf(widget.selected) == targetIndex) {
            return;
          }
          unawaited(
            _thumbController.springTo(
              context,
              _fractionFor(widget.selected),
              spring: AppSprings.snappy,
            ),
          );
        });
    unawaited(_dragController.springTo(context, 0, spring: AppSprings.snappy));
    final chosen = widget.values[targetIndex];
    if (chosen != widget.selected) {
      widget.onChanged?.call(chosen);
    }
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    unawaited(
      _thumbController.springTo(
        context,
        _fractionFor(widget.selected),
        spring: AppSprings.snappy,
      ),
    );
    unawaited(_dragController.springTo(context, 0, spring: AppSprings.snappy));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Measured in the face the labels are drawn in.
      final style = Theme.of(context).textTheme.labelLarge!.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w700,
      );
      var labelWidth = 0.0;
      for (final value in widget.values) {
        final painter = TextPainter(
          text: TextSpan(text: widget.labelOf(value), style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        labelWidth = math.max(labelWidth, painter.width);
        painter.dispose();
      }
      if (constraints.maxWidth < (labelWidth + 16) * widget.values.length + 8) {
        return AppButton(
          onPressed: widget.onChanged == null
              ? null
              : () async {
                  final choice = await showAppDialog<T>(
                    context,
                    builder: (dialogContext) => AppDialog(
                      maxWidth: 320,
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final value in widget.values)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: AppButton(
                                selected: value == widget.selected,
                                onPressed: () =>
                                    Navigator.pop(dialogContext, value),
                                child: Text(widget.labelOf(value)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (choice != null && context.mounted) {
                    if (choice != widget.selected) {
                      unawaited(AppHaptics.selection(context));
                    }
                    widget.onChanged?.call(choice);
                  }
                },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.labelOf(widget.selected)),
              const SizedBox(width: 8),
              const Icon(AppIcons.expand, size: 18),
            ],
          ),
        );
      }
      return _segments(context, constraints.maxWidth);
    },
  );

  Widget _segments(BuildContext context, double availableWidth) {
    final policy = AppGlassScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final direction = Directionality.of(context);
    final height = math.max(
      AppTokens.controlTarget(context),
      MediaQuery.textScalerOf(context).scale(14) * 1.3 + 16,
    );
    final hit = math.max(height, AppTokens.touchTarget(context));
    // From the theme, so the labels keep its typeface and fallbacks.
    final label = Theme.of(context).textTheme.labelLarge!;
    final selectedStyle = label.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: colors.primary,
    );
    final normalStyle = label.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: colors.onSurfaceVariant,
    );
    final duration = _canAnimate(context)
        ? AppTokens.controlMotion
        : Duration.zero;
    final dark = colors.brightness == Brightness.dark;
    final useGlassLift =
        widget.glassDragThumb ?? AppSegments.useGlassDragThumb;
    final thumbRadius = height / 2 - 4;

    Widget buildSolidThumb({bool lifted = false}) => DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? colors.surfaceContainerHighest
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(thumbRadius),
        border: lifted
            ? Border.all(color: colors.primary.withValues(alpha: .35))
            : null,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Color(lifted ? 0x26000000 : 0x1A000000),
                  blurRadius: lifted ? 6 : 3,
                  offset: Offset(0, lifted ? 2 : 1),
                ),
              ],
      ),
      child: const SizedBox.expand(),
    );

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final value in widget.values)
          Expanded(
            child: Semantics(
              selected: value == widget.selected,
              child: TextButton(
                onPressed: widget.onChanged == null
                    ? null
                    : () {
                        if (value != widget.selected) {
                          unawaited(AppHaptics.selection(context));
                        }
                        widget.onChanged!(value);
                      },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: AppShape.pill,
                  splashFactory: NoSplash.splashFactory,
                ),
                child: AnimatedDefaultTextStyle(
                  duration: duration,
                  curve: AppCurves.standard,
                  style: value == widget.selected ? selectedStyle : normalStyle,
                  child: Text(widget.labelOf(value)),
                ),
              ),
            ),
          ),
      ],
    );

    // Looks [height] tall; on touch the segments are hit across a 48 dp
    // band, as AppButton is, so the track sits centred in it.
    Widget control = SizedBox(
      height: hit,
      child: AnimatedBuilder(
        animation: Listenable.merge([_thumbController, _dragController]),
        builder: (context, _) {
          final t = widget.values.length <= 1 ? 0.5 : _thumbController.value;
          final dragLift = _dragController.value.clamp(0.0, 1.0);
          final showGlassThumb =
              useGlassLift && dragLift > 0.05 && policy.usesLiquid;
          final thumbScale = useGlassLift ? 1.0 + 0.06 * dragLift : 1.0;

          final Widget thumbBody = showGlassThumb
              ? AdaptiveGlass(
                  quality: AppGlassStyle.qualityOf(context),
                  shape: LiquidRoundedSuperellipse(borderRadius: thumbRadius),
                  settings: AppGlassStyle.settings(
                    colors.brightness,
                    shadow: true,
                  ),
                  child: const SizedBox.expand(),
                )
              : buildSolidThumb(lifted: useGlassLift && dragLift > 0.05);

          final alignedThumb = IgnorePointer(
            child: Align(
              alignment: AlignmentDirectional(-1 + 2 * t, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / math.max(1, widget.values.length),
                heightFactor: 1,
                child: thumbScale == 1.0
                    ? thumbBody
                    : Transform.scale(scale: thumbScale, child: thumbBody),
              ),
            ),
          );

          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: (hit - height) / 2),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(height / 2),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: alignedThumb,
                  ),
                ),
              ),
              row,
            ],
          );
        },
      ),
    );

    if (widget.onChanged != null && widget.values.length > 1) {
      control = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (details) =>
            _handleDragStart(details, availableWidth, direction),
        onHorizontalDragUpdate: (details) => _updateDragPosition(
          details.localPosition.dx,
          availableWidth,
          direction,
        ),
        onHorizontalDragEnd: (details) =>
            _handleDragEnd(details, availableWidth, direction),
        onHorizontalDragCancel: _handleDragCancel,
        child: control,
      );
    }

    return Opacity(opacity: widget.onChanged == null ? .5 : 1, child: control);
  }
}

/// Flutter's switch is value-controlled; persistence remains with the caller.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.capsuleStyle,
  });

  /// Wider capsule-thumb switch enabled by default (Wave 1.9+).
  static const bool useCapsuleSwitch = true;

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final bool? capsuleStyle;

  @override
  Widget build(BuildContext context) {
    if (capsuleStyle ?? useCapsuleSwitch) {
      return _CapsuleAppSwitch(
        value: value,
        onChanged: onChanged,
        label: label,
      );
    }
    return Semantics(
      label: label,
      child: Switch(
        value: value,
        onChanged: onChanged == null
            ? null
            : (next) {
                unawaited(AppHaptics.selection(context));
                onChanged!(next);
              },
      ),
    );
  }
}

class _CapsuleAppSwitch extends StatefulWidget {
  const _CapsuleAppSwitch({
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  State<_CapsuleAppSwitch> createState() => _CapsuleAppSwitchState();
}

class _CapsuleAppSwitchState extends State<_CapsuleAppSwitch>
    with TickerProviderStateMixin {
  static const double _trackWidth = 56.0;
  static const double _trackHeight = 28.0;
  static const double _thumbRestWidth = 34.0;
  static const double _thumbPressedWidth = 38.0;
  static const double _thumbHeight = 24.0;
  static const double _inset = 2.0;

  late final AnimationController _position = AnimationController.unbounded(
    value: widget.value ? 1 : 0,
    vsync: this,
  );
  late final AnimationController _press = AnimationController.unbounded(
    value: 0,
    vsync: this,
  );
  bool _dragging = false;
  bool _dragSide = false;
  bool _showFocus = false;

  @override
  void didUpdateWidget(_CapsuleAppSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && widget.value != oldWidget.value) {
      unawaited(
        _position.springTo(
          context,
          widget.value ? 1 : 0,
          spring: AppSprings.snappy,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  void _setPress(bool down) {
    if (!mounted) return;
    if (down) {
      if (!_canAnimate(context)) {
        _press.stop();
        _press.value = 1;
      } else {
        unawaited(
          _press.animateTo(
            1,
            duration: AppTokens.pressMotion,
            curve: AppCurves.standard,
          ),
        );
      }
    } else {
      unawaited(_press.springTo(context, 0, spring: AppSprings.snappy));
    }
  }

  void _toggle() {
    if (widget.onChanged == null) return;
    unawaited(AppHaptics.selection(context));
    widget.onChanged!(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final direction = Directionality.of(context);
    final enabled = widget.onChanged != null;
    final hitHeight = math.max(_trackHeight, AppTokens.touchTarget(context));
    final hitWidth = math.max(_trackWidth, AppTokens.touchTarget(context));

    Widget track = AnimatedBuilder(
      animation: Listenable.merge([_position, _press]),
      builder: (context, _) {
        final rawPos = _position.value;
        final clampedPos = rawPos.clamp(0.0, 1.0);
        final pressT = _press.value.clamp(0.0, 1.0);
        final thumbWidth =
            _thumbRestWidth + (_thumbPressedWidth - _thumbRestWidth) * pressT;
        final maxTravel = _trackWidth - _inset * 2 - thumbWidth;
        final thumbStart = _inset + maxTravel * rawPos;

        final offTrack = colors.surfaceContainerHighest;
        final onTrack = AppTheme.dianaPink;
        final trackColor = Color.lerp(offTrack, onTrack, clampedPos)!;
        final borderColor = highContrast
            ? colors.outline
            : Color.lerp(
                colors.outlineVariant,
                Colors.transparent,
                clampedPos,
              )!;

        return SizedBox(
          width: hitWidth,
          height: hitHeight,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: trackColor,
                shape: StadiumBorder(
                  side: _showFocus
                      ? BorderSide(color: colors.primary, width: 2)
                      : BorderSide(color: borderColor),
                ),
              ),
              child: SizedBox(
                width: _trackWidth,
                height: _trackHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PositionedDirectional(
                      start: thumbStart,
                      top: _inset,
                      width: thumbWidth,
                      height: _thumbHeight,
                      child: DecoratedBox(
                        decoration: const ShapeDecoration(
                          color: Colors.white,
                          shape: StadiumBorder(),
                          shadows: [
                            BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 4,
                              offset: Offset(0, 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    if (enabled) {
      track = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPress(true),
        onTapUp: (_) => _setPress(false),
        onTapCancel: () {
          if (!_dragging) _setPress(false);
        },
        onTap: _toggle,
        onHorizontalDragStart: (details) {
          _dragging = true;
          _dragSide = widget.value;
          _setPress(true);
        },
        onHorizontalDragUpdate: (details) {
          final travel = _trackWidth - _inset * 2 - _thumbPressedWidth;
          final delta =
              (direction == TextDirection.rtl
                  ? -details.primaryDelta!
                  : details.primaryDelta!) /
              math.max(1, travel);
          final next = (_position.value + delta).clamp(0.0, 1.0);
          _position.stop();
          _position.value = next;
          final nextSide = next >= 0.5;
          if (nextSide != _dragSide) {
            _dragSide = nextSide;
            unawaited(AppHaptics.selection(context));
          }
        },
        onHorizontalDragEnd: (details) {
          _dragging = false;
          _setPress(false);
          final rawVel = details.primaryVelocity ?? 0;
          final signedVel = direction == TextDirection.rtl ? -rawVel : rawVel;
          final nextValue = signedVel.abs() > 220
              ? signedVel > 0
              : _position.value >= 0.5;
          if (nextValue != _dragSide) {
            unawaited(AppHaptics.selection(context));
          }
          _position
              .springTo(
                context,
                nextValue ? 1 : 0,
                spring: AppSprings.snappy,
                velocity: signedVel / 24,
              )
              .whenCompleteOrCancel(() {
                // The choice was not taken (a failed write, a refusal):
                // back to what is stored.
                if (!mounted || _dragging || widget.value == nextValue) return;
                unawaited(
                  _position.springTo(
                    context,
                    widget.value ? 1 : 0,
                    spring: AppSprings.snappy,
                  ),
                );
              });
          if (nextValue != widget.value) {
            widget.onChanged?.call(nextValue);
          }
        },
        onHorizontalDragCancel: () {
          _dragging = false;
          _setPress(false);
          unawaited(
            _position.springTo(
              context,
              widget.value ? 1 : 0,
              spring: AppSprings.snappy,
            ),
          );
        },
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (show) {
            if (_showFocus != show) setState(() => _showFocus = show);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _toggle();
                return null;
              },
            ),
          },
          child: track,
        ),
      );
    } else {
      track = Opacity(opacity: .5, child: track);
    }

    return Semantics(
      label: widget.label,
      toggled: widget.value,
      enabled: enabled,
      onTap: enabled ? _toggle : null,
      child: ExcludeSemantics(child: track),
    );
  }
}

/// A quiet content card: the content surface, a hairline and the card's
/// lift. Ink inside it paints on the card, not on the page beneath.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  /// The card's surface, border and lift. Light lifted cards drop the hairline
  /// and rely on the soft shadow unless [MediaQuery.highContrastOf] is on;
  /// dark mode, unlifted lists (`lift == false`, e.g. `musicSongGroup`), and
  /// high contrast keep the border.
  static Decoration decorationOf(
    BuildContext context, {
    Color? color,
    bool lift = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final light = colors.brightness == Brightness.light;
    final side = light && lift && !highContrast
        ? BorderSide.none
        : BorderSide(
            color: highContrast
                ? colors.outline
                : colors.outlineVariant.withValues(alpha: .7),
          );
    return ShapeDecoration(
      color: color ?? colors.surfaceContainerLow,
      shape: AppShape.card.copyWith(side: side),
      shadows: lift ? AppTokens.cardShadow(colors.brightness) : null,
    );
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: decorationOf(context, color: color),
    child: Material(
      type: MaterialType.transparency,
      shape: AppShape.card,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    ),
  );
}
