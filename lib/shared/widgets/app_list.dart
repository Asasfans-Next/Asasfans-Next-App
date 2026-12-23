import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_tokens.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'app_pressable.dart';
import 'member_tone.dart';

/// Grouped card container replacing `MinePage._Group` and settings card groups.
/// Inserts hairlines between [children] indented to each following [AppRow]'s
/// [AppRow.textStartIndent] (or [dividerIndent] when overridden).
class AppSection extends StatelessWidget {
  const AppSection({
    super.key,
    this.header,
    this.headerTrailing,
    this.footer,
    required this.children,
    this.dividerIndent,
    this.margin = EdgeInsets.zero,
    this.expandCard = false,
  });

  /// String or Widget section heading above the card.
  final Object? header;
  final Widget? headerTrailing;
  final Widget? footer;
  final List<Widget> children;
  final double? dividerIndent;
  final EdgeInsetsGeometry margin;

  /// Stretches the card vertically to fill a bounded parent (such as a paired
  /// `IntrinsicHeight` row) so side-by-side section cards align at the bottom.
  final bool expandCard;

  double _resolveIndent(Widget child) {
    if (dividerIndent != null) return dividerIndent!;
    var current = child;
    while (true) {
      if (current is AppRow) return current.textStartIndent;
      if (current is AppSwipeActions) {
        current = current.child;
        continue;
      }
      if (current is KeyedSubtree) {
        current = current.child;
        continue;
      }
      break;
    }
    return AppTokens.rowInset.left;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headerValue = header;

    Widget? headingWidget;
    if (headerValue != null) {
      headingWidget = Semantics(
        header: true,
        child: headerValue is Widget
            ? DefaultTextStyle.merge(
                style: theme.textTheme.titleLarge,
                child: headerValue,
              )
            : Text('$headerValue', style: theme.textTheme.titleLarge),
      );
    }

    final card = AppCard(
      padding: EdgeInsets.zero,
      child: children.isEmpty
          ? const SizedBox.shrink()
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < children.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: _resolveIndent(children[index]),
                      color: colors.outlineVariant,
                    ),
                  children[index],
                ],
              ],
            ),
    );

    final body = Column(
      mainAxisSize: expandCard ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (headingWidget != null || headerTrailing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: headerTrailing == null
                ? headingWidget!
                : Row(
                    children: [
                      if (headingWidget != null)
                        Expanded(child: headingWidget)
                      else
                        const Spacer(),
                      headerTrailing!,
                    ],
                  ),
          ),
        if (expandCard) Expanded(child: card) else card,
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.cardPadding,
              8,
              AppTokens.cardPadding,
              0,
            ),
            child: DefaultTextStyle.merge(
              style: theme.textTheme.bodySmall,
              child: footer!,
            ),
          ),
      ],
    );

    if (margin == EdgeInsets.zero) return body;
    return Padding(padding: margin, child: body);
  }
}

/// Standard list/settings row replacing `ListTile` and `MinePage._Link`.
/// Minimum height 52; leading icon 16 from card left and 12 from text; uses
/// [AppPressable] when interactive.
///
/// Performance (6.6): uses zero per-row `LayoutBuilder` and zero per-row
/// `Opacity` layers so multi-thousand-row song and library lists scroll smoothly.
class AppRow extends StatelessWidget {
  const AppRow({
    super.key,
    this.leading,
    this.leadingWidth,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.showChevron = false,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapAt,
    this.enabled = true,
    this.selected = false,
    this.contentPadding,
  });

  final Widget? leading;

  /// Explicit width for custom leading widgets (e.g. 68px video thumbnail).
  /// When null: 0 if `leading == null`, 32 if `leading is IconBadge`, else 24.
  final double? leadingWidth;
  final Widget title;
  final Widget? subtitle;

  /// Optional short value shown before [trailing] / chevron.
  final Widget? value;
  final Widget? trailing;

  /// Appends `Icon(AppIcons.disclosure, size: 20)` when `trailing == null`.
  final bool showChevron;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final bool enabled;
  final bool selected;
  final EdgeInsetsGeometry? contentPadding;

  double get _effectiveLeadingWidth {
    if (leading == null) return 0;
    if (leadingWidth != null) return leadingWidth!;
    if (leading case final IconBadge badge) return badge.size;
    return 24;
  }

  double get _startPadding {
    final padding = contentPadding;
    if (padding is EdgeInsets) return padding.left;
    if (padding is EdgeInsetsDirectional) return padding.start;
    return AppTokens.rowInset.left;
  }

