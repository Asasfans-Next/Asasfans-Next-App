import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_tokens.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'glass/app_glass_button.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_glass_surface.dart';

void _noopMenuAction() {}

bool _canAnimateMenu(BuildContext context) =>
    AppGlassScope.of(context).canAnimate &&
    !MediaQuery.disableAnimationsOf(context);

sealed class AppMenuEntry {
  const AppMenuEntry();
}

final class AppMenuDivider extends AppMenuEntry {
  const AppMenuDivider();
}

final class AppMenuItem extends AppMenuEntry {
  const AppMenuItem({
    required this.label,
    this.icon,
    this.onSelected,
    this.selected = false,
    this.destructive = false,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;

  /// Invoked AFTER the menu has closed. Receives no inner BuildContext/WidgetRef.
  final VoidCallback? onSelected;

  /// Shows a selection check (`AppIcons.check`) and selected semantics.
  final bool selected;

  /// Renders label and icon in `colorScheme.error`.
  final bool destructive;
  final bool enabled;
}

typedef AppMenuTriggerBuilder =
    Widget Function(BuildContext context, VoidCallback toggle, bool isOpen);

/// Button-anchored menu replacing `MenuAnchor` and `PopupMenuButton`.
/// When [builder] is omitted, renders `AppButton.icon` with [icon] (defaulting
/// to `AppIcons.more`) and [tooltip].
class AppMenu extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.items,
    this.builder,
    this.tooltip,
    this.icon,
    this.filled = false,
    this.tonal = false,
    this.morphingGlass,
  }) : assert(
         builder != null || tooltip != null,
         'Provide a custom trigger builder or a tooltip for the default icon button.',
       );

  /// Morphing glass menu platter enabled by default (Wave 1.9+).
  static const bool useMorphingGlass = true;

  final List<AppMenuEntry> items;
  final AppMenuTriggerBuilder? builder;
  final String? tooltip;
  final IconData? icon;
  final bool filled;
  final bool tonal;
  final bool? morphingGlass;

  @override
  Widget build(BuildContext context) => _AppMenuHost(
    items: items,
    builder: builder,
    tooltip: tooltip,
    icon: icon,
    filled: filled,
    tonal: tonal,
    morphingGlass: morphingGlass,
  );
}

class _AppMenuHost extends StatefulWidget {
  const _AppMenuHost({
    required this.items,
    required this.builder,
    required this.tooltip,
    required this.icon,
    required this.filled,
    required this.tonal,
    required this.morphingGlass,
  });

  final List<AppMenuEntry> items;
  final AppMenuTriggerBuilder? builder;
  final String? tooltip;
  final IconData? icon;
  final bool filled;
  final bool tonal;
  final bool? morphingGlass;

  @override
  State<_AppMenuHost> createState() => _AppMenuHostState();
}

class _AppMenuHostState extends State<_AppMenuHost> {
  final GlobalKey _triggerKey = GlobalKey();
  bool _isOpen = false;
  _AppMenuPopupRoute? _activeRoute;

  @override
  void dispose() {
    // Intentionally do not force-remove `_activeRoute`: if the trigger row is
    // removed by a list refresh while the menu is open, the menu on the root
    // Navigator stays usable and its chosen callback still fires cleanly.
    _activeRoute = null;
    super.dispose();
  }

  Rect _resolveTriggerRect(NavigatorState navigator) {
    final triggerContext = _triggerKey.currentContext ?? context;
    final triggerBox = triggerContext.findRenderObject();
    final overlayBox = navigator.overlay?.context.findRenderObject();
    if (triggerBox is RenderBox &&
        triggerBox.hasSize &&
        overlayBox is RenderBox &&
        overlayBox.hasSize) {
      final topLeft = triggerBox.localToGlobal(
        Offset.zero,
        ancestor: overlayBox,
      );
      final bottomRight = triggerBox.localToGlobal(
        triggerBox.size.bottomRight(Offset.zero),
        ancestor: overlayBox,
      );
      return Rect.fromPoints(topLeft, bottomRight);
    }
    return const Rect.fromLTWH(16, 56, 40, 40);
  }

