import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_menu.dart';
import 'app_motion.dart';
import 'glass/app_glass_button.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_scroll_edge.dart';

/// Marks a custom icon-only action widget so [AppPageBar] groups it inside
/// the shared floating glass icon capsule alongside other icon actions.
class AppBarIconSlot extends StatelessWidget {
  const AppBarIconSlot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Floating page controls: a back button, a title/control and ordinary actions.
/// Use it with `Scaffold(extendBodyBehindAppBar: true)`; the Scaffold then adds
/// this bar to `MediaQuery.padding.top`, so lists reserve the space inside
/// their own scroll extent (see [pageInsets]).
///
/// Child-page bars slide away while the body scrolls down and return on the way
/// up; [AppPageBar.root] stays pinned so top-bar actions remain reachable at
/// any scroll offset while fading in the compact page title once [RootHeading]
/// scrolls away.
class AppPageBar extends StatefulWidget implements PreferredSizeWidget {
  const AppPageBar({
    super.key,
    required this.title,
    this.actions,
    this.primaryAction,
    this.titleIsControl = false,
    this.actionsBelow = false,
    this.controlExtent = controlHeight,
    this.revealKey,
    this.collapseOnScroll,
    this.showTitleOnlyWhenScrolled = false,
    this.scrollTitleThreshold = 36.0,
    this.floatingGlass,
  });

  /// Pinned bar for shell root pages (Today, Music, Calendar, Mine):
  /// stays reachable at all scroll offsets (`collapseOnScroll: false`)
  /// while fading/translating [title] (`17 / w600`) into view once the
  /// page's [RootHeading] scrolls past [scrollTitleThreshold].
  const AppPageBar.root({
    super.key,
    required this.title,
    this.actions,
    this.primaryAction,
    this.controlExtent = controlHeight,
    this.revealKey,
    this.scrollTitleThreshold = 36.0,
    this.floatingGlass,
  }) : titleIsControl = false,
       actionsBelow = false,
       collapseOnScroll = false,
       showTitleOnlyWhenScrolled = true;

  /// Floating glass bar controls enabled by default (Wave 1.9+).
  static const bool useFloatingGlassBar = true;

  final Widget title;
  final List<Widget>? actions;
  final Widget? primaryAction;
  final bool titleIsControl;
  final bool actionsBelow;
  final double controlExtent;
  final Object? revealKey;

  /// Whether downward scrolling slides the bar out of view. When null, child
  /// and channel bars collapse on downward scroll while [AppPageBar.root]
  /// (`showTitleOnlyWhenScrolled: true`) stays pinned.
  final bool? collapseOnScroll;
  final bool showTitleOnlyWhenScrolled;
  final double scrollTitleThreshold;

  /// Optional override for galleries and Wave 1.9 previews. Defaults to
  /// [useFloatingGlassBar].
  final bool? floatingGlass;

  static const rowHeight = 58.0;
  static const controlHeight = 48.0;
  static const floatingGroupHeight = 44.0;

  @override
  Size get preferredSize => Size.fromHeight(
    controlExtent +
        14 +
        (actionsBelow && (actions?.isNotEmpty ?? false)
            ? controlHeight + 8
            : 0),
  );

  @override
  State<AppPageBar> createState() => _AppPageBarState();
}

enum _BarSlot { leading, title, trailing }

class _FloatingBarLayoutDelegate extends MultiChildLayoutDelegate {
  _FloatingBarLayoutDelegate({required this.centerTitle});

  final bool centerTitle;

  @override
  void performLayout(Size size) {
    var leadingWidth = 0.0;
    if (hasChild(_BarSlot.leading)) {
      final leadingSize = layoutChild(
        _BarSlot.leading,
        BoxConstraints.loose(size),
      );
      leadingWidth = leadingSize.width;
      positionChild(
        _BarSlot.leading,
        Offset(0, (size.height - leadingSize.height) / 2),
      );
    }

    var trailingWidth = 0.0;
    if (hasChild(_BarSlot.trailing)) {
      final trailingSize = layoutChild(
        _BarSlot.trailing,
        BoxConstraints.loose(size),
      );
      trailingWidth = trailingSize.width;
      positionChild(
        _BarSlot.trailing,
        Offset(
          size.width - trailingSize.width,
          (size.height - trailingSize.height) / 2,
        ),
      );
    }

    if (hasChild(_BarSlot.title)) {
      final leadingEnd = leadingWidth > 0 ? leadingWidth + 10.0 : 0.0;
      final trailingStart = trailingWidth > 0
          ? math.max(leadingEnd, size.width - trailingWidth - 10.0)
          : size.width;
      final availableWidth = math.max(0.0, trailingStart - leadingEnd);
      final titleSize = layoutChild(
        _BarSlot.title,
        BoxConstraints(
          minWidth: centerTitle ? 0.0 : availableWidth,
          maxWidth: availableWidth,
          maxHeight: size.height,
        ),
      );
      final double x;
      if (centerTitle) {
        final centered = (size.width - titleSize.width) / 2.0;
        x = centered.clamp(
          leadingEnd,
          math.max(leadingEnd, trailingStart - titleSize.width),
        );
      } else {
        x = leadingEnd;
      }
      positionChild(
        _BarSlot.title,
        Offset(x, (size.height - titleSize.height) / 2),
      );
    }
  }