  /// Where title text starts from the card's left edge, for hairline alignment.
  double get textStartIndent => leading == null
      ? _startPadding
      : _startPadding + _effectiveLeadingWidth + AppTokens.rowLeadingGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasCallbacks =
        onTap != null || onLongPress != null || onSecondaryTapAt != null;
    final interactive = enabled && hasCallbacks;

    final Color titleColor;
    final Color subtitleColor;
    final Color iconColor;
    if (!enabled) {
      final dimmed = colors.onSurface.withValues(alpha: .38);
      titleColor = dimmed;
      subtitleColor = dimmed;
      iconColor = dimmed;
    } else if (selected) {
      titleColor = colors.onPrimaryContainer;
      subtitleColor = colors.onPrimaryContainer.withValues(alpha: .82);
      iconColor = colors.onPrimaryContainer;
    } else {
      titleColor = colors.onSurface;
      subtitleColor = colors.onSurfaceVariant;
      iconColor = colors.onSurfaceVariant;
    }

    final titleStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .copyWith(
          color: titleColor,
          fontWeight: selected ? FontWeight.w600 : null,
        );
    final subtitleStyle = (theme.textTheme.bodySmall ?? const TextStyle())
        .copyWith(color: subtitleColor);
    final valueStyle = (theme.textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: subtitleColor);

    final effectivePadding =
        contentPadding ??
        EdgeInsets.fromLTRB(
          AppTokens.rowInset.left,
          subtitle != null ? 10 : 8,
          AppTokens.rowInset.right,
          subtitle != null ? 10 : 8,
        );

    final Widget? effectiveTrailing = trailing != null
        ? IconTheme.merge(
            data: IconThemeData(size: 20, color: iconColor),
            child: trailing!,
          )
        : showChevron
        ? Icon(AppIcons.disclosure, size: 20, color: iconColor)
        : null;

    Widget rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: effectivePadding,
        child: Row(
          children: [
            if (leading != null) ...[
              SizedBox(
                width: _effectiveLeadingWidth,
                child: Center(
                  child: IconTheme.merge(
                    data: IconThemeData(size: 24, color: iconColor),
                    child: leading!,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.rowLeadingGap),
            ],
            Expanded(
              child: subtitle == null
                  ? DefaultTextStyle.merge(style: titleStyle, child: title)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle.merge(style: titleStyle, child: title),
                        const SizedBox(height: 2),
                        DefaultTextStyle.merge(
                          style: subtitleStyle,
                          child: subtitle!,
                        ),
                      ],
                    ),
            ),
            if (value != null)
              Padding(
                padding: EdgeInsets.only(
                  left: 12,
                  right: effectiveTrailing != null ? 4 : 0,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: DefaultTextStyle.merge(
                    style: valueStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: value!,
                  ),
                ),
              ),
            if (effectiveTrailing != null) ...[
              if (value == null) const SizedBox(width: 8),
              effectiveTrailing,
            ],
          ],
        ),
      ),
    );

    if (selected) {
      rowContent = ColoredBox(
        color: colors.primaryContainer,
        child: rowContent,
      );
    }

    if (interactive) {
      return AppPressable(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTapAt: onSecondaryTapAt,
        selected: selected ? true : null,
        pressScale: 0.985,
        radius: AppTokens.controlRadius,
        child: rowContent,
      );
    }

    if (!enabled || selected) {
      return Semantics(
        enabled: enabled,
        selected: selected ? true : null,
        child: rowContent,
      );
    }

    return rowContent;
  }
}