  void _toggleMenu() {
    if (_isOpen) {
      final route = _activeRoute;
      if (route != null && route.isActive) {
        route.navigator?.pop();
      }
      return;
    }
    if (!widget.items.any((entry) => entry is AppMenuItem)) return;
    unawaited(_openMenu());
  }

  Future<void> _openMenu() async {
    if (!mounted || _isOpen) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final anchorRect = _resolveTriggerRect(navigator);
    final useGlass = widget.morphingGlass ?? AppMenu.useMorphingGlass;
    final canAnimate = _canAnimateMenu(context);
    final barrierLabel = MaterialLocalizations.of(
      context,
    ).modalBarrierDismissLabel;

    unawaited(AppHaptics.selection(context));

    final route = _AppMenuPopupRoute(
      items: List<AppMenuEntry>.unmodifiable(widget.items),
      anchorRect: anchorRect,
      isPointAnchor: false,
      morphingGlass: useGlass,
      canAnimate: canAnimate,
      barrierLabel: barrierLabel,
    );

    _activeRoute = route;
    setState(() => _isOpen = true);

    final chosen = await navigator.push<VoidCallback>(route);
    if (_activeRoute == route) {
      _activeRoute = null;
    }
    if (mounted) {
      if (_isOpen) setState(() => _isOpen = false);
    } else {
      _isOpen = false;
    }

    // Invoked strictly AFTER the menu route has popped and `_isOpen` is false.
    if (chosen != null && chosen != _noopMenuAction) {
      chosen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasEntries = widget.items.any((entry) => entry is AppMenuItem);
    final Widget child;
    if (widget.builder != null) {
      child = widget.builder!(context, _toggleMenu, _isOpen);
    } else if (AppGlassGroup.isInside(context) ||
        AppGlassGroup.isFloatingStandalone(context)) {
      child = AppGlassButton.icon(
        tooltip: widget.tooltip!,
        selected: _isOpen,
        onPressed: hasEntries ? _toggleMenu : null,
        icon: Icon(widget.icon ?? AppIcons.more),
      );
    } else {
      child = AppButton.icon(
        tooltip: widget.tooltip!,
        filled: widget.filled,
        tonal: widget.tonal,
        selected: _isOpen,
        onPressed: hasEntries ? _toggleMenu : null,
        icon: Icon(widget.icon ?? AppIcons.more),
      );
    }
    return KeyedSubtree(key: _triggerKey, child: child);
  }
}

/// Opens a context menu at [position] (global screen coordinates, e.g. from
/// `AppPressable.onSecondaryTapAt` or `onLongPressAt`). Closes before invoking
/// the chosen `AppMenuItem.onSelected`.
Future<void> showAppContextMenu(
  BuildContext context, {
  required Offset position,
  required List<AppMenuEntry> items,
  bool? morphingGlass,
}) async {
  if (!items.any((entry) => entry is AppMenuItem)) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  final overlayBox = navigator.overlay?.context.findRenderObject();
  final localOffset = overlayBox is RenderBox && overlayBox.hasSize
      ? overlayBox.globalToLocal(position)
      : position;
  final anchorRect = Rect.fromCenter(center: localOffset, width: 2, height: 2);
  final useGlass = morphingGlass ?? AppMenu.useMorphingGlass;
  final canAnimate = _canAnimateMenu(context);
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;

  unawaited(AppHaptics.medium(context));

  final chosen = await navigator.push<VoidCallback>(
    _AppMenuPopupRoute(
      items: List<AppMenuEntry>.unmodifiable(items),
      anchorRect: anchorRect,
      isPointAnchor: true,
      morphingGlass: useGlass,
      canAnimate: canAnimate,
      barrierLabel: barrierLabel,
    ),
  );

  if (chosen != null && chosen != _noopMenuAction) {
    chosen();
  }
}

/// Visual menu platter used by [AppMenu] and [showAppContextMenu]. Also
/// constructible directly in visual galleries to compare glass and solid tiers.
class AppMenuSurface extends StatelessWidget {
  const AppMenuSurface({
    super.key,
    required this.items,
    required this.onSelectItem,
    this.morphingGlass,
    this.maxHeight,
    this.maxWidth = 280,
  });

