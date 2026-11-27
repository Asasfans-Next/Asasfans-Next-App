// Release-to-commit handling and the tab-bar-plus-action layout adapted from
// LoveIwara (MIT). See third_party/LoveIwara-LICENSE. Routes are our own.
import 'dart:async';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../theme/app_icons.dart';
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
  }) : assert(selected >= 0 && selected < 5);

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;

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

class _AppGlassNavigationState extends State<AppGlassNavigation> {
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

  @override
  void dispose() {
    for (final node in focus) {
      node.dispose();
    }
    super.dispose();
  }

  void _activate(int index) =>
      index == labels.length ? widget.onTools() : widget.onSelect(index);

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
      Icon(
        AppGlassNavigation.icons[i],
        size: AppGlassNavigation.iconSize,
        fill: selected ? 1.0 : 0.0,
        weight: selected ? 500 : 400,
      ),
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
  Widget build(BuildContext context) => LayoutBuilder(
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
      return _buildExpandedBar(
        context,
        usesLiquid: policy.usesLiquid,
        colors: colors,
        height: height,
        toolsSize: toolsSize,
        labelWidth: labelWidth,
      );
    },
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
    this.expanded = false,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;
  final bool expanded;

  static const width = 76.0;
  static const expandedWidth = 200.0;
  static double widthFor({required bool expanded}) =>
      expanded ? expandedWidth : width;

  Widget _item(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    final foreground = AppGlassSurface.foregroundColor(colors.brightness);
    final iconWidget = Icon(
      icon,
      size: AppGlassNavigation.iconSize,
      fill: active ? 1.0 : 0.0,
      weight: active ? 500 : 400,
    );
    if (expanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Semantics(
          selected: active,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: AppShape.control,
              backgroundColor: active ? colors.primaryContainer : null,
              foregroundColor: active ? colors.onPrimaryContainer : foreground,
            ),
            child: Row(
              children: [
                iconWidget,
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? colors.onPrimaryContainer : foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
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
              iconWidget,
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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = AppGlassSurface.foregroundColor(colors.brightness);
    if (expanded) {
      return AppGlassSurface(
        radius: 26,
        child: SizedBox(
          width: expandedWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/brand/asasfans_mark.png',
                        width: 28,
                        height: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Asasfans',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: foreground,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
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
                  child: Divider(
                    indent: 10,
                    endIndent: 10,
                    color: colors.outlineVariant,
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
    return AppGlassSurface(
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
                  child: Divider(color: colors.outlineVariant),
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
}
