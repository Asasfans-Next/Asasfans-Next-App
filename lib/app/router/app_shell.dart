import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/calendar/application/calendar_follow_selection.dart';
import '../../features/calendar/application/calendar_reminders.dart';
import '../../features/calendar/presentation/calendar_reminder_settings.dart';
import '../../features/feedback/domain/feedback_report.dart';
import '../../features/library/application/library_providers.dart';
import '../../features/music/application/music_float_lyrics_window.dart';
import '../../features/music/application/music_providers.dart';
import '../../features/music/presentation/music_feedback_panel.dart';
import '../../features/music/presentation/music_float_lyrics.dart';
import '../../features/music/presentation/music_widgets.dart';
import '../../features/preferences/application/preferences_controller.dart';
import '../../features/preferences/domain/app_preferences.dart';
import '../../features/tools/presentation/tools_sheet.dart';
import '../../shared/widgets/app_backdrop.dart';
import '../../shared/widgets/app_haptics.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/glass/app_glass_navigation.dart';
import '../../shared/widgets/glass/app_scroll_edge.dart';
import '../theme/app_tokens.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    required this.navigationShell,
    required this.isTabRoot,
    this.location,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final bool isTabRoot;
  final String? location;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with TickerProviderStateMixin {
  bool toolsOpen = false;
  bool _sidebarCollapsed = false;

  /// The desktop sidebar's width between the rail (0) and the grouped
  /// sidebar (1); it only moves while the sidebar folds or opens.
  late final _sidebar = AnimationController(vsync: this, value: 1);
  late final AppLifecycleListener _lifecycle;

  /// On a wide window the player is a bar along the foot of 音乐 and folds
  /// into the rail's free space on every other page. A switch flies a card
  /// from one place to the other while the player that has arrived waits
  /// hidden underneath.
  static const _musicBranch = 2;
  final _stackKey = GlobalKey();
  final _barKey = GlobalKey();
  final _dockKey = GlobalKey();
  final _bottomChromeKey = GlobalKey();
  late final _flight = AnimationController(vsync: this);
  Rect? _from;
  Rect? _to;
  bool _toDock = false;
  bool _wide = false;
  bool _large = false;
  final _playerKeys = FocusNode();
  bool _hasMusic = false;

  bool _lastHasBottomChrome = false;
  bool _obstructionScheduled = false;

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
  }

  Rect? get _flightRect =>
      _from == null ? null : Rect.lerp(_from, _to ?? _from, _flight.value);

  void _scheduleObstructionUpdate({required bool hasBottomChrome}) {
    _lastHasBottomChrome = hasBottomChrome;
    if (_obstructionScheduled) return;
    _obstructionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _obstructionScheduled = false;
      if (!mounted) return;
      _measureAndPublishObstruction();
    });
  }

  void _measureAndPublishObstruction() {
    var next = 0.0;
    if (_lastHasBottomChrome) {
      final box = _bottomChromeKey.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        next = math.max(0.0, box.size.height);
      }
    }
    final current = AppTokens.bottomChromeObstruction.value;
    if (next == 0.0 ? current != 0.0 : (current - next).abs() > 0.5) {
      AppTokens.bottomChromeObstruction.value = next;
    }
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasDocked = oldWidget.navigationShell.currentIndex != _musicBranch;
    final docked = widget.navigationShell.currentIndex != _musicBranch;
    if (wasDocked == docked || !_wide || !_hasMusic) return;
    final from = _flightRect ?? _rectOf(wasDocked ? _dockKey : _barKey);
    if (appMotion(context, AppTokens.emphasisMotion) == Duration.zero ||
        from == null) {
      return;
    }
    _flight.value = 0;
    _from = from;
    _to = null;
    _toDock = docked;
    // The new place is laid out in the coming frame; until then the card
    // waits where the player was.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _from == null || _toDock != docked) return;
      final to = _rectOf(docked ? _dockKey : _barKey);
      setState(() => to == null ? _from = null : _to = to);
      if (to == null) return;
      _flight
          .animateWith(
            SpringSimulation(
              AppSprings.smooth,
              0,
              1,
              0,
              snapToEnd: true,
              // The card gives way to the player under it once the rest of
              // the spring could not be seen.
              tolerance: const Tolerance(distance: .002, velocity: .05),
            ),
          )
          .whenCompleteOrCancel(() {
            if (mounted && _flight.isCompleted) {
              setState(() => _from = _to = null);
            }
          });
    });
  }

  Widget _flightCard({required bool large}) => AnimatedBuilder(
    animation: _flight,
    builder: (context, _) {
      final t = _flight.value;
      final from = _from!;
      final to = _to ?? from;
      final bar = _toDock ? from : to;
      final dock = _toDock ? to : from;
      // The leaving player fades in the first part, the arriving one in the
      // last, both pinned to the corner they share.
      final leaving = 1 - (t / .6).clamp(0.0, 1.0);
      final arriving = ((t - .4) / .6).clamp(0.0, 1.0);
      Widget layer(Rect size, double opacity, Widget child) => Opacity(
        opacity: opacity,
        child: OverflowBox(
          alignment: AlignmentDirectional.bottomStart,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: child,
        ),
      );
      return Positioned.fromRect(
        rect: _flightRect!,
        child: IgnorePointer(
          // The same glass both players sit on, its corners and its wash
          // turning from the bar's to the rail's on the way.
          child: MusicPlayerSurface(
            radius:
                AppTokens.controlRadius +
                (24 - AppTokens.controlRadius) * (_toDock ? 1 - t : t),
            child: Stack(
              fit: StackFit.expand,
              children: [
                layer(
                  bar,
                  _toDock ? leaving : arriving,
                  const MusicPlayerBar(bare: true),
                ),
                layer(
                  dock,
                  _toDock ? arriving : leaving,
                  MusicDockPlayer(bare: true, expanded: large),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref
            .read(calendarReminderControllerProvider.notifier)
            .refreshPermissions();
      },
    );
  }

  @override
  void dispose() {
    _playerKeys.dispose();
    AppTokens.bottomChromeObstruction.value = 0;
    _lifecycle.dispose();
    _flight.dispose();
    _sidebar.dispose();
    super.dispose();
  }

  Future<void> _tools() async {
    if (toolsOpen) return;
    toolsOpen = true;
    try {
      await showToolsSheet(context);
    } finally {
      toolsOpen = false;
    }
  }

  static bool _modified() {
    final keys = HardwareKeyboard.instance;
    return keys.isMetaPressed || keys.isControlPressed || keys.isAltPressed;
  }

  /// Whether a text field has the keyboard, which keeps its keys.
  static bool _typing() {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  void _select(int branch) {
    // A navigation tap never resets the branch's saved query/scroll/route.
    if (branch != widget.navigationShell.currentIndex) {
      unawaited(AppHaptics.selection(context));
      widget.navigationShell.goBranch(branch);
    } else if (widget.isTabRoot) {
      _scrollToTop();
    }
  }

  void _selectBranchRoot(int branch, String rootPath) {
    if (branch != widget.navigationShell.currentIndex) {
      unawaited(AppHaptics.selection(context));
      widget.navigationShell.goBranch(branch, initialLocation: true);
    } else if (widget.isTabRoot) {
      _scrollToTop();
    } else {
      unawaited(AppHaptics.selection(context));
      widget.navigationShell.goBranch(branch, initialLocation: true);
    }
  }

  void _navigateSidebar(String targetPath) {
    final current = Uri.parse(widget.location ?? '');
    final target = Uri.parse(targetPath);
    // A radio section is the `tab` query; other queries (a video kind)
    // stay where they are.
    final alreadyThere =
        (current.path == target.path &&
            current.queryParameters['tab'] == target.queryParameters['tab']) ||
        (targetPath == '/content/fanart' && current.path == '/content');
    if (alreadyThere) {
      _scrollToTop();
      return;
    }
    unawaited(AppHaptics.selection(context));
    context.go(targetPath);
  }

  void _openSearch() {
    unawaited(AppHaptics.selection(context));
    unawaited(context.push('/search'));
  }

  void _toggleSidebar() {
    unawaited(AppHaptics.selection(context));
    setState(() => _sidebarCollapsed = !_sidebarCollapsed);
    unawaited(
      AppSprings.animateTo(
        _sidebar,
        context,
        _sidebarCollapsed ? 0 : 1,
        spring: AppSprings.smooth,
      ),
    );
  }

  Future<void> _toggleAppearance() async {
    final canEdit = ref.read(preferencesControllerProvider).canEdit;
    if (!canEdit) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final toast = captureAppToast(context);
    unawaited(AppHaptics.selection(context));
    final saved = await ref
        .read(preferencesControllerProvider.notifier)
        .setAppearance(dark ? AppAppearance.light : AppAppearance.dark);
    if (!saved) {
      toast('主题没有保存，请稍后再试');
    }
  }

  /// The section's own tab again, on its main page: every list on screen
  /// that has been scrolled goes back to its top. Hidden sections and
  /// channels keep their tickers off, which is how they are told apart; a
  /// channel on its way out ignores taps.
  void _scrollToTop() {
    final lists = <ScrollPosition>[];
    void visit(Element element) {
      // A list that takes no taps, such as a channel still fading out, is
      // not on screen as far as the user is concerned.
      final widget = element.widget;
      if (widget is IgnorePointer && widget.ignoring) return;
      if (element is StatefulElement &&
          element.state is ScrollableState &&
          TickerMode.getValuesNotifier(element).value.enabled) {
        final position = (element.state as ScrollableState).position;
        if (position.axis == Axis.vertical &&
            position.hasPixels &&
            position.pixels > position.minScrollExtent) {
          lists.add(position);
        }
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    final duration = appMotion(context, AppTokens.emphasisMotion);
    for (final position in lists) {
      if (duration == Duration.zero) {
        position.jumpTo(position.minScrollExtent);
      } else {
        unawaited(
          position.animateTo(
            position.minScrollExtent,
            duration: duration,
            curve: AppCurves.standard,
          ),
        );
      }
    }
  }

  Widget _buildPhoneBottomChrome({
    required MediaQueryData mq,
    required int selected,
    required bool showDock,
    required bool showMini,
  }) => Padding(
    key: _bottomChromeKey,
    padding: EdgeInsets.fromLTRB(12, 12, 12, mq.padding.bottom + 8),
    // The slot's height is loose: as tall as the dock only.
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showMini) ...[
              const MusicMiniPlayer(),
              if (showDock) const SizedBox(height: 10),
            ],
            if (showDock)
              AppGlassNavigation(
                selected: selected,
                onSelect: _select,
                onTools: _tools,
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(calendarFollowSelectionProvider);
    ref.listen(musicAudioHandlerProvider.select((h) => h.current?.id), (
      before,
      after,
    ) {
      if (after != null &&
          widget.navigationShell.currentIndex == _musicBranch &&
          _playerKeys.hasFocus &&
          !_typing()) {
        _playerKeys.requestFocus();
      }
    });
    ref.watch(musicFloatWindowProvider.notifier);
    // Playback notices from wherever the user is, not only from a page that
    // happens to show the player.
    ref.listen(
      musicAudioHandlerProvider.select((handler) => handler.messageSerial),
      (_, _) {
        final message = ref.read(musicAudioHandlerProvider).message;
        if (message == null) return;
        showAppToast(context, message);
      },
    );
    // A song that stopped for good is told here unless the player page,
    // which says so itself, is on top.
    ref.listen(musicAudioHandlerProvider.select((handler) => handler.failure), (
      _,
      failure,
    ) {
      if (failure == null || !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      final track = ref.read(musicAudioHandlerProvider).current;
      showAppToast(
        context,
        failure,
        actionLabel: '反馈',
        onAction: () => unawaited(
          showMusicFeedback(context, track: track, issue: MusicIssue.playback),
        ),
      );
    });
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppTokens.expanded;
        ref.watch(calendarReminderBootstrapProvider);
        final hasMusic = ref.watch(
          musicAudioHandlerProvider.select(
            (handler) => handler.current != null,
          ),
        );
        final selected = widget.navigationShell.currentIndex;
        final mq = MediaQuery.of(context);
        final canExpandSidebar = wide;
        final sidebarExpanded = canExpandSidebar && !_sidebarCollapsed;
        // Kept while the sidebar folds, so they do not blink out.
        final sidebarCounts = wide
            ? SidebarCounts(
                savedItems:
                    ref.watch(libraryCountsProvider).valueOrNull?.kept ?? 0,
                watchLater:
                    ref.watch(libraryCountsProvider).valueOrNull?.later ?? 0,
              )
            : const SidebarCounts();
        final typing = mq.viewInsets.bottom > 0;
        // A phone has the dock on the main pages and the song that is
        // playing on every page; a wide window has its player bar along the
        // foot, under the rail and the page.
        final showDock = !wide && widget.isTabRoot && !typing;
        final showMini = !wide && hasMusic && !typing;
        final showBar = wide && hasMusic && selected == _musicBranch;
        final showRailPlayer = wide && hasMusic && selected != _musicBranch;

        if (_from != null &&
            (!wide || _large != sidebarExpanded || !hasMusic)) {
          _flight.stop();
          _from = _to = null;
        }
        _wide = wide;
        _large = sidebarExpanded;
        _hasMusic = hasMusic;
        final flying = _from != null;
        final hasBottomChrome = showDock || showMini || showBar;

        // On a keyboard: ⌘F / Ctrl+F searches, ⌘1–5 / Ctrl+1–5 picks a
        // section, ⌘\ / Ctrl+\ folds the desktop sidebar, and ⌘→ / ⌘← (Ctrl
        // on other systems) change song, as desktop players do. As on the web
        // radio, Shift+→ / Shift+← also change song, Space plays or pauses
        // while nothing has focus, M mutes and L opens the player page. A
        // text field keeps all of them.
        final apple =
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS;
        SingleActivator chord(LogicalKeyboardKey key) =>
            SingleActivator(key, meta: apple, control: !apple);
        // Back on another section's own page goes to 今日, the main page,
        // rather than out of the app; only there does it leave.
        return CallbackShortcuts(
          bindings: {
            chord(LogicalKeyboardKey.keyF): () =>
                unawaited(context.push('/search')),
            if (canExpandSidebar)
              chord(LogicalKeyboardKey.backslash): _toggleSidebar,
            for (final (index, key) in const [
              LogicalKeyboardKey.digit1,
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
              LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5,
            ].indexed)
              chord(key): () => _select(index),
          },
          child: Focus(
            focusNode: _playerKeys,
            autofocus: true,
            // Not a shortcut: those come before the text field's own keys,
            // and this one gives way to them.
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent || !hasMusic || _typing()) {
                return KeyEventResult.ignored;
              }
              final handler = ref.read(musicAudioHandlerProvider);
              if (musicPlayerKey(
                event,
                handler,
                apple,
                focused: node.hasPrimaryFocus,
              )) {
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.keyL &&
                  !HardwareKeyboard.instance.isShiftPressed &&
                  !_modified()) {
                unawaited(context.push('/music/player'));
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: PopScope(
              canPop: selected == 0 || !widget.isTabRoot,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _select(0);
              },
              child: CalendarReminderListener(
                child: AppBackdrop(
                  child: Stack(
                    key: _stackKey,
                    fit: StackFit.expand,
                    children: [
                      Scaffold(
                        backgroundColor: Colors.transparent,
                        // Nested branch Scaffolds own the keyboard resize; never subtract it twice.
                        resizeToAvoidBottomInset: false,
                        // The body runs under the dock, and the Scaffold hands it the
                        // dock's height as bottom padding. Always on: switching it would
                        // rebuild the body.
                        extendBody: true,
                        // Here rather than over the body, so a SnackBar sits above it.
                        bottomNavigationBar: showDock || showMini
                            ? _buildPhoneBottomChrome(
                                mq: mq,
                                selected: selected,
                                showDock: showDock,
                                showMini: showMini,
                              )
                            : showBar
                            ? Padding(
                                key: _bottomChromeKey,
                                padding: EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  mq.padding.bottom + 12,
                                ),
                                child: Opacity(
                                  opacity: flying && !_toDock ? 0 : 1,
                                  child: MusicPlayerBar(key: _barKey),
                                ),
                              )
                            : null,
                        // On a wide window the rail and the page end above the player
                        // bar instead of running under it.
                        body: Builder(
                          builder: (context) => Padding(
                            padding: EdgeInsets.only(
                              bottom: showBar
                                  ? MediaQuery.paddingOf(context).bottom
                                  : 0,
                            ),
                            child: MediaQuery.removePadding(
                              context: context,
                              removeBottom: showBar,
                              child: _body(
                                context,
                                wide: wide,
                                sidebarExpanded: sidebarExpanded,
                                canToggleCollapse: canExpandSidebar,
                                selected: selected,
                                sidebarCounts: sidebarCounts,
                                showDock: showDock,
                                showMini: showMini,
                                railPlayer: !showRailPlayer
                                    ? null
                                    : (expanded) => Opacity(
                                        opacity: flying && _toDock ? 0 : 1,
                                        child: MusicDockPlayer(
                                          // The flight measures the one the
                                          // sidebar is turning into.
                                          key: expanded == sidebarExpanded
                                              ? _dockKey
                                              : null,
                                          expanded: expanded,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (hasMusic &&
                          musicFloatBarAvailable &&
                          constraints.maxWidth >= AppTokens.large)
                        MusicFloatLyrics(
                          sidebar: AppSidebar.widthFor(
                            expanded: sidebarExpanded,
                          ),
                          docked: showRailPlayer,
                        ),
                      if (flying) _flightCard(large: sidebarExpanded),
                      _BottomChromeRouteTracker(
                        hasBottomChrome: hasBottomChrome,
                        onUpdate: (active) =>
                            _scheduleObstructionUpdate(hasBottomChrome: active),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(
    BuildContext context, {
    required bool wide,
    required bool sidebarExpanded,
    required bool canToggleCollapse,
    required int selected,
    required SidebarCounts sidebarCounts,
    required bool showDock,
    required bool showMini,
    Widget Function(bool expanded)? railPlayer,
  }) {
    final mq = MediaQuery.of(context);
    final barHeight = AppGlassNavigation.heightFor(mq.textScaler);
    final bottomEdgeExtent =
        mq.padding.bottom +
        (showDock ? barHeight : 0) +
        (showMini ? 72 : 0) +
        40;
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Keep the body at the same element position through breakpoints.
        SizedBox(
          width: wide ? null : 0,
          child: !wide
              ? null
              : AnimatedBuilder(
                  animation: _sidebar,
                  builder: (context, _) {
                    // While it folds or opens, the sidebar and the rail are both
                    // there at their own widths, the leaving one fading in the
                    // first part and the arriving one in the last.
                    final moving = _sidebar.isAnimating;
                    final t = _sidebar.value;
                    Widget pane(bool expanded) {
                      final arriving = expanded == sidebarExpanded;
                      final width = AppSidebar.widthFor(expanded: expanded);
                      return Opacity(
                        key: ValueKey(expanded),
                        opacity: !moving
                            ? 1
                            : expanded
                            ? ((t - .4) / .6).clamp(0.0, 1.0)
                            : ((.6 - t) / .6).clamp(0.0, 1.0),
                        child: IgnorePointer(
                          ignoring: !arriving,
                          child: ExcludeSemantics(
                            excluding: !arriving,
                            child: OverflowBox(
                              alignment: AlignmentDirectional.topStart,
                              minWidth: width,
                              maxWidth: width,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: mq.padding.top + 10,
                                  bottom: 10,
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: AppSidebar(
                                        selected: selected,
                                        onSelect: _select,
                                        onTools: _tools,
                                        expanded: expanded,
                                        location: widget.location,
                                        counts: sidebarCounts,
                                        onNavigate: _navigateSidebar,
                                        onBranchRoot: _selectBranchRoot,
                                        onSearch: _openSearch,
                                        canToggleCollapse: canToggleCollapse,
                                        onToggleCollapse: _toggleSidebar,
                                        onToggleTheme: _toggleAppearance,
                                      ),
                                    ),
                                    if (railPlayer != null) ...[
                                      const SizedBox(height: 8),
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: expanded ? 12 : 6,
                                        ),
                                        child: railPlayer(expanded),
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

                    return SizedBox(
                      width: moving
                          ? AppSidebar.width +
                                (AppSidebar.expandedWidth - AppSidebar.width) *
                                    t
                          : AppSidebar.widthFor(expanded: sidebarExpanded),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppSidebar.paneColor(theme.brightness),
                          border: Border(
                            right: BorderSide(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: .8),
                            ),
                          ),
                        ),
                        child: ClipRect(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final expanded in const [true, false])
                                if (moving || expanded == sidebarExpanded)
                                  pane(expanded),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Expanded(
          // Isolate branch ModalRoute semantics from the preceding rail.
          child: Semantics(
            container: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.navigationShell,
                // A subtle edge veil under the bar, not an opaque footer.
                if (showDock || showMini)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: bottomEdgeExtent,
                    child: AppScrollEdge(
                      side: AppScrollEdgeSide.bottom,
                      extent: bottomEdgeExtent,
                      visible: true,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomChromeRouteTracker extends StatelessWidget {
  const _BottomChromeRouteTracker({
    required this.hasBottomChrome,
    required this.onUpdate,
  });

  final bool hasBottomChrome;
  final ValueChanged<bool> onUpdate;

  @override
  Widget build(BuildContext context) {
    final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    onUpdate(hasBottomChrome && routeIsCurrent);
    return const SizedBox.shrink();
  }
}

/// Keyboard focus scrolls its item into the part of the window nothing
/// floats over. The default reveal lines an item up with the viewport's
/// edge, and a tab root's viewport runs under the status bar and the dock;
/// their heights are the padding that viewport's page receives. Traversal
/// order is the default reading order.
void revealFocusClear(
  FocusNode node, {
  ScrollPositionAlignmentPolicy? alignmentPolicy,
  double? alignment,
  Duration? duration,
  Curve? curve,
}) {
  FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
    node,
    alignmentPolicy: alignmentPolicy,
    alignment: alignment,
    duration: duration,
    curve: curve,
  );
  final context = node.context;
  if (context == null) return;
  final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
  final target = context.findRenderObject();
  final viewportBox = scrollable?.context.findRenderObject();
  if (scrollable == null ||
      target == null ||
      !target.attached ||
      viewportBox is! RenderBox ||
      !viewportBox.hasSize) {
    return;
  }
  final viewport = RenderAbstractViewport.maybeOf(target);
  if (viewport == null) return;
  // How much of this viewport the bars cover, from the window's padding.
  final padding = MediaQuery.paddingOf(scrollable.context);
  final window = MediaQuery.sizeOf(scrollable.context).height;
  final top = viewportBox.localToGlobal(Offset.zero).dy;
  final bottom = top + viewportBox.size.height;
  final coverTop = math.max(0.0, padding.top - top);
  final coverBottom = math.max(0.0, bottom - (window - padding.bottom));
  if (coverTop == 0 && coverBottom == 0) return;
  // Scroll offsets at which the item's top meets the viewport's top, and
  // its bottom the viewport's bottom; neither depends on the current one.
  final atTop = viewport.getOffsetToReveal(target, 0).offset;
  final atBottom = viewport.getOffsetToReveal(target, 1).offset;
  final position = scrollable.position;
  var next = position.pixels;
  if (next < atBottom + coverBottom) next = atBottom + coverBottom;
  // Its top wins when the item is taller than the clear part.
  if (next > atTop - coverTop) next = atTop - coverTop;
  next = next.clamp(position.minScrollExtent, position.maxScrollExtent);
  if (next != position.pixels) position.jumpTo(next);
}

/// Main tabs switch with a quick fade-through: the old tab fades out, the
/// new one fades in from 98% scale. Every branch keeps one stable subtree,
/// so its routes, scroll positions and queries survive the switch.
class FadeThroughBranches extends StatefulWidget {
  const FadeThroughBranches({
    required this.currentIndex,
    required this.children,
    super.key,
  });
  final int currentIndex;
  final List<Widget> children;

  @override
  State<FadeThroughBranches> createState() => _FadeThroughBranchesState();
}

class _FadeThroughBranchesState extends State<FadeThroughBranches>
    with SingleTickerProviderStateMixin {
  late final _switch = AnimationController(vsync: this, value: 1);
  late final _incoming = CurvedAnimation(
    parent: _switch,
    curve: const Interval(.3, 1, curve: Curves.easeOutCubic),
  );
  late final _outgoing = ReverseAnimation(
    CurvedAnimation(parent: _switch, curve: const Interval(0, .3)),
  );
  late final _scale = Tween(begin: .98, end: 1.0).animate(_incoming);
  int? _previous;

  @override
  void didUpdateWidget(FadeThroughBranches oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    _previous = oldWidget.currentIndex;
    _switch.duration = appMotion(context, const Duration(milliseconds: 260));
    _switch.forward(from: 0).whenCompleteOrCancel(() {
      // A newer switch restarts the controller; only a finished one clears.
      if (mounted && _switch.isCompleted) setState(() => _previous = null);
    });
  }

  @override
  void dispose() {
    _incoming.dispose();
    _switch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (index, child) in widget.children.indexed)
        _branch(
          child,
          current: index == widget.currentIndex,
          leaving: index == _previous,
        ),
    ],
  );

  // The same wrapper chain in every state; only the animations differ.
  Widget _branch(
    Widget child, {
    required bool current,
    required bool leaving,
  }) => Offstage(
    offstage: !current && !leaving,
    child: IgnorePointer(
      ignoring: !current,
      child: TickerMode(
        enabled: current,
        child: FadeTransition(
          opacity: current
              ? _incoming
              : leaving
              ? _outgoing
              : kAlwaysCompleteAnimation,
          child: ScaleTransition(
            scale: current ? _scale : kAlwaysCompleteAnimation,
            child: child,
          ),
        ),
      ),
    ),
  );
}
