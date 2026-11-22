// Release-to-commit handling and the tab-bar-plus-action layout adapted from
// LoveIwara (MIT). See third_party/LoveIwara-LICENSE. Routes are our own.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../theme/app_icons.dart';
import '../app_haptics.dart';
import '../app_motion.dart';
import '../app_pressable.dart';
import 'app_glass_scope.dart';
import 'app_glass_style.dart';
import 'app_glass_surface.dart';

/// The five routes as one capsule, with Tools as a separate round action on
/// the same glass layer. Tools is never a tab, so the indicator cannot land
/// on it. Indices are shell branch indices.
class AppGlassNavigation extends StatefulWidget {
  const AppGlassNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onTools,
    this.collapsed = false,
    this.onExpand,
    this.inlineAccessory,
  }) : assert(selected >= 0 && selected < 5);

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;

  /// D5: when true, collapses the 5-tab capsule into a single round active-tab
  /// button on the left, places [inlineAccessory] (compact mini-player when
  /// music is active) in the middle on the same row, and keeps the round
  /// Tools button visible on the right.
  final bool collapsed;
  final VoidCallback? onExpand;
  final Widget? inlineAccessory;

  /// 56 at 1x: a 48 tab (22 icon + 11 label) inside the 4 px indicator
  /// inset. Only the label line grows with the text scale.
  static double heightFor(TextScaler scaler) => 40 + scaler.scale(16);
  static const iconSize = 22.0;

  /// Shared with the desktop sidebar.
  static const labels = ['今日', '内容', '音乐', '日历', '我的'];
  static const icons = [
    AppIcons.today,
    AppIcons.content,
    AppIcons.music,
    AppIcons.calendar,
    AppIcons.mine,
  ];
  static const toolsLabel = '工具';

  @override
  State<AppGlassNavigation> createState() => _AppGlassNavigationState();
}