  final List<AppMenuEntry> items;
  final ValueChanged<AppMenuItem> onSelectItem;
  final bool? morphingGlass;
  final double? maxHeight;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final useGlass = morphingGlass ?? AppMenu.useMorphingGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brightness = colors.brightness;
    final dark = brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final menuRadius = useGlass
        ? math.max(18.0, AppTokens.cardRadius)
        : AppTokens.controlRadius;
    final itemRadius = useGlass
        ? AppShape.inner(menuRadius, 6)
        : AppTokens.smallRadius;
    final foreground = useGlass
        ? AppGlassSurface.foregroundColor(brightness)
        : colors.onSurface;
    final dividerColor = highContrast
        ? colors.outline
        : (useGlass
              ? foreground.withValues(alpha: dark ? .18 : .12)
              : colors.outlineVariant);

    final children = <Widget>[];
    var autofocusAssigned = false;
    for (final entry in items) {
      switch (entry) {
        case AppMenuDivider():
          children.add(
            Divider(
              height: 9,
              thickness: 1,
              indent: 14,
              endIndent: 14,
              color: dividerColor,
            ),
          );
        case AppMenuItem():
          final giveAutofocus = !autofocusAssigned && entry.enabled;
          if (giveAutofocus) autofocusAssigned = true;
          children.add(
            _AppMenuItemRow(
              item: entry,
              useGlass: useGlass,
              itemRadius: itemRadius,
              foreground: foreground,
              autofocus: giveAutofocus,
              onActivate: () => onSelectItem(entry),
            ),
          );
      }
    }

    final Widget listBody = IntrinsicWidth(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: useGlass ? 168 : 160,
          maxWidth: maxWidth,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: useGlass ? 6 : 0,
            vertical: 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );

    final constrainedBody = maxHeight == null
        ? listBody
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight!),
            child: listBody,
          );

    if (useGlass) {
      return AppGlassSurface(
        radius: menuRadius,
        wash: AppGlassSurface.backing(colors),
        foreground: foreground,
        child: constrainedBody,
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.surfaceContainer,
        shape: AppShape.border(
          menuRadius,
          side: BorderSide(
            color: highContrast ? colors.outline : colors.outlineVariant,
            width: highContrast ? 1.5 : 1.0,
          ),
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .50 : .14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .24 : .06),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: AppShape.border(menuRadius)),
        child: constrainedBody,
      ),
    );
  }
}

class _AppMenuItemRow extends StatefulWidget {
  const _AppMenuItemRow({
    required this.item,
    required this.useGlass,
    required this.itemRadius,
    required this.foreground,
    required this.autofocus,
    required this.onActivate,
  });

  final AppMenuItem item;
  final bool useGlass;
  final double itemRadius;
  final Color foreground;
  final bool autofocus;
  final VoidCallback onActivate;

  @override
  State<_AppMenuItemRow> createState() => _AppMenuItemRowState();
}

class _AppMenuItemRowState extends State<_AppMenuItemRow> {
  bool _hovered = false;
  bool _pressed = false;
  bool _showFocus = false;

