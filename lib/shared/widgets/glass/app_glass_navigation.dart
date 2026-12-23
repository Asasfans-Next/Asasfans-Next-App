// Release-to-commit handling and the tab-bar-plus-action layout adapted from
// LoveIwara (MIT). See third_party/LoveIwara-LICENSE. Routes are our own.
import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../theme/app_icons.dart';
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
  }) : assert(selected >= 0 && selected < 5);

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;

  /// 56 at 1x: a 48 tab (22 icon + 11 label) inside the 4 px indicator
  /// inset. Only the label line grows with the text scale.
  static double heightFor(TextScaler scaler) => 40 + scaler.scale(16);
  static const iconSize = 22.0;

  /// Shared with the desktop sidebar.
  static const labels = ['今日', '内容', '电台', '日历', '我的'];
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
                              // Where one is: the accent's words on a
                              // neutral plate, as the liquid bar's.
                              backgroundColor: widget.selected == i
                                  ? colors.onSurface.withValues(alpha: .08)
                                  : null,
                              foregroundColor: widget.selected == i
                                  ? colors.primary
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
          indicatorColor: colors.onSurface.withValues(alpha: .10),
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

/// Live item counts shown beside library rows in the expanded desktop
/// sidebar. Zero counts stay hidden to keep rows uncluttered.
class SidebarCounts {
  const SidebarCounts({this.savedItems = 0, this.watchLater = 0});

  final int savedItems;
  final int watchLater;
}