class _AppGlassNavigationState extends State<AppGlassNavigation>
    with SingleTickerProviderStateMixin {
  static const labels = AppGlassNavigation.labels;
  int? pointer;
  Offset down = Offset.zero;
  bool moved = false;
  bool cancelled = false;
  int? pending;
  bool pendingWhileDown = false;
  int? visual;
  bool scheduled = false;
  final focus = List.generate(6, (_) => FocusNode());
  final FocusNode _collapsedTabFocus = FocusNode();
  late final AnimationController _collapse = AnimationController.unbounded(
    value: widget.collapsed ? 1.0 : 0.0,
    vsync: this,
  );

  @override
  void dispose() {
    _collapse.dispose();
    _collapsedTabFocus.dispose();
    for (final node in focus) {
      node.dispose();
    }
    super.dispose();
  }

  void _activate(int index) =>
      index == labels.length ? widget.onTools() : widget.onSelect(index);

  void _handleExpand() {
    unawaited(AppHaptics.selection(context));
    widget.onExpand?.call();
  }

  // One transparent slot per control owns keyboard focus, keys and semantics
  // across both liquid and solid modes, preserving focus across material
  // switches and showing the focus ring only during keyboard traversal.
  Widget _slot(int index) {
    final node = focus[index];
    final ring =
        node.hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      label: index == labels.length
          ? AppGlassNavigation.toolsLabel
          : labels[index],
      button: true,
      focusable: true,
      focused: node.hasFocus,
      selected: index == labels.length ? null : widget.selected == index,
      onTap: () => _activate(index),
      child: IgnorePointer(
        child: Focus(
          focusNode: node,
          includeSemantics: false,
          onFocusChange: (_) => setState(() {}),
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.space)) {
              _activate(index);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  AppTokens.navIndicatorRadius,
                ),
                border: ring
                    ? Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      )
                    : null,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(AppGlassNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) visual = null;
    if (oldWidget.collapsed != widget.collapsed) {
      pointer = pending = visual = null;
      moved = cancelled = pendingWhileDown = false;
      unawaited(
        _collapse.springTo(
          context,
          widget.collapsed ? 1.0 : 0.0,
          spring: AppSprings.snappy,
        ),
      );
    }
  }

  void _select(int index) {
    if (cancelled) return;
    pending = index;
    pendingWhileDown = pointer != null;
    setState(() => visual = index);
    if (pointer == null) _scheduleCommit();
  }

  void _scheduleCommit() {
    if (scheduled) return;
    scheduled = true;
    // Listener runs before the library's release recognizer. Let its final
    // selection replace a speculative tap-down before changing the route.
    scheduleMicrotask(() {
      scheduled = false;
      if (!mounted || pointer != null) return;
      final index = pending;
      final stalePress = moved && pendingWhileDown;
      final wasCancelled = cancelled;
      pending = null;
      moved = cancelled = pendingWhileDown = false;
      setState(() => visual = null);
      if (wasCancelled || index == null || stalePress) return;
      if (index != widget.selected) widget.onSelect(index);
    });
  }

  Widget _label(int i, bool selected, double width) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(AppGlassNavigation.icons[i], size: AppGlassNavigation.iconSize),
      const SizedBox(height: 1.5),
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width + 8),
        child: Text(
          labels[i],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            height: 1.1,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    ],
  );

  Widget _activeBadgeIcon(ColorScheme colors, {required bool liquid}) {
    final pillFill = liquid
        ? AppTheme.dianaPink.withValues(alpha: .38)
        : colors.primaryContainer;
    final iconColor = liquid ? colors.primary : colors.onPrimaryContainer;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: pillFill, shape: AppShape.circle),
        child: Center(
          child: Icon(
            AppGlassNavigation.icons[widget.selected],
            size: AppGlassNavigation.iconSize,
            color: iconColor,
          ),
        ),
      ),
    );
  }

  Widget _collapsedActiveButton(
    BuildContext context, {
    required double size,
    required ColorScheme colors,
    required bool liquid,
  }) {
    final surface = AppGlassSurface(
      radius: size / 2,
      shape: const LiquidOval(),
      solidShape: AppShape.circle,
      settings: AppGlassStyle.settings(colors.brightness, shadow: true),
      child: SizedBox.square(
        dimension: size,
        child: _activeBadgeIcon(colors, liquid: liquid),
      ),
    );
    return Tooltip(
      message: '展开导航栏',
      excludeFromSemantics: true,
      child: AppPressable(
        key: const ValueKey('dock-collapsed-active-tab'),
        onTap: _handleExpand,
        shape: AppShape.circle,
        focusNode: _collapsedTabFocus,
        semanticLabel: '${labels[widget.selected]}，展开导航栏',
        selected: true,
        child: surface,
      ),
    );
  }

  Widget _collapsedToolsButton(
    BuildContext context, {
    required double size,
    required ColorScheme colors,
    required bool liquid,
  }) {
    final surface = AppGlassSurface(
      radius: size / 2,
      shape: const LiquidOval(),
      solidShape: AppShape.circle,
      settings: AppGlassStyle.settings(colors.brightness, shadow: true),
      foreground: liquid ? colors.onSurface : null,
      child: SizedBox.square(
        dimension: size,
        child: const Center(
          child: Icon(AppIcons.tools, size: AppGlassNavigation.iconSize),
        ),
      ),
    );
    return Tooltip(
      message: AppGlassNavigation.toolsLabel,
      excludeFromSemantics: true,
      child: AppPressable(
        key: const ValueKey('dock-collapsed-tools'),
        onTap: widget.onTools,
        shape: AppShape.circle,
        focusNode: focus[labels.length],
        semanticLabel: AppGlassNavigation.toolsLabel,
        child: surface,
      ),
    );
  }

  Widget _fiveTabStripContent({
    required double height,
    required double labelWidth,
    required ColorScheme colors,
    required bool liquid,
  }) => SizedBox(
    height: height,
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: widget.selected == i
                      ? (liquid
                            ? AppTheme.dianaPink.withValues(alpha: .38)
                            : colors.primaryContainer)
                      : null,
                  shape: AppShape.pill,
                ),
                child: Center(
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: widget.selected == i
                          ? (liquid
                                ? colors.primary
                                : colors.onPrimaryContainer)
                          : (liquid
                                ? colors.onSurfaceVariant
                                : AppGlassSurface.foregroundColor(
                                    colors.brightness,
                                  )),
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: widget.selected == i
                            ? (liquid
                                  ? colors.primary
                                  : colors.onPrimaryContainer)
                            : (liquid
                                  ? colors.onSurfaceVariant
                                  : AppGlassSurface.foregroundColor(
                                      colors.brightness,
                                    )),
                      ),
                      child: _label(i, widget.selected == i, labelWidth),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _buildExpandedBar(
    BuildContext context, {
    required bool usesLiquid,
    required ColorScheme colors,
    required double height,
    required double toolsSize,
    required double labelWidth,
  }) {
    final Widget bar;
    if (!usesLiquid) {
      pointer = pending = visual = null;
      moved = cancelled = pendingWhileDown = false;
      bar = Row(
        children: [
          Expanded(
            child: AppGlassSurface(
              radius: height / 2,
              child: SizedBox(
                height: height,
                child: Row(
                  children: [
                    for (var i = 0; i < labels.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: TextButton(
                            onPressed: () => widget.onSelect(i),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: const StadiumBorder(),
                              // The pink tint every selected choice
                              // uses, as the liquid bar's indicator.
                              backgroundColor: widget.selected == i
                                  ? colors.primaryContainer
                                  : null,
                              foregroundColor: widget.selected == i
                                  ? colors.onPrimaryContainer
                                  : AppGlassSurface.foregroundColor(
                                      colors.brightness,
                                    ),
                              minimumSize: Size(48, height - 8),
                            ),
                            child: _label(i, widget.selected == i, labelWidth),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          AppGlassSurface(
            radius: toolsSize / 2,
            child: SizedBox.square(
              dimension: toolsSize,
              child: IconButton(
                onPressed: widget.onTools,
                icon: const Icon(
                  AppIcons.tools,
                  size: AppGlassNavigation.iconSize,
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      bar = Listener(
        onPointerDown: (event) {
          if (pointer != null) {
            cancelled = true;
            pending = null;
            return;
          }
          pointer = event.pointer;
          down = event.position;
          moved = cancelled = false;
        },
        onPointerMove: (event) {
          if (event.pointer == pointer &&
              (event.position - down).distance > kTouchSlop) {
            moved = true;
          }
        },
        onPointerUp: (event) {
          if (event.pointer != pointer) return;
          pointer = null;
          _scheduleCommit();
        },
        onPointerCancel: (event) {
          if (event.pointer != pointer) return;
          pointer = null;
          cancelled = true;
          pending = null;
          _scheduleCommit();
        },
        child: GlassTabBar.bottom(
          tabs: [
            for (var i = 0; i < labels.length; i++)
              GlassTab(
                semanticLabel: labels[i],
                icon: _label(i, false, labelWidth),
                activeIcon: _label(i, true, labelWidth),
              ),
          ],
          selectedIndex: visual ?? widget.selected,
          onTabSelected: _select,
          extraButton: GlassTabBarExtraButton(
            icon: const Icon(AppIcons.tools, size: AppGlassNavigation.iconSize),
            label: AppGlassNavigation.toolsLabel,
            onTap: widget.onTools,
            size: toolsSize,
            iconColor: colors.onSurface,
          ),
          spacing: 12,
          horizontalPadding: 0,
          verticalPadding: 0,
          barHeight: height,
          barBorderRadius: height / 2,
          iconSize: AppGlassNavigation.iconSize,
          magnification: 1.15,
          settings: AppGlassStyle.settings(colors.brightness, shadow: true),
          quality: AppGlassStyle.qualityOf(context),
          backgroundQuality: AppGlassStyle.qualityOf(context),
          selectedIconColor: colors.primary,
          unselectedIconColor: colors.onSurfaceVariant,
          indicatorColor: AppTheme.dianaPink.withValues(alpha: .38),
          maskingQuality: MaskingQuality.high,
        ),
      );
    }
    return Stack(
      children: [
        ExcludeFocus(child: ExcludeSemantics(child: bar)),
        Positioned.fill(
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++) Expanded(child: _slot(i)),
              const SizedBox(width: 12),
              SizedBox(width: toolsSize, child: _slot(labels.length)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => LayoutBuilder(
      builder: (context, constraints) {
        final policy = AppGlassScope.of(context);
        final colors = Theme.of(context).colorScheme;
        // Grow the bar for large type instead of clamping accessibility text.
        final height = AppGlassNavigation.heightFor(
          MediaQuery.textScalerOf(context),
        );
        // The round Tools button is as tall as the capsule beside it.
        final toolsSize = height;
        final labelWidth =
            ((constraints.maxWidth - toolsSize - 12) / labels.length - 8).clamp(
              0.0,
              double.infinity,
            );

        return AnimatedBuilder(
          animation: _collapse,
          builder: (context, _) {
            final rawT = _collapse.value;
            final settledExpanded =
                !widget.collapsed &&
                !_collapse.isAnimating &&
                rawT.abs() < 0.002;
            if (settledExpanded) {
              return _buildExpandedBar(
                context,
                usesLiquid: policy.usesLiquid,
                colors: colors,
                height: height,
                toolsSize: toolsSize,
                labelWidth: labelWidth,
              );
            }

            final settledCollapsed =
                widget.collapsed &&
                !_collapse.isAnimating &&
                (rawT - 1.0).abs() < 0.002;
            if (settledCollapsed) {
              return SizedBox(
                height: height,
                child: Row(
                  children: [
                    _collapsedActiveButton(
                      context,
                      size: height,
                      colors: colors,
                      liquid: policy.usesLiquid,
                    ),
                    Expanded(
                      child: widget.inlineAccessory == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Center(child: widget.inlineAccessory!),
                            ),
                    ),
                    _collapsedToolsButton(
                      context,
                      size: toolsSize,
                      colors: colors,
                      liquid: policy.usesLiquid,
                    ),
                  ],
                ),
              );
            }

            // Smooth spring morph between expanded 5-tab capsule and collapsed
            // single round active-tab button.
            final p = rawT.clamp(0.0, 1.0);
            final maxCapsuleWidth = math.max(
              height,
              constraints.maxWidth - toolsSize - 12,
            );
            final capsuleWidth =
                (maxCapsuleWidth + (height - maxCapsuleWidth) * rawT).clamp(
                  height,
                  maxCapsuleWidth,
                );
            final middleAvailable = math.max(
              0.0,
              constraints.maxWidth - capsuleWidth - toolsSize,
            );
            final settledMiddleWidth = math.max(
              0.0,
              constraints.maxWidth - height - toolsSize - 20,
            );
            final tabsFade = (1.0 - p * 2.2).clamp(0.0, 1.0);
            final collapsedFade = ((p - 0.35) / 0.65).clamp(0.0, 1.0);

            return SizedBox(
              height: height,
              child: Row(
                children: [
                  SizedBox(
                    width: capsuleWidth,
                    height: height,
                    child: AppGlassSurface(
                      radius: height / 2,
                      shape: const LiquidRoundedRectangle(
                        borderRadius: AppTokens.pillRadius,
                      ),
                      solidShape: AppShape.pill,
                      settings: AppGlassStyle.settings(
                        colors.brightness,
                        shadow: true,
                      ),
                      child: ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (tabsFade > 0)
                              Opacity(
                                opacity: tabsFade,
                                child: OverflowBox(
                                  minWidth: maxCapsuleWidth,
                                  maxWidth: maxCapsuleWidth,
                                  minHeight: height,
                                  maxHeight: height,
                                  alignment: Alignment.centerLeft,
                                  child: _fiveTabStripContent(
                                    height: height,
                                    labelWidth: labelWidth,
                                    colors: colors,
                                    liquid: policy.usesLiquid,
                                  ),
                                ),
                              ),
                            if (collapsedFade > 0)
                              Opacity(
                                opacity: collapsedFade,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SizedBox.square(
                                    dimension: height,
                                    child: _activeBadgeIcon(
                                      colors,
                                      liquid: policy.usesLiquid,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: middleAvailable,
                    height: height,
                    child:
                        widget.inlineAccessory != null &&
                            settledMiddleWidth > 0 &&
                            collapsedFade > 0
                        ? ClipRect(
                            child: Opacity(
                              opacity: collapsedFade,
                              child: Transform.scale(
                                scale: 0.92 + 0.08 * collapsedFade,
                                child: OverflowBox(
                                  minWidth: settledMiddleWidth,
                                  maxWidth: settledMiddleWidth,
                                  minHeight: height,
                                  maxHeight: height,
                                  alignment: Alignment.center,
                                  child: widget.inlineAccessory,
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                  _collapsedToolsButton(
                    context,
                    size: toolsSize,
                    colors: colors,
                    liquid: policy.usesLiquid,
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}

/// The desktop navigation: a floating glass rail beside the content, the
/// vertical counterpart of the phone bar. Tools sits apart below the routes.
class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onTools,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;

  static const width = 76.0;

  Widget _item(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    final foreground = AppGlassSurface.foregroundColor(colors.brightness);
    // Compact enough that the rail and the player folded under it fit a
    // window about 600 tall without the rail scrolling.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Semantics(
        selected: active,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: const Size(64, 52),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            shape: AppShape.card,
            backgroundColor: active ? colors.primaryContainer : null,
            foregroundColor: active ? colors.onPrimaryContainer : foreground,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppGlassNavigation.iconSize),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppGlassSurface(
    radius: 30,
    child: SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/brand/asasfans_mark.png',
              width: 32,
              height: 32,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < AppGlassNavigation.labels.length; i++)
              _item(
                context,
                icon: AppGlassNavigation.icons[i],
                label: AppGlassNavigation.labels[i],
                active: selected == i,
                onPressed: () => onSelect(i),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                width: 32,
                child: Divider(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            _item(
              context,
              icon: AppIcons.tools,
              label: AppGlassNavigation.toolsLabel,
              active: false,
              onPressed: onTools,
            ),
          ],
        ),
      ),
    ),
  );
}