  void _trigger() {
    if (!widget.item.enabled) return;
    unawaited(AppHaptics.selection(context));
    widget.onActivate();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final item = widget.item;
    final enabled = item.enabled;

    final baseColor = item.destructive ? colors.error : widget.foreground;
    final effectiveColor = enabled
        ? baseColor
        : baseColor.withValues(alpha: .38);
    final checkColor = item.destructive
        ? effectiveColor
        : (enabled ? colors.primary : colors.primary.withValues(alpha: .38));

    final highlightAlpha = !enabled
        ? 0.0
        : _pressed
        ? (dark ? 0.16 : 0.11)
        : (_hovered || _showFocus)
        ? (dark ? 0.10 : 0.06)
        : 0.0;
    final highlightColor = item.destructive
        ? colors.error.withValues(alpha: highlightAlpha * 1.15)
        : widget.foreground.withValues(alpha: highlightAlpha);

    final rowShape = widget.useGlass
        ? AppShape.border(
            widget.itemRadius,
            side: _showFocus && enabled
                ? BorderSide(color: colors.primary, width: 1.5)
                : BorderSide.none,
          )
        : RoundedRectangleBorder(
            side: _showFocus && enabled
                ? BorderSide(color: colors.primary, width: 1.5)
                : BorderSide.none,
          );

    final minHeight = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(14) * 1.35 + 18,
    );

    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: highlightAlpha > 0 ? highlightColor : null,
          shape: rowShape,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.useGlass ? 12 : 14,
            vertical: 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                Icon(item.icon, size: 18, color: effectiveColor),
                const SizedBox(width: 12),
              ],
              Flexible(
                fit: FlexFit.tight,
                child: Text(
                  item.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: effectiveColor,
                    fontWeight: widget.useGlass
                        ? (item.selected ? FontWeight.w600 : FontWeight.w500)
                        : null,
                  ),
                ),
              ),
              if (item.selected) ...[
                const SizedBox(width: 12),
                Icon(AppIcons.check, size: 18, color: checkColor),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: item.selected ? true : null,
      label: item.label,
      onTap: enabled ? _trigger : null,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          enabled: enabled,
          autofocus: widget.autofocus,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onShowHoverHighlight: (value) {
            if (_hovered != value) setState(() => _hovered = value);
          },
          onShowFocusHighlight: (value) {
            if (_showFocus != value) setState(() => _showFocus = value);
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _trigger();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                _trigger();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? _trigger : null,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            child: content,
          ),
        ),
      ),
    );
  }
}

class _AppMenuPopupRoute extends PopupRoute<VoidCallback> {
  _AppMenuPopupRoute({
    required this.items,
    required this.anchorRect,
    required this.isPointAnchor,
    required this.morphingGlass,
    required this.canAnimate,
    required this.barrierLabel,
  });

  final List<AppMenuEntry> items;
  final Rect anchorRect;
  final bool isPointAnchor;
  final bool morphingGlass;
  final bool canAnimate;

  @override
  bool get barrierDismissible => true;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  Duration get transitionDuration => !canAnimate
      ? Duration.zero
      : (morphingGlass
            ? const Duration(milliseconds: 420)
            : const Duration(milliseconds: 140));

  @override
  Duration get reverseTransitionDuration => !canAnimate
      ? Duration.zero
      : (morphingGlass
            ? const Duration(milliseconds: 200)
            : const Duration(milliseconds: 100));

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final mq = MediaQuery.of(context);
    final direction = Directionality.of(context);
    final maxMenuWidth = math.max(180.0, math.min(280.0, mq.size.width - 24.0));
    final maxMenuHeight = math.max(
      140.0,
      mq.size.height - mq.padding.vertical - mq.viewInsets.bottom - 24.0,
    );

