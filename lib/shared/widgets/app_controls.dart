import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_tokens.dart';
import 'app_motion.dart';
import 'glass/app_glass_scope.dart';

/// Ordinary page actions. Every control is a pill, or a circle when it is
/// only an icon; containers (cards, menus, panels) keep rounded corners, so
/// what can be pressed reads apart from what holds content. Four kinds:
/// [primary] (solid deep rose, at most one per area), [selected] (a choice
/// that is on: pink tint), [tonal] (a choice that is off, or a secondary
/// action: grey tint) and plain (text or icon on the surface beneath).
///
/// Material and geometry are independent: repeated controls never allocate
/// glass layers, even when navigation uses glass.
class AppButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final target = filled
        ? AppSegments.heightFor(context)
        : AppTokens.controlTarget(context);
    final background = primary
        ? colors.primary
        : selected
        ? colors.primaryContainer
        : filled
        ? Theme.of(context).inputDecorationTheme.fillColor
        : tonal
        ? colors.surfaceContainerHigh
        : Colors.transparent;
    final button = TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size(target, target),
        // Desktop compact density would shrink the circle below the field.
        fixedSize: filled && iconOnly ? Size.square(target) : null,
        visualDensity: filled ? VisualDensity.standard : null,
        padding: iconOnly
            ? const EdgeInsets.all(4)
            // An avatar sits in the pill's rounded end; an icon a little in.
            : EdgeInsetsDirectional.fromSTEB(
                leading == null ? 14 : (leading is Icon ? 12 : 4),
                4,
                14,
                4,
              ),
        foregroundColor: primary
            ? colors.onPrimary
            : selected
            ? colors.onPrimaryContainer
            : colors.onSurface,
        backgroundColor: background,
        disabledForegroundColor: colors.onSurface.withValues(alpha: .38),
        disabledBackgroundColor: background == Colors.transparent
            ? Colors.transparent
            : colors.onSurface.withValues(alpha: .08),
        // From the theme, so labels keep its typeface and fallbacks.
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 14,
          height: 1.3,
          fontWeight: primary || selected ? FontWeight.w600 : FontWeight.w500,
        ),
        shape: iconOnly ? const CircleBorder() : const StadiumBorder(),
        // The theme's choice: padded (48 dp hit area around the 40 dp look)
        // on touch platforms, compact on pointer platforms, and compact where
        // a surrounding control is the touch surface (see ContentSearchControl).
        tapTargetSize: Theme.of(context).materialTapTargetSize,
        animationDuration: AppGlassScope.of(context).canAnimate
            ? AppTokens.pressMotion
            : Duration.zero,
      ),
      child: IconTheme.merge(
        data: const IconThemeData(size: 20),
        child: leading == null
            ? child
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme.merge(
                    data: const IconThemeData(size: 18),
                    child: leading!,
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: child),
                ],
              ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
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
      onPressed: onSelected == null ? null : () => onSelected!(!selected),
      child: label,
    ),
  );
}

class AppSegments<T> extends StatelessWidget {
  const AppSegments({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
  });
  final List<T> values;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T>? onChanged;

  static double heightFor(BuildContext context) => math.max(
    math.max(AppTokens.controlHeight, AppTokens.controlTarget(context)),
    MediaQuery.textScalerOf(context).scale(14) * 1.3 + 16,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Measured in the face the labels are drawn in.
      final style = Theme.of(context).textTheme.labelLarge!.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w700,
      );
      var labelWidth = 0.0;
      for (final value in values) {
        final painter = TextPainter(
          text: TextSpan(text: labelOf(value), style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        labelWidth = math.max(labelWidth, painter.width);
        painter.dispose();
      }
      if (constraints.maxWidth < (labelWidth + 16) * values.length + 8) {
        return AppButton(
          onPressed: onChanged == null
              ? null
              : () async {
                  final choice = await showDialog<T>(
                    context: context,
                    builder: (context) => SimpleDialog(
                      children: [
                        for (final value in values)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            child: AppButton(
                              selected: value == selected,
                              onPressed: () => Navigator.pop(context, value),
                              child: Text(labelOf(value)),
                            ),
                          ),
                      ],
                    ),
                  );
                  if (choice != null && context.mounted) {
                    onChanged?.call(choice);
                  }
                },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(labelOf(selected)),
              const SizedBox(width: 8),
              const Icon(Icons.expand_more_rounded, size: 18),
            ],
          ),
        );
      }
      return _segments(context);
    },
  );

  Widget _segments(BuildContext context) {
    final policy = AppGlassScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final height = math.max(
      AppTokens.controlTarget(context),
      MediaQuery.textScalerOf(context).scale(14) * 1.3 + 16,
    );
    final hit = math.max(height, AppTokens.touchTarget(context));
    final selectedIndex = values.indexOf(selected);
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
    final duration = policy.canAnimate
        ? AppTokens.controlMotion
        : Duration.zero;
    final dark = colors.brightness == Brightness.dark;
    // Looks [height] tall; on touch the segments are hit across a 48 dp
    // band, as AppButton is, so the track sits centred in it.
    final control = SizedBox(
      height: hit,
      child: Stack(
        fit: StackFit.expand,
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
                // A raised thumb that slides to the choice, as on the
                // archive site: the page's own surface over the track.
                child: AnimatedAlign(
                  alignment: AlignmentDirectional(
                    -1 + 2 * selectedIndex / (values.length - 1),
                    0,
                  ),
                  duration: duration,
                  curve: AppCurves.enter,
                  child: FractionallySizedBox(
                    widthFactor: 1 / values.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: dark
                            ? colors.surfaceContainerHighest
                            : colors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(height / 2 - 4),
                        boxShadow: dark
                            ? null
                            : const [
                                BoxShadow(
                                  color: Color(0x1A000000),
                                  blurRadius: 3,
                                  offset: Offset(0, 1),
                                ),
                              ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final value in values)
                Expanded(
                  child: Semantics(
                    selected: value == selected,
                    child: TextButton(
                      onPressed: onChanged == null
                          ? null
                          : () => onChanged!(value),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const StadiumBorder(),
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: duration,
                        curve: AppCurves.standard,
                        style: value == selected ? selectedStyle : normalStyle,
                        child: Text(labelOf(value)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return Opacity(opacity: onChanged == null ? .5 : 1, child: control);
  }
}

/// Flutter's switch is value-controlled; persistence remains with the caller.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Switch(value: value, onChanged: onChanged),
  );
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

  /// The card's surface, hairline and lift. A list drawn as one card by a
  /// DecoratedSliver passes [lift] false: its shadow would only show at the
  /// far ends, and the box it blurs runs the whole length of the list.
  static BoxDecoration decorationOf(
    BuildContext context, {
    Color? color,
    bool lift = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: color ?? colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppTokens.cardRadius),
      border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
      boxShadow: lift ? AppTokens.cardShadow(colors.brightness) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTokens.cardRadius);
    return DecoratedBox(
      decoration: decorationOf(context, color: color),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