  @override
  bool shouldRelayout(_FloatingBarLayoutDelegate oldDelegate) =>
      oldDelegate.centerTitle != centerTitle;
}

class _AppPageBarState extends State<AppPageBar> {
  ScrollNotificationObserverState? _observer;
  bool _hidden = false;
  bool _scrolled = false;
  double _scrollTravel = 0;
  double _scrollOffset = 0;

  bool get _shouldCollapse =>
      widget.collapseOnScroll ?? !widget.showTitleOnlyWhenScrolled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The Scaffold's own observer sees the body's scrolling, as AppBar's
    // scrolled-under state does.
    final observer = ScrollNotificationObserver.maybeOf(context);
    if (observer != _observer) {
      _observer?.removeListener(_onScroll);
      _observer = observer?..addListener(_onScroll);
    }
  }

  @override
  void didUpdateWidget(AppPageBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revealKey != widget.revealKey) {
      _hidden = false;
      _scrolled = false;
      _scrollTravel = 0;
      _scrollOffset = 0;
    } else if (!_shouldCollapse && _hidden) {
      _hidden = false;
      _scrollTravel = 0;
    }
  }

  @override
  void dispose() {
    _observer?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;
    final rawOffset = math.max(0.0, metrics.pixels - metrics.minScrollExtent);
    final scrolled = rawOffset > 4;
    final canCollapse = _shouldCollapse;
    var hidden = canCollapse ? _hidden : false;

    if (!canCollapse || !scrolled) {
      hidden = false;
      _scrollTravel = 0;
    } else if (notification is ScrollUpdateNotification &&
        !metrics.outOfRange) {
      final delta = notification.scrollDelta ?? 0;
      // Accumulate travel in one direction, not speed per frame. Slow
      // trackpad gestures must be able to reveal the controls too. Keep the
      // total across wheel events, each of which may start and end a scroll.
      if (delta != 0) {
        if (delta.sign != _scrollTravel.sign) _scrollTravel = 0;
        _scrollTravel += delta;
        if (_scrollTravel.abs() > 6) hidden = _scrollTravel > 0;
      }
    }

    final cap = math.max(1.0, widget.scrollTitleThreshold);
    final nextOffset = widget.showTitleOnlyWhenScrolled
        ? rawOffset.clamp(0.0, cap)
        : 0.0;
    final offsetChanged =
        widget.showTitleOnlyWhenScrolled &&
        ((nextOffset - _scrollOffset).abs() >= 0.5 ||
            (nextOffset == 0.0) != (_scrollOffset == 0.0) ||
            (nextOffset >= cap) != (_scrollOffset >= cap));

    if (hidden != _hidden || scrolled != _scrolled || offsetChanged) {
      setState(() {
        _hidden = hidden;
        _scrolled = scrolled;
        _scrollOffset = nextOffset;
      });
    }
  }

  double _titleProgress(bool canAnimate) {
    if (!widget.showTitleOnlyWhenScrolled) return 1.0;
    final threshold = widget.scrollTitleThreshold;
    if (threshold <= 0) return 1.0;
    if (!canAnimate) {
      return _scrollOffset >= threshold ? 1.0 : 0.0;
    }
    final start = threshold * 0.4;
    final span = math.max(1.0, threshold - start);
    return ((_scrollOffset - start) / span).clamp(0.0, 1.0);
  }

  static bool _isIconAction(Widget action) {
    if (action is AppBarIconSlot) return true;
    if (action is AppGlassButton) return action.iconOnly && !action.primary;
    if (action is AppButton) return action.iconOnly && !action.primary;
    if (action is IconButton) return true;
    if (action is AppMenu) return action.builder == null;
    final typeName = action.runtimeType.toString();
    return typeName.endsWith('BellButton') ||
        typeName.endsWith('IconButton') ||
        typeName.endsWith('ActionsButton') ||
        typeName.endsWith('ToggleButton');
  }

  static Widget _toFloatingIconSlot(Widget action) {
    if (action is AppBarIconSlot) return _toFloatingIconSlot(action.child);
    if (action is AppGlassButton) return action;
    if (action is AppButton && action.iconOnly && action.tooltip != null) {
      return AppGlassButton.icon(
        key: action.key,
        onPressed: action.onPressed,
        icon: action.child,
        tooltip: action.tooltip!,
        selected: action.selected,
      );
    }
    if (action is IconButton && action.tooltip != null) {
      return AppGlassButton.icon(
        key: action.key,
        onPressed: action.onPressed,
        icon: action.icon,
        tooltip: action.tooltip!,
        selected: action.isSelected ?? false,
      );
    }
    return action;
  }

  static Widget _toFloatingPill(Widget action) {
    if (action is AppGlassButton) return action;
    if (action is AppButton) {
      if (action.iconOnly && action.tooltip != null) {
        return AppGlassButton.icon(
          key: action.key,
          onPressed: action.onPressed,
          icon: action.child,
          tooltip: action.tooltip!,
          primary: action.primary,
          selected: action.selected,
        );
      }
      if (action.leading != null) {
        return AppGlassButton.withIcon(
          key: action.key,
          onPressed: action.onPressed,
          icon: action.leading!,
          label: action.child,
          tooltip: action.tooltip,
          primary: action.primary,
          selected: action.selected,
        );
      }
      return AppGlassButton(
        key: action.key,
        onPressed: action.onPressed,
        tooltip: action.tooltip,
        primary: action.primary,
        selected: action.selected,
        child: action.child,
      );
    }
    return action;
  }

  List<Widget> _buildFloatingTrailingGroups(List<Widget> actions) {
    final iconSlots = <Widget>[];
    final standalonePills = <Widget>[];

    for (final action in actions) {
      if (_isIconAction(action)) {
        iconSlots.add(_toFloatingIconSlot(action));
      } else {
        standalonePills.add(_toFloatingPill(action));
      }
    }
    if (widget.primaryAction != null) {
      standalonePills.add(_toFloatingPill(widget.primaryAction!));
    }

    return (
      iconSlots: iconSlots,
      standalonePills: standalonePills,
    )._coalesce();
  }

  Widget _buildTitleWidget(
    BuildContext context, {
    required bool useFloating,
    required bool canAnimate,
    required bool centerInFloating,
  }) {
    if (widget.titleIsControl) return widget.title;

    final fontSize = useFloating || widget.showTitleOnlyWhenScrolled
        ? 17.0
        : 16.0;
    final Widget built = SizedBox(
      height: widget.controlExtent,
      child: Align(
        alignment: centerInFloating ? Alignment.center : Alignment.centerLeft,
        widthFactor: centerInFloating ? 1.0 : null,
        child: DefaultTextStyle.merge(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
          child: widget.title,
        ),
      ),
    );

    if (!widget.showTitleOnlyWhenScrolled) return built;

    final progress = _titleProgress(canAnimate);
    final dy = canAnimate ? (1.0 - progress) * 6.0 : 0.0;
    return IgnorePointer(
      ignoring: progress < 0.5,
      child: ExcludeSemantics(
        excluding: progress == 0.0,
        child: Opacity(
          opacity: progress,
          child: Transform.translate(offset: Offset(0, dy), child: built),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final page = Theme.of(context).scaffoldBackgroundColor;
    final route = ModalRoute.of(context);
    final canPop = route?.impliesAppBarDismissal ?? false;
    final isClose = route is PageRoute && route.fullscreenDialog;
    final actions = widget.actions ?? const [];
    final rowHeight = widget.preferredSize.height;
    final useFloating = widget.floatingGlass ?? AppPageBar.useFloatingGlassBar;
    final canAnimate =
        AppGlassScope.of(context).canAnimate &&
        !MediaQuery.disableAnimationsOf(context);
    final duration = appMotion(context, const Duration(milliseconds: 220));

    final Widget barBody;
    if (useFloating) {
      final leading = canPop
          ? AppGlassButton.icon(
              tooltip: isClose ? '关闭' : '返回',
              icon: Icon(isClose ? AppIcons.close : AppIcons.backFor(context)),
              onPressed: () => Navigator.maybePop(context),
            )
          : null;

      final maxTrailing = leading != null ? 2 : 3;
      final rawGroups = _buildFloatingTrailingGroups(actions);
      final List<Widget> trailingGroups;
      if (rawGroups.length <= maxTrailing) {
        trailingGroups = rawGroups;
      } else {
        // Enforce at most 3 floating groups across the bar by merging overflow
        // non-primary controls into a single AppGlassGroup capsule.
        final keptLast = rawGroups.last;
        final mergedChildren = <Widget>[
          for (final g in rawGroups.take(rawGroups.length - 1))
            if (g is AppGlassGroup) ...g.children else g,
        ];
        trailingGroups = [
          AppGlassGroup(
            height: AppPageBar.floatingGroupHeight,
            children: mergedChildren,
          ),
          keptLast,
        ];
      }

      final centerTitle =
          widget.showTitleOnlyWhenScrolled && !canPop && !widget.titleIsControl;
      final titleWidget = _buildTitleWidget(
        context,
        useFloating: true,
        canAnimate: canAnimate,
        centerInFloating: centerTitle,
      );

      final inlineTrailing = !widget.actionsBelow && trailingGroups.isNotEmpty
          ? AppGlassGroup.floatingScope(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: trailingGroups,
              ),
            )
          : null;

      barBody = Padding(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: math.max(widget.controlExtent, 48.0),
              child: CustomMultiChildLayout(
                delegate: _FloatingBarLayoutDelegate(centerTitle: centerTitle),
                children: [
                  if (leading != null)
                    LayoutId(id: _BarSlot.leading, child: leading),
                  LayoutId(id: _BarSlot.title, child: titleWidget),
                  if (inlineTrailing != null)
                    LayoutId(id: _BarSlot.trailing, child: inlineTrailing),
                ],
              ),
            ),
            if (trailingGroups.isNotEmpty && widget.actionsBelow) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: AppGlassGroup.floatingScope(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: trailingGroups,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    } else {
      final inlineActions = [
        ...actions,
        if (widget.primaryAction != null) widget.primaryAction!,
      ];
      barBody = Padding(
        padding: EdgeInsets.fromLTRB(12, top + 10, 12, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              spacing: 8,
              children: [
                if (canPop) ...[
                  AppButton.icon(
                    tooltip: isClose ? '关闭' : '返回',
                    icon: Icon(
                      isClose
                          ? AppIcons.close
                          : AppIcons.backFor(context, adaptive: false),
                    ),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ],
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _buildTitleWidget(
                      context,
                      useFloating: false,
                      canAnimate: canAnimate,
                      centerInFloating: false,
                    ),
                  ),
                ),
                if (inlineActions.isNotEmpty && !widget.actionsBelow) ...[
                  ...inlineActions,
                ],
              ],
            ),
            if (inlineActions.isNotEmpty && widget.actionsBelow) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: inlineActions,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return AnimatedSlide(
      offset: _hidden ? const Offset(0, -1.6) : Offset.zero,
      duration: duration,
      curve: AppCurves.standard,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Hides text scrolled beneath the controls; the veil never sits
          // on the empty region above the window's top edge.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top + rowHeight + 24,
            child: AppScrollEdge(
              side: AppScrollEdgeSide.top,
              extent: top + rowHeight + 24,
              visible: _scrolled,
              color: page,
              progressiveBlur: useFloating ? true : null,
            ),
          ),
          barBody,
        ],
      ),
    );
  }
}

extension on ({List<Widget> iconSlots, List<Widget> standalonePills}) {
  List<Widget> _coalesce() => [
    if (iconSlots.isNotEmpty)
      AppGlassGroup(
        height: AppPageBar.floatingGroupHeight,
        children: iconSlots,
      ),
    ...standalonePills,
  ];
}

/// List padding that clears the floating page bar and the bottom navigation,
/// both of which the shell and [AppPageBar] report through MediaQuery. Call it
/// with a context inside the Scaffold body; the page's own context sits
/// outside the Scaffold and does not include the bar.
EdgeInsets pageInsets(
  BuildContext context, {
  double horizontal = 16,
  double top = 8,
  double bottom = 24,
}) {
  final padding = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(
    horizontal,
    padding.top + top,
    horizontal,
    padding.bottom + bottom,
  );
}