    final spring = SpringSimulation(AppSprings.snappy, 0, 1, 0);

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: barrierLabel,
      child: Material(
        type: MaterialType.transparency,
        child: Shortcuts(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
            SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
          },
          child: CustomSingleChildLayout(
            delegate: _MenuPositionDelegate(
              anchorRect: anchorRect,
              padding:
                  mq.padding + EdgeInsets.only(bottom: mq.viewInsets.bottom),
              isPointAnchor: isPointAnchor,
              verticalGap: morphingGlass ? 6.0 : 4.0,
              textDirection: direction,
            ),
            child: AnimatedBuilder(
              animation: animation,
              child: AppMenuSurface(
                items: items,
                morphingGlass: morphingGlass,
                maxWidth: maxMenuWidth,
                maxHeight: maxMenuHeight,
                onSelectItem: (item) {
                  Navigator.of(context).pop(item.onSelected ?? _noopMenuAction);
                },
              ),
              builder: (context, child) {
                final isReverse = animation.status == AnimationStatus.reverse;
                if (!canAnimate) {
                  return IgnorePointer(ignoring: isReverse, child: child);
                }

                if (!morphingGlass) {
                  final curved = isReverse
                      ? 1.0 - AppCurves.exit.transform(1.0 - animation.value)
                      : AppCurves.enter.transform(animation.value);
                  return IgnorePointer(
                    ignoring: isReverse,
                    child: Opacity(
                      opacity: curved.clamp(0.0, 1.0),
                      child: Transform.scale(
                        alignment: _approxMorphOrigin(mq.size),
                        scale: 0.94 + 0.06 * curved,
                        child: child,
                      ),
                    ),
                  );
                }

                final raw = isReverse
                    ? 1.0 - AppCurves.exit.transform(1.0 - animation.value)
                    : (animation.isCompleted
                          ? 1.0
                          : spring.x(animation.value * 0.65));
                final opacity = raw.clamp(0.0, 1.0);
                final scale = 0.28 + 0.72 * raw;
                final swoopY = isReverse ? 0.0 : (1.0 - opacity) * -4.0;

                return IgnorePointer(
                  ignoring: isReverse,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, swoopY),
                      child: Transform.scale(
                        alignment: _approxMorphOrigin(mq.size),
                        scale: math.max(0.01, scale),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Alignment _approxMorphOrigin(Size viewport) {
    final preferRight = anchorRect.center.dx > viewport.width * 0.58;
    final preferBottom = anchorRect.bottom > viewport.height * 0.68;
    return Alignment(preferRight ? 0.85 : -0.85, preferBottom ? 1.0 : -1.0);
  }
}

class _MenuPositionDelegate extends SingleChildLayoutDelegate {
  const _MenuPositionDelegate({
    required this.anchorRect,
    required this.padding,
    required this.isPointAnchor,
    required this.verticalGap,
    required this.textDirection,
  });

  final Rect anchorRect;
  final EdgeInsets padding;
  final bool isPointAnchor;
  final double verticalGap;
  final TextDirection textDirection;

  static const double _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(
      120.0,
      constraints.maxWidth - padding.horizontal - _margin * 2,
    );
    final maxHeight = math.max(
      100.0,
      constraints.maxHeight - padding.vertical - _margin * 2,
    );
    return BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double dx;
    if (isPointAnchor) {
      dx = anchorRect.left;
      if (dx + childSize.width > size.width - padding.right - _margin) {
        dx = anchorRect.right - childSize.width;
      }
    } else {
      final alignRight =
          anchorRect.center.dx > size.width * 0.60 && anchorRect.width <= 96;
      dx = alignRight ? anchorRect.right - childSize.width : anchorRect.left;
    }

    final minX = padding.left + _margin;
    final maxX = math.max(
      minX,
      size.width - padding.right - childSize.width - _margin,
    );
    dx = dx.clamp(minX, maxX);

    final gap = isPointAnchor ? 2.0 : verticalGap;
    final minY = padding.top + _margin;
    final maxY = math.max(
      minY,
      size.height - padding.bottom - childSize.height - _margin,
    );

    var dy = anchorRect.bottom + gap;
    if (dy > maxY && anchorRect.top - gap - childSize.height >= minY) {
      dy = anchorRect.top - gap - childSize.height;
    }
    dy = dy.clamp(minY, maxY);

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_MenuPositionDelegate oldDelegate) =>
      oldDelegate.anchorRect != anchorRect ||
      oldDelegate.padding != padding ||
      oldDelegate.isPointAnchor != isPointAnchor ||
      oldDelegate.verticalGap != verticalGap ||
      oldDelegate.textDirection != textDirection;
}
