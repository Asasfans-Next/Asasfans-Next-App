import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/calendar/application/calendar_follow_selection.dart';
import '../../features/calendar/application/calendar_reminders.dart';
import '../../features/calendar/presentation/calendar_reminder_settings.dart';
import '../../features/music/application/music_providers.dart';
import '../../features/music/presentation/music_widgets.dart';
import '../../features/tools/presentation/tools_sheet.dart';
import '../../shared/widgets/app_backdrop.dart';
import '../../shared/widgets/app_haptics.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_pressable.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/glass/app_glass_navigation.dart';
import '../../shared/widgets/glass/app_scroll_edge.dart';
import '../theme/app_tokens.dart';

class AppDockCollapseScope extends InheritedWidget {
  const AppDockCollapseScope({
    super.key,
    required this.collapsed,
    required this.expand,
    required super.child,
  });

  final bool collapsed;
  final VoidCallback expand;

  static AppDockCollapseScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppDockCollapseScope>();

  @override
  bool updateShouldNotify(AppDockCollapseScope oldWidget) =>
      collapsed != oldWidget.collapsed;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    required this.navigationShell,
    required this.isTabRoot,
    this.enableDockCollapse,
    super.key,
  });

  /// Wave 1 gate: `false` so existing baseline shell tests and screenshots see
  /// zero layout change; flipped to `true` in Wave 1.9 (D5).
  static const bool defaultEnableDockCollapse = false;

  final StatefulNavigationShell navigationShell;
  final bool isTabRoot;
  final bool? enableDockCollapse;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with TickerProviderStateMixin {
  bool toolsOpen = false;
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
  late final _dockCollapseAnim = AnimationController.unbounded(
    value: 0,
    vsync: this,
  );
  Rect? _from;
  Rect? _to;
  bool _toDock = false;
  bool _wide = false;
  bool _hasMusic = false;

  bool _dockCollapsed = false;
  double _dockScrollDelta = 0;
  bool _lastHasBottomChrome = false;
  bool _obstructionScheduled = false;

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
  }

  Rect? get _flightRect => _from == null
      ? null
      : Rect.lerp(
          _from,
          _to ?? _from,
          AppCurves.standard.transform(_flight.value),
        );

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

  void _onCollapseTick() {
    _scheduleObstructionUpdate(hasBottomChrome: _lastHasBottomChrome);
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

  void _setDockCollapsed(bool next, {bool animate = true}) {
    _dockScrollDelta = 0;
    if (_dockCollapsed == next) return;
    setState(() => _dockCollapsed = next);
    if (!animate) {
      _dockCollapseAnim.stop();
      _dockCollapseAnim.value = next ? 1.0 : 0.0;
      return;
    }
    unawaited(
      _dockCollapseAnim.springTo(
        context,
        next ? 1.0 : 0.0,
        spring: AppSprings.snappy,
      ),
    );
  }

  void _expandDock() => _setDockCollapsed(false);

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final branchChanged =
        oldWidget.navigationShell.currentIndex !=
        widget.navigationShell.currentIndex;
    final canCollapse =
        widget.isTabRoot &&
        (widget.enableDockCollapse ?? AppShell.defaultEnableDockCollapse);
    if (branchChanged || !canCollapse) {
      _dockScrollDelta = 0;
      if (_dockCollapsed) {
        _dockCollapsed = false;
        _dockCollapseAnim.stop();
        _dockCollapseAnim.value = 0;
      }
    }

    final wasDocked = oldWidget.navigationShell.currentIndex != _musicBranch;
    final docked = widget.navigationShell.currentIndex != _musicBranch;
    if (wasDocked == docked || !_wide || !_hasMusic) return;
    final duration = appMotion(context, AppTokens.emphasisMotion);
    final from = _flightRect ?? _rectOf(wasDocked ? _dockKey : _barKey);
    if (duration == Duration.zero || from == null) return;
    _flight
      ..stop()
      ..duration = duration
      ..value = 0;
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
      _flight.forward(from: 0).whenCompleteOrCancel(() {
        if (mounted && _flight.isCompleted) {
          setState(() => _from = _to = null);
        }
      });
    });
  }

  Widget _flightCard() => AnimatedBuilder(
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
            members:
                ref.read(musicAudioHandlerProvider).current?.members ??
                const [],
            radius: 24 + 6 * (_toDock ? t : 1 - t),
            axis: (_toDock ? t : 1 - t) < .5 ? Axis.horizontal : Axis.vertical,
            reach: (_toDock ? t : 1 - t) < .5 ? .4 : .62,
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
                  const MusicDockPlayer(bare: true),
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
    _dockCollapseAnim.addListener(_onCollapseTick);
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
    AppTokens.bottomChromeObstruction.value = 0;
    _dockCollapseAnim
      ..removeListener(_onCollapseTick)
      ..dispose();
    _lifecycle.dispose();
    _flight.dispose();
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
      _setDockCollapsed(false);
      unawaited(AppHaptics.selection(context));
      widget.navigationShell.goBranch(branch);
    } else if (widget.isTabRoot) {
      _setDockCollapsed(false);
      _scrollToTop();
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

  bool _onBodyScroll(
    ScrollNotification notification, {
    required bool canCollapse,
  }) {
    if (!canCollapse) return false;
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;

    final pixels = metrics.pixels;
    final minExtent = metrics.minScrollExtent;
    if (pixels <= minExtent + 12) {
      _dockScrollDelta = 0;
      if (_dockCollapsed) _setDockCollapsed(false);
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final rawDelta = notification.scrollDelta ?? 0;
      if (rawDelta == 0) return false;
      final prevPixels = pixels - rawDelta;
      // Clamp both endpoints to [minExtent, maxScrollExtent] so neither
      // overscroll stretch nor rubber-band snap-back counts as user travel.
      final clampedPrev = prevPixels.clamp(minExtent, metrics.maxScrollExtent);
      final clampedCurr = pixels.clamp(minExtent, metrics.maxScrollExtent);
      final delta = clampedCurr - clampedPrev;
      if (delta > 0) {
        if (_dockScrollDelta < 0) _dockScrollDelta = 0;
        _dockScrollDelta += delta;
        if (!_dockCollapsed &&
            clampedCurr > minExtent + 24 &&
            _dockScrollDelta > 24) {
          _dockScrollDelta = 0;
          _setDockCollapsed(true);
        }
      } else if (delta < 0) {
        if (_dockScrollDelta > 0) _dockScrollDelta = 0;
        _dockScrollDelta += delta;
        if (_dockCollapsed && _dockScrollDelta < -12) {
          _dockScrollDelta = 0;
          _setDockCollapsed(false);
        }
      }
    }
    return false;
  }

  Widget _buildPhoneBottomChrome({
    required MediaQueryData mq,
    required int selected,
    required bool showDock,
    required bool showMini,
    required bool dockCollapsed,
  }) {
    final barHeight = AppGlassNavigation.heightFor(mq.textScaler);
    return Padding(
      key: _bottomChromeKey,
      padding: EdgeInsets.fromLTRB(12, 12, 12, mq.padding.bottom + 8),
      // The slot's height is loose: as tall as the dock only.
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AnimatedBuilder(
            animation: _dockCollapseAnim,
            builder: (context, _) {
              final rawT = _dockCollapseAnim.value;
              final p = rawT.clamp(0.0, 1.0);
              final settledCollapsed =
                  dockCollapsed &&
                  !_dockCollapseAnim.isAnimating &&
                  (rawT - 1.0).abs() < 0.002;
              final showStackedMini =
                  showMini && (!showDock || !settledCollapsed);
              final collapseStackedMini = showMini && showDock && p > 0;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showStackedMini)
                    collapseStackedMini
                        ? ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: (1.0 - p).clamp(0.0, 1.0),
                              child: Opacity(
                                opacity: (1.0 - p * 2.0).clamp(0.0, 1.0),
                                child: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MusicMiniPlayer(),
                                    SizedBox(height: 10),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const MusicMiniPlayer(),
                              if (showDock) const SizedBox(height: 10),
                            ],
                          ),
                  if (showDock)
                    AppGlassNavigation(
                      selected: selected,
                      onSelect: _select,
                      onTools: _tools,
                      collapsed: dockCollapsed,
                      onExpand: _expandDock,
                      inlineAccessory: showMini
                          ? _InlineMiniPlayer(height: barHeight)
                          : null,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(calendarFollowSelectionProvider);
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
        final typing = mq.viewInsets.bottom > 0;
        // A phone has the dock on the main pages and the song that is
        // playing on every page; a wide window has its player bar along the
        // foot, under the rail and the page.
        final showDock = !wide && widget.isTabRoot && !typing;
        final showMini = !wide && hasMusic && !typing;
        final showBar = wide && hasMusic && selected == _musicBranch;
        final showRailPlayer = wide && hasMusic && selected != _musicBranch;
        final canCollapseDock =
            showDock &&
            (widget.enableDockCollapse ?? AppShell.defaultEnableDockCollapse);
        if (!canCollapseDock && _dockCollapsed) {
          _dockCollapsed = false;
          _dockScrollDelta = 0;
          _dockCollapseAnim.stop();
          _dockCollapseAnim.value = 0;
        }
        final dockCollapsed = canCollapseDock && _dockCollapsed;

        _wide = wide;
        _hasMusic = hasMusic;
        final flying = _from != null;
        final hasBottomChrome = showDock || showMini || showBar;

        // On a keyboard: ⌘F / Ctrl+F searches, ⌘1–5 / Ctrl+1–5 picks a
        // section, as the dock or the rail would, and ⌘→ / ⌘← (Ctrl on
        // other systems) change song, as desktop players do. A text field
        // keeps those arrows for moving by word.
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
            autofocus: true,
            // Not a shortcut: those come before the text field's own keys,
            // and this one gives way to them.
            onKeyEvent: (_, event) {
              final keys = HardwareKeyboard.instance;
              final skip = switch (event.logicalKey) {
                LogicalKeyboardKey.arrowRight => true,
                LogicalKeyboardKey.arrowLeft => false,
                _ => null,
              };
              if (skip == null ||
                  event is! KeyDownEvent ||
                  !hasMusic ||
                  !(apple ? keys.isMetaPressed : keys.isControlPressed) ||
                  _typing()) {
                return KeyEventResult.ignored;
              }
              final handler = ref.read(musicAudioHandlerProvider);
              unawaited(skip ? handler.skipToNext() : handler.skipToPrevious());
              return KeyEventResult.handled;
            },
            child: PopScope(
              canPop: selected == 0 || !widget.isTabRoot,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _select(0);
              },
              child: CalendarReminderListener(
                child: AppDockCollapseScope(
                  collapsed: dockCollapsed,
                  expand: _expandDock,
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
                                  dockCollapsed: dockCollapsed,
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
                                  wide,
                                  selected,
                                  showDock,
                                  showMini,
                                  canCollapseDock: canCollapseDock,
                                  dockCollapsed: dockCollapsed,
                                  railPlayer: !showRailPlayer
                                      ? null
                                      : Opacity(
                                          opacity: flying && _toDock ? 0 : 1,
                                          child: MusicDockPlayer(key: _dockKey),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (flying) _flightCard(),
                        _BottomChromeRouteTracker(
                          hasBottomChrome: hasBottomChrome,
                          onUpdate: (active) => _scheduleObstructionUpdate(
                            hasBottomChrome: active,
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
      },
    );
  }

  Widget _body(
    BuildContext context,
    bool wide,
    int selected,
    bool showDock,
    bool showMini, {
    required bool canCollapseDock,
    required bool dockCollapsed,
    Widget? railPlayer,
  }) {
    final mq = MediaQuery.of(context);
    final barHeight = AppGlassNavigation.heightFor(mq.textScaler);
    final bottomEdgeExtent =
        mq.padding.bottom +
        (showDock ? barHeight : 0) +
        (showMini && !(showDock && dockCollapsed) ? 72 : 0) +
        40;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Keep the body at the same element position through breakpoints.
        SizedBox(
          width: wide ? AppSidebar.width + 24 : 0,
          child: wide
              ? Padding(
                  padding: EdgeInsets.fromLTRB(12, mq.padding.top + 10, 12, 12),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: AppSidebar(
                            selected: selected,
                            onSelect: _select,
                            onTools: _tools,
                          ),
                        ),
                      ),
                      if (railPlayer != null) ...[
                        const SizedBox(height: 12),
                        railPlayer,
                      ],
                    ],
                  ),
                )
              : null,
        ),
        Expanded(
          // Isolate branch ModalRoute semantics from the preceding rail.
          child: Semantics(
            container: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: (notification) =>
                      _onBodyScroll(notification, canCollapse: canCollapseDock),
                  child: widget.navigationShell,
                ),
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

class _InlineMiniPlayer extends ConsumerWidget {
  const _InlineMiniPlayer({required this.height});

  final double height;

  static const _fling = 300.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(musicAudioHandlerProvider);
    final track = handler.current;
    if (track == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final duration = handler.duration.inMilliseconds;
    void open() => unawaited(context.push('/music/player'));

    return Semantics(
      container: true,
      label: '正在播放：${track.title}',
      child: GestureDetector(
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -_fling) open();
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -_fling) unawaited(handler.skipToNext());
          if (velocity > _fling) unawaited(handler.skipToPrevious());
        },
        child: SizedBox(
          height: height,
          child: MusicPlayerSurface(
            members: track.members,
            radius: height / 2,
            child: AppPressable(
              onTap: open,
              shape: AppShape.pill,
              pressScale: 0.98,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 180;
                  final coverSize = compact ? 30.0 : 36.0;
                  final ink =
                      DefaultTextStyle.of(context).style.color ??
                      theme.colorScheme.onSurface;
                  return Padding(
                    padding: EdgeInsets.fromLTRB(compact ? 8 : 10, 0, 4, 0),
                    child: Row(
                      children: [
                        if (constraints.maxWidth >= 120) ...[
                          MusicCover(
                            members: track.members,
                            size: coverSize,
                            radius: coverSize / 2,
                          ),
                          SizedBox(width: compact ? 6 : 10),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: duration == 0
                                      ? 0
                                      : (handler.position.inMilliseconds /
                                                duration)
                                            .clamp(0.0, 1.0),
                                  minHeight: 2,
                                  backgroundColor: ink.withValues(alpha: .16),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 2),
                        MusicPlayButton(handler: handler, size: 28),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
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