/// The desktop navigation: a full-height structural sidebar pane. From `840`
/// up it defaults to a `216`-wide grouped workspace sidebar with quick search,
/// direct channel/library links, and bottom utilities, and can fold down to a
/// `76`-wide compact rail via button or `⌘\`.
class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onTools,
    this.expanded = false,
    this.location,
    this.counts = const SidebarCounts(),
    this.onNavigate,
    this.onBranchRoot,
    this.onSearch,
    this.canToggleCollapse = false,
    this.onToggleCollapse,
    this.onToggleTheme,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onTools;
  final bool expanded;
  final String? location;
  final SidebarCounts counts;
  final ValueChanged<String>? onNavigate;
  final void Function(int branch, String rootPath)? onBranchRoot;
  final VoidCallback? onSearch;
  final bool canToggleCollapse;
  final VoidCallback? onToggleCollapse;
  final VoidCallback? onToggleTheme;

  static const width = 76.0;
  static const expandedWidth = 216.0;
  static double widthFor({required bool expanded}) =>
      expanded ? expandedWidth : width;

  static Color paneColor(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFF151518)
      : const Color(0xFFEEEDF2);

  Uri get _location => Uri.parse(
    location ??
        const ['/today', '/content', '/music', '/calendar', '/mine'][selected
            .clamp(0, 4)],
  );

  String get _path => _location.path;

  bool _startsWith(String prefix) =>
      _path == prefix || _path.startsWith('$prefix/');

  bool _isContentChannel(String slug) {
    if (selected != 1) return false;
    if (slug == 'fanart') {
      return _path == '/content' || _startsWith('/content/fanart');
    }
    return _startsWith('/content/$slug');
  }

  /// The radio's sections the sidebar lists: the page's `tab` query, the
  /// label, the icon.
  static const _musicTabs = [
    ('songs', '曲库', AppIcons.music),
    ('sessions', '场次', AppIcons.recordings),
    ('works', '作品', AppIcons.vocalStudio),
    ('playlists', '歌单', AppIcons.queue),
    ('review', '回顾', AppIcons.ranking),
  ];

  /// The radio section the current page belongs to: the page's own `tab`,
  /// or for a page under the radio, 歌单 for the songs kept, recent and
  /// downloaded and the playlists, 场次 for a session, 作品 for a work. A
  /// member's page belongs to none.
  String? get _musicTab {
    if (selected != 2) return null;
    if (_path == '/music') return _location.queryParameters['tab'];
    if (_startsWith('/music/favorites') ||
        _startsWith('/music/recent') ||
        _startsWith('/music/downloads') ||
        _startsWith('/music/catalog')) {
      return 'playlists';
    }
    if (_startsWith('/music/sessions')) return 'sessions';
    if (_startsWith('/music/works')) return 'works';
    return null;
  }

  bool get _isMineRoot =>
      selected == 4 &&
      !_startsWith('/mine/saved') &&
      !_startsWith('/mine/later') &&
      !_startsWith('/mine/history') &&
      !_startsWith('/mine/settings');

  void _go(String targetPath) {
    if (onNavigate != null) {
      onNavigate!(targetPath);
    }
  }

  void _goRoot(int branch, String rootPath) {
    if (onBranchRoot != null) {
      onBranchRoot!(branch, rootPath);
    } else {
      onSelect(branch);
    }
  }

  Widget _searchBar(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        theme.platform == TargetPlatform.macOS ||
        theme.platform == TargetPlatform.iOS;
    final showKeycap = MediaQuery.textScalerOf(context).scale(1) <= 1.25;
    final fieldFill = dark ? const Color(0xFF202025) : const Color(0xFFE2E0E8);
    final keycapFill = dark
        ? const Color(0xFF2C2C33)
        : Colors.white.withValues(alpha: .72);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: AppPressable(
              onTap: onSearch,
              shape: AppShape.small,
              pressScale: 0.985,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: fieldFill,
                  shape: AppShape.border(
                    AppTokens.smallRadius,
                    side: BorderSide(
                      color: colors.outlineVariant.withValues(
                        alpha: dark ? .65 : .55,
                      ),
                    ),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 34),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          AppIcons.search,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '搜索',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (showKeycap) ...[
                          const SizedBox(width: 4),
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: keycapFill,
                              shape: AppShape.border(
                                AppTokens.nestedThumbRadius,
                                side: BorderSide(
                                  color: colors.outlineVariant.withValues(
                                    alpha: .45,
                                  ),
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              child: Text(
                                apple ? '⌘F' : 'Ctrl F',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFeatures: AppTheme.tabular,
                                  color: colors.onSurfaceVariant.withValues(
                                    alpha: .85,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (canToggleCollapse && onToggleCollapse != null) ...[
            const SizedBox(width: 6),
            _utilityButton(
              context,
              tooltip: '收起侧栏',
              icon: AppIcons.collapseSidebar,
              active: false,
              onPressed: onToggleCollapse!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionHeader(
    BuildContext context,
    String title, {
    IconData? trailingIcon,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: colors.onSurfaceVariant.withValues(alpha: .78),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (trailingIcon != null)
            Icon(
              trailingIcon,
              size: 13,
              fill: 0.0,
              color: colors.onSurfaceVariant.withValues(alpha: .65),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 9, bottom: 1),
      child: onTap == null
          ? content
          : AppPressable(
              onTap: onTap,
              radius: AppTokens.nestedThumbRadius,
              pressScale: 0.985,
              child: content,
            ),
    );
  }

  Widget _utilityButton(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required bool active,
    required VoidCallback onPressed,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final activeBg = dark ? AppTokens.controlDark : Colors.white;
    final activeBorder = dark
        ? colors.outlineVariant
        : colors.outlineVariant.withValues(alpha: .85);
    return Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: onPressed,
        selected: active,
        shape: AppShape.small,
        pressScale: 0.96,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: active ? activeBg : null,
            shape: AppShape.border(
              AppTokens.smallRadius,
              side: active ? BorderSide(color: activeBorder) : BorderSide.none,
            ),
          ),
          child: SizedBox.square(
            dimension: 33,
            child: Icon(
              icon,
              size: 18,
              color: active ? colors.primary : colors.onSurfaceVariant,
              fill: active ? 1.0 : 0.0,
              weight: active ? 500 : 400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onPressed,
    int? count,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final activeBg = dark ? AppTokens.controlDark : Colors.white;
    final activeBorder = dark
        ? colors.outlineVariant
        : colors.outlineVariant.withValues(alpha: .85);
    final activeShadows = dark
        ? const <BoxShadow>[]
        : const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 6,
              offset: Offset(0, 1),
            ),
          ];
    final activeInk = colors.primary;
    final inactiveIcon = colors.onSurfaceVariant;
    final inactiveText = colors.onSurface.withValues(alpha: .86);
    final shape = AppShape.border(
      AppTokens.smallRadius,
      side: active ? BorderSide(color: activeBorder) : BorderSide.none,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: AppPressable(
        onTap: onPressed,
        selected: active,
        shape: AppShape.small,
        pressScale: 0.985,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: active ? activeBg : null,
            shape: shape,
            shadows: active ? activeShadows : const [],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 33),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? activeInk : inactiveIcon,
                    fill: active ? 1.0 : 0.0,
                    weight: active ? 500 : 400,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active
                            ? (dark ? colors.onSurface : activeInk)
                            : inactiveText,
                      ),
                    ),
                  ),
                  if (count != null && count > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFeatures: AppTheme.tabular,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active
                            ? (dark
                                  ? colors.onSurfaceVariant
                                  : activeInk.withValues(alpha: .82))
                            : colors.onSurfaceVariant.withValues(alpha: .72),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onPressed,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final activeBg = dark ? AppTokens.controlDark : Colors.white;
    final activeBorder = dark
        ? colors.outlineVariant
        : colors.outlineVariant.withValues(alpha: .85);
    final activeShadows = dark
        ? const <BoxShadow>[]
        : const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 6,
              offset: Offset(0, 1),
            ),
          ];
    final activeInk = colors.primary;
    final compactShape = AppShape.border(
      AppTokens.controlRadius,
      side: active ? BorderSide(color: activeBorder) : BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: AppPressable(
        onTap: onPressed,
        selected: active,
        shape: AppShape.control,
        pressScale: 0.98,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: active ? activeBg : null,
            shape: compactShape,
            shadows: active ? activeShadows : const [],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 60, minHeight: 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: active ? activeInk : colors.onSurfaceVariant,
                    fill: active ? 1.0 : 0.0,
                    weight: active ? 500 : 400,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active
                          ? (dark ? colors.onSurface : activeInk)
                          : colors.onSurface.withValues(alpha: .84),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactIconAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Tooltip(
        message: tooltip,
        child: AppPressable(
          onTap: onPressed,
          shape: AppShape.small,
          pressScale: 0.96,
          child: SizedBox(
            height: 34,
            child: Center(
              child: Icon(icon, size: 19, color: colors.onSurfaceVariant),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded(BuildContext context, {required bool bounded}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final groups = <Widget>[
      _row(
        context,
        icon: AppIcons.today,
        label: '今日',
        active: selected == 0,
        onPressed: () => _goRoot(0, '/today'),
      ),
      _row(
        context,
        icon: AppIcons.calendar,
        label: '日历',
        active: selected == 3,
        onPressed: () => _goRoot(3, '/calendar'),
      ),
      _sectionHeader(
        context,
        '内容',
        trailingIcon: AppIcons.content,
        onTap: () => onSelect(1),
      ),
      _row(
        context,
        icon: AppIcons.fanart,
        label: '二创',
        active: _isContentChannel('fanart'),
        onPressed: () => _go('/content/fanart'),
      ),
      _row(
        context,
        icon: AppIcons.watchExternal,
        label: '视频',
        active: _isContentChannel('videos'),
        onPressed: () => _go('/content/videos'),
      ),
      _row(
        context,
        icon: AppIcons.dynamics,
        label: '动态',
        active: _isContentChannel('dynamics'),
        onPressed: () => _go('/content/dynamics'),
      ),
      _row(
        context,
        icon: AppIcons.wiki,
        label: '小说',
        active: _isContentChannel('novels'),
        onPressed: () => _go('/content/novels'),
      ),
      _sectionHeader(
        context,
        '电台',
        trailingIcon: AppIcons.studio,
        onTap: () => _go('/music'),
      ),
      for (final (tab, label, icon) in _musicTabs)
        _row(
          context,
          icon: icon,
          label: label,
          active: _musicTab == tab,
          onPressed: () => _go('/music?tab=$tab'),
        ),
      _sectionHeader(context, '资料库'),
      _row(
        context,
        icon: AppIcons.mine,
        label: '我的',
        active: _isMineRoot,
        onPressed: () => _goRoot(4, '/mine'),
      ),
      _row(
        context,
        icon: AppIcons.saved,
        label: '我的收藏',
        count: counts.savedItems,
        active: _startsWith('/mine/saved'),
        onPressed: () => _go('/mine/saved'),
      ),
      _row(
        context,
        icon: AppIcons.watchLater,
        label: '稍后看',
        count: counts.watchLater,
        active: _startsWith('/mine/later'),
        onPressed: () => _go('/mine/later'),
      ),
      _row(
        context,
        icon: AppIcons.history,
        label: '历史记录',
        active: _startsWith('/mine/history'),
        onPressed: () => _go('/mine/history'),
      ),
    ];

    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 5),
          child: Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: .75),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: _row(
                  context,
                  icon: AppIcons.tools,
                  label: AppGlassNavigation.toolsLabel,
                  active: false,
                  onPressed: onTools,
                ),
              ),
              if (onToggleTheme != null) ...[
                const SizedBox(width: 4),
                _utilityButton(
                  context,
                  tooltip: dark ? '侧栏切换浅色' : '侧栏切换深色',
                  icon: dark ? AppIcons.lightMode : AppIcons.darkMode,
                  active: false,
                  onPressed: onToggleTheme!,
                ),
              ],
              if (onNavigate != null) ...[
                const SizedBox(width: 2),
                _utilityButton(
                  context,
                  tooltip: '打开设置',
                  icon: AppIcons.settings,
                  active: _startsWith('/mine/settings'),
                  onPressed: () => _go('/mine/settings'),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchBar(context),
        if (bounded)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: groups,
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: groups,
            ),
          ),
        footer,
      ],
    );
  }

  Widget _buildCompact(BuildContext context, {required bool bounded}) {
    final colors = Theme.of(context).colorScheme;
    final hasTopActions =
        (canToggleCollapse && onToggleCollapse != null) || onSearch != null;
    final mainItems = [
      for (var i = 0; i < AppGlassNavigation.labels.length; i++)
        _compactTile(
          context,
          icon: AppGlassNavigation.icons[i],
          label: AppGlassNavigation.labels[i],
          active: selected == i,
          onPressed: () => onSelect(i),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTopActions) ...[
            if (canToggleCollapse && onToggleCollapse != null)
              _compactIconAction(
                context,
                tooltip: '展开侧栏',
                icon: AppIcons.expandSidebar,
                onPressed: onToggleCollapse!,
              ),
            if (onSearch != null)
              _compactIconAction(
                context,
                tooltip: '全局搜索',
                icon: AppIcons.search,
                onPressed: onSearch!,
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: colors.outlineVariant.withValues(alpha: .75),
              ),
            ),
          ],
          if (bounded)
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: mainItems,
                ),
              ),
            )
          else
            ...mainItems,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Divider(
              height: 1,
              indent: 14,
              endIndent: 14,
              color: colors.outlineVariant.withValues(alpha: .75),
            ),
          ),
          _compactTile(
            context,
            icon: AppIcons.tools,
            label: AppGlassNavigation.toolsLabel,
            active: false,
            onPressed: onTools,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widthFor(expanded: expanded),
    child: LayoutBuilder(
      builder: (context, constraints) => expanded
          ? _buildExpanded(context, bounded: constraints.hasBoundedHeight)
          : _buildCompact(context, bounded: constraints.hasBoundedHeight),
    ),
  );
}
