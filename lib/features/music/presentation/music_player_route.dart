import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_motion.dart';

/// The player's page: it rises over the shell from the foot of the window,
/// and a downward drag puts it away.
class MusicPlayerRoutePage extends Page<void> {
  const MusicPlayerRoutePage({
    required this.child,
    super.key,
    super.name,
    super.restorationId,
  });
  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => _MusicPlayerRoute(this);
}

class _MusicPlayerRoute extends PageRoute<void> {
  _MusicPlayerRoute(MusicPlayerRoutePage page) : super(settings: page);

  /// How far down a finger holds the page. It moves the page within its own
  /// subtree while the route's animation stays complete, so a cover flight
  /// is an ordinary pop that starts from where the page is.
  late final AnimationController _drag;

  /// The drag's own distance, kept apart from [_drag]: with animations off
  /// the page stays put until it is let go.
  double _pulled = 0;
  bool _pulling = false;

  /// The speed the page was let go with, in page heights a second.
  double _thrown = 0;
  bool _uncovered = false;

  /// What the page reaches its place within, well before a spring's own end.
  static const _tolerance = Tolerance(distance: .001, velocity: .02);

  /// How fast a drag must end to decide by itself, in logical px a second.
  static const _fling = 700.0;

  bool get _still =>
      navigator!.context
          .getInheritedWidgetOfExactType<MediaQuery>()
          ?.data
          .disableAnimations ??
      false;

  double get _height => navigator!.context.size!.height;

  @override
  Duration get transitionDuration => AppTokens.emphasisMotion;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  /// The shell shows behind the page while a finger holds it down.
  @override
  bool get opaque => !_uncovered;

  @override
  void install() {
    _drag = AnimationController.unbounded(vsync: navigator!);
    super.install();
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    final controller = this.controller!;
    if (_still) {
      controller
        ..duration = Duration.zero
        ..reverseDuration = Duration.zero;
      return null;
    }
    return SpringSimulation(
      AppSprings.smooth,
      controller.value,
      forward ? 1 : 0,
      controller.velocity - _thrown,
      snapToEnd: true,
      tolerance: _tolerance,
    );
  }

  /// Opened as the first page there is nothing to go back down to.
  bool get _canPull =>
      isCurrent && !isFirst && popDisposition != RoutePopDisposition.doNotPop;

  void _uncover(bool uncovered) {
    _uncovered = uncovered;
    if (animation!.isCompleted && overlayEntries.isNotEmpty) {
      overlayEntries.first.opaque = opaque;
    }
  }

  void _pullStart() {
    if (!_canPull) return;
    _pulling = true;
    _drag.stop();
    _pulled = math.max(0, _drag.value);
    _uncover(true);
  }

  void _pullBy(double delta) {
    if (!_pulling) return;
    _pulled = math.max(0, _pulled + delta);
    if (!_still) _drag.value = _pulled;
  }

  void _pullEnd(double velocity) {
    if (!_pulling) return;
    _pulling = false;
    // Popped some other way while the finger was down.
    if (!isActive) return;
    // With a page or a sheet opened over it meanwhile, it goes back up.
    final away =
        isCurrent &&
        (velocity > _fling || (velocity > -_fling && _pulled > _height * .25));
    if (away) {
      _thrown = math.max(0, velocity) / _height;
      navigator!.pop();
    } else if (_drag.value == 0) {
      _uncover(false);
    } else {
      _drag
          .animateWith(
            SpringSimulation(
              AppSprings.snappy,
              _drag.value,
              0,
              velocity,
              snapToEnd: true,
              tolerance: const Tolerance(distance: .5, velocity: 10),
            ),
          )
          .whenCompleteOrCancel(() {
            if (isActive && _drag.value == 0) _uncover(false);
          });
    }
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: AnimatedBuilder(
      animation: Listenable.merge([animation, _drag]),
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            (settings as MusicPlayerRoutePage).child,
            if (Theme.of(context).platform == TargetPlatform.iOS)
              _EdgeSwipe(this),
          ],
        ),
      ),
      builder: (context, child) {
        // The return spring may overshoot; the page never leaves the foot.
        final drag = math.max(0.0, _drag.value);
        final down =
            drag + (1 - animation.value) * MediaQuery.sizeOf(context).height;
        return Transform.translate(
          offset: Offset(0, drag),
          child: AppShape.clip(
            AppTokens.panelRadius * math.min(1, down / 80),
            child!,
            clipBehavior: down > 0 ? Clip.antiAlias : Clip.none,
          ),
        );
      },
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        child: AnimatedBuilder(
          animation: _drag,
          builder: (context, _) {
            final height = MediaQuery.sizeOf(context).height;
            final shown =
                animation.value * (1 - (_drag.value / height).clamp(0, 1));
            return ColoredBox(
              color: Colors.black.withValues(alpha: .3 * shown),
            );
          },
        ),
      ),
      FractionalTranslation(
        translation: Offset(0, 1 - animation.value),
        child: child,
      ),
    ],
  );
}

/// iOS goes back by a swipe in from the leading edge, which sinks this page
/// as a drag down it does.
class _EdgeSwipe extends StatelessWidget {
  const _EdgeSwipe(this.route);
  final _MusicPlayerRoute route;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final slope = window.height / window.width;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onHorizontalDragStart: (_) => route._pullStart(),
        onHorizontalDragUpdate: (details) =>
            route._pullBy(details.delta.dx * slope),
        onHorizontalDragEnd: (details) =>
            route._pullEnd(details.velocity.pixelsPerSecond.dx * slope),
        child: SizedBox(
          width: math.max(20, MediaQuery.paddingOf(context).left),
          height: double.infinity,
        ),
      ),
    );
  }
}

/// Where a downward drag pulls the player page away, when the page is on
/// its own route. Around a whole page it takes what nothing inside does;
/// inside a scroll view it takes a drag from the top before the view does.
class MusicPlayerPull extends StatefulWidget {
  const MusicPlayerPull({super.key, required this.child});
  final Widget child;

  @override
  State<MusicPlayerPull> createState() => _MusicPlayerPullState();
}

class _MusicPlayerPullState extends State<MusicPlayerPull> {
  _MusicPlayerRoute? _route;

  @override
  void dispose() {
    // The layout changed under the finger: nothing is left to end the drag.
    final route = _route;
    if (route != null && route._pulling) {
      WidgetsBinding.instance.addPostFrameCallback((_) => route._pullEnd(0));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! _MusicPlayerRoute) return widget.child;
    _route = route;
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical);
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _PullRecognizer: GestureRecognizerFactoryWithHandlers<_PullRecognizer>(
          _PullRecognizer.new,
          (recognizer) => recognizer
            ..ready = (() =>
                route._canPull &&
                (scroll == null ||
                    scroll.position.pixels <= scroll.position.minScrollExtent))
            ..onStart = ((_) => route._pullStart())
            ..onUpdate = ((details) => route._pullBy(details.delta.dy))
            ..onEnd = ((details) =>
                route._pullEnd(details.velocity.pixelsPerSecond.dy)),
        ),
      },
      child: widget.child,
    );
  }
}

/// A vertical drag that only ever begins downwards. A trackpad scrolls, so
/// it never pulls.
class _PullRecognizer extends VerticalDragGestureRecognizer {
  _PullRecognizer()
    : super(
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
          PointerDeviceKind.mouse,
        },
      );

  late bool Function() ready;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved > 0 &&
      ready() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}