@immutable
class AppSwipeAction {
  const AppSwipeAction({
    required this.label,
    required this.icon,
    required this.onTrigger,
    this.destructive = false,
    this.color,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTrigger;
  final bool destructive;
  final Color? color;
}

/// Left-swipe action wrapper exposing 1–2 [actions], full-swipe threshold
/// trigger with `AppHaptics.selection`, and automatic `CustomSemanticsAction`s
/// so screen readers and keyboard users reach every action without swiping.
///
/// Performance (6.6): uses zero `LayoutBuilder`, zero `Opacity` layers, and
/// zero glass shaders inside list items.
class AppSwipeActions extends StatefulWidget {
  const AppSwipeActions({
    super.key,
    required this.actions,
    required this.child,
    this.enabled = true,
  });

  final List<AppSwipeAction> actions;
  final Widget child;
  final bool enabled;

  @override
  State<AppSwipeActions> createState() => _AppSwipeActionsState();
}

class _AppSwipeActionsState extends State<AppSwipeActions>
    with SingleTickerProviderStateMixin {
  static const double _pillGap = 6.0;
  static const double _trayStartPad = 8.0;
  static const double _trayEndPad = 10.0;

  late final AnimationController _offsetController =
      AnimationController.unbounded(value: 0, vsync: this);
  double _rowWidth = 390.0;
  bool _dragging = false;
  bool _thresholdPrimed = false;

  bool get _active => widget.enabled && widget.actions.isNotEmpty;

  @override
  void didUpdateWidget(AppSwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_active && _offsetController.value != 0) {
      _thresholdPrimed = false;
      _dragging = false;
      _offsetController.stop();
      _offsetController.value = 0;
    }
  }

  @override
  void dispose() {
    _offsetController.dispose();
    super.dispose();
  }

  double _measureRowWidth() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.size.width;
    }
    return MediaQuery.sizeOf(context).width;
  }

  List<double> _pillWidths(TextScaler scaler) {
    final factor = math.min(scaler.scale(1.0), 1.35);
    return [
      for (final action in widget.actions)
        math.max(76.0, (action.label.runes.length * 12.0 + 36.0) * factor),
    ];
  }

  double _openExtent(List<double> widths) {
    if (widths.isEmpty) return 0;
    var sum = _trayStartPad + _trayEndPad;
    for (var i = 0; i < widths.length; i++) {
      sum += widths[i];
      if (i > 0) sum += _pillGap;
    }
    return sum;
  }

  double _fullSwipeThreshold(double openWidth, double rowWidth) =>
      math.max(openWidth + 44.0, math.min(rowWidth * 0.52, openWidth + 120.0));

  void _close({double? velocity}) {
    _thresholdPrimed = false;
    unawaited(
      _offsetController.springTo(
        context,
        0,
        spring: AppSprings.snappy,
        velocity: velocity,
      ),
    );
  }

  void _open(double openWidth, {double? velocity}) {
    _thresholdPrimed = false;
    unawaited(
      _offsetController.springTo(
        context,
        -openWidth,
        spring: AppSprings.snappy,
        velocity: velocity,
      ),
    );
  }

  void _handleDragStart(DragStartDetails details) {
    if (!_active) return;
    _dragging = true;
    _rowWidth = _measureRowWidth();
    _offsetController.stop();
    final openWidth = _openExtent(
      _pillWidths(MediaQuery.textScalerOf(context)),
    );
    final threshold = _fullSwipeThreshold(openWidth, _rowWidth);
    _thresholdPrimed = (-_offsetController.value) >= threshold;
  }

  void _handleDragUpdate(DragUpdateDetails details, TextDirection direction) {
    if (!_active || !_dragging) return;
    _rowWidth = _measureRowWidth();
    final rawDelta = details.primaryDelta ?? 0;
    // Signed delta in "reveal" direction: swiping toward start (left in LTR,
    // right in RTL) decreases _offsetController.value from 0 toward -rowWidth.
    final signedDelta = direction == TextDirection.rtl ? -rawDelta : rawDelta;
    final openWidth = _openExtent(
      _pillWidths(MediaQuery.textScalerOf(context)),
    );
    final threshold = _fullSwipeThreshold(openWidth, _rowWidth);

    var next = _offsetController.value + signedDelta;
    if (next > 0) {
      next = 0;
    } else if (-next > threshold) {
      // Gentle rubber-band damping past full-swipe threshold while remaining
      // responsive.
      final excess = (-next) - threshold;
      next = -(threshold + excess * 0.55);
    }

    final reveal = -next;
    if (reveal >= threshold && !_thresholdPrimed) {
      _thresholdPrimed = true;
      unawaited(AppHaptics.selection(context));
    } else if (reveal < threshold && _thresholdPrimed) {
      _thresholdPrimed = false;
    }

    _offsetController.value = next;
  }

  void _handleDragEnd(DragEndDetails details, TextDirection direction) {
    if (!_dragging) return;
    _dragging = false;
    final rawVel = details.primaryVelocity ?? 0;
    final signedVel = direction == TextDirection.rtl ? -rawVel : rawVel;
    final reveal = -_offsetController.value;
    final openWidth = _openExtent(
      _pillWidths(MediaQuery.textScalerOf(context)),
    );
    final threshold = _fullSwipeThreshold(openWidth, _rowWidth);

    if (reveal >= threshold && widget.actions.isNotEmpty) {
      _thresholdPrimed = false;
      final rightmost = widget.actions.last;
      _close(velocity: signedVel);
      rightmost.onTrigger();
      return;
    }

    final shouldOpen =
        signedVel < -260 || (signedVel <= 220 && reveal > openWidth * 0.42);
    if (shouldOpen && openWidth > 0) {
      _open(openWidth, velocity: signedVel);
    } else {
      _close(velocity: signedVel);
    }
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _close();
  }

  bool _isEditingText() {
    final primaryFocus = FocusManager.instance.primaryFocus;
    final ctx = primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  Widget _buildActionPill(BuildContext context, AppSwipeAction action) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bgColor =
        action.color ?? (action.destructive ? colors.error : colors.primary);
    final fgColor = action.color != null
        ? (ThemeData.estimateBrightnessForColor(action.color!) ==
                  Brightness.dark
              ? Colors.white
              : AppTokens.textLight)
        : (action.destructive ? colors.onError : colors.onPrimary);
    final labelStyle = (theme.textTheme.labelMedium ?? const TextStyle())
        .copyWith(color: fgColor, fontWeight: FontWeight.w600);

    return Semantics(
      button: true,
      label: action.label,
      child: AppPressable(
        shape: AppShape.pill,
        hapticOnTap: true,
        onTap: () {
          _close();
          action.onTrigger();
        },
        child: DecoratedBox(
          decoration: ShapeDecoration(color: bgColor, shape: AppShape.pill),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(action.icon, size: 18, color: fgColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        action.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final scaler = MediaQuery.textScalerOf(context);
    final pillWidths = _active ? _pillWidths(scaler) : const <double>[];
    final openWidth = _openExtent(pillWidths);

    final customActions = _active
        ? <CustomSemanticsAction, VoidCallback>{
            for (final action in widget.actions)
              CustomSemanticsAction(label: action.label): action.onTrigger,
          }
        : null;

    Widget content = AnimatedBuilder(
      animation: _offsetController,
      child: widget.child,
      builder: (context, child) {
        final reveal = (-_offsetController.value).clamp(0.0, double.infinity);
        final visualDx = direction == TextDirection.rtl ? reveal : -reveal;
        final isRevealed = reveal > 0.5 && _active;
        final trayExtent = math.max(openWidth, reveal);

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (isRevealed)
              Positioned.fill(
                child: ColoredBox(
                  color: colors.surfaceContainerHighest.withValues(
                    alpha: dark ? .55 : .65,
                  ),
                ),
              ),
            if (isRevealed)
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                width: reveal,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerEnd,
                    minWidth: trayExtent,
                    maxWidth: trayExtent,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        _trayStartPad,
                        6,
                        _trayEndPad,
                        6,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < widget.actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: _pillGap),
                            if (i == widget.actions.length - 1)
                              Expanded(
                                child: _buildActionPill(
                                  context,
                                  widget.actions[i],
                                ),
                              )
                            else
                              SizedBox(
                                width: pillWidths[i],
                                child: _buildActionPill(
                                  context,
                                  widget.actions[i],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Transform.translate(
              key: const ValueKey<String>('app-swipe-primary-child'),
              offset: Offset(visualDx, 0),
              child: isRevealed
                  ? ColoredBox(color: colors.surfaceContainerLow, child: child)
                  : ColoredBox(color: Colors.transparent, child: child),
            ),
            if (isRevealed && !_dragging)
              PositionedDirectional(
                start: 0,
                end: reveal,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                ),
              ),
          ],
        );
      },
    );

    if (_active) {
      content = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent || _isEditingText()) {
            return KeyEventResult.ignored;
          }
          final alt = HardwareKeyboard.instance.isAltPressed;
          if (alt && event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            _open(openWidth);
            return KeyEventResult.handled;
          }
          if ((alt && event.logicalKey == LogicalKeyboardKey.arrowRight) ||
              (event.logicalKey == LogicalKeyboardKey.escape &&
                  _offsetController.value < -0.5)) {
            _close();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: (d) => _handleDragUpdate(d, direction),
          onHorizontalDragEnd: (d) => _handleDragEnd(d, direction),
          onHorizontalDragCancel: _handleDragCancel,
          child: content,
        ),
      );
    }

    return Semantics(customSemanticsActions: customActions, child: content);
  }
}
