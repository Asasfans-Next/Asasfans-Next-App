import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../shared/widgets/app_motion.dart';

/// Pages that follow the finger sideways and spring to rest. Which page is
/// shown stays with the caller: letting go asks for a neighbour through
/// [onPage], and the strip slides from wherever it stands to the [page] it
/// is then given. A neighbour asked for elsewhere (a button) slides in the
/// same way; anything further away is shown at once.
class CalendarPager extends StatefulWidget {
  const CalendarPager({
    required this.page,
    required this.onPage,
    required this.heightOf,
    required this.builder,
    super.key,
  });
  final int page;
  final ValueChanged<int> onPage;

  /// Pages differ in height; the strip grows and shrinks on the way.
  final double Function(int page) heightOf;
  final Widget Function(int page) builder;

  @override
  State<CalendarPager> createState() => _CalendarPagerState();
}

class _CalendarPagerState extends State<CalendarPager>
    with SingleTickerProviderStateMixin {
  /// How far the strip stands from [CalendarPager.page], in pages.
  late final AnimationController _shift = AnimationController.unbounded(
    value: 0,
    vsync: this,
  );

  /// Kept while the strip moves, so a frame only moves pages.
  final _pages = <int, Widget>{};
  double _width = 1;

  /// Pages per second at the moment the finger let go.
  double _release = 0;

  @override
  void didUpdateWidget(CalendarPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final turn = widget.page - oldWidget.page;
    if (turn == 0) return;
    final velocity = _shift.isAnimating ? _shift.velocity : _release;
    _release = 0;
    if (turn.abs() > 1) {
      _shift.value = 0;
      return;
    }
    _shift.value -= turn;
    _settle(velocity);
  }

  @override
  void dispose() {
    _shift.dispose();
    super.dispose();
  }

  void _settle(double velocity) => unawaited(
    _shift.springTo(context, 0, spring: AppSprings.smooth, velocity: velocity),
  );

  void _drag(DragUpdateDetails details) => _shift.value =
      (_shift.value - (details.primaryDelta ?? 0) / _width).clamp(-1.0, 1.0);

  void _letGo(DragEndDetails details) {
    final velocity = -(details.primaryVelocity ?? 0) / _width;
    final at = _shift.value;
    // A flick goes on to the next page its way; otherwise the nearer one.
    final rest = velocity.abs() < .8
        ? at.round()
        : velocity > 0
        ? at.floor() + 1
        : at.ceil() - 1;
    final turn = rest.clamp(-1, 1);
    if (turn == 0) return _settle(velocity);
    _release = velocity;
    widget.onPage(widget.page + turn);
  }

  @override
  Widget build(BuildContext context) {
    _pages.clear();
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return GestureDetector(
          // Days outside the month are empty, and pulled like the rest.
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _shift.stop(),
          onHorizontalDragUpdate: _drag,
          onHorizontalDragEnd: _letGo,
          child: AnimatedBuilder(
            animation: _shift,
            builder: (context, _) {
              // A spring rests within its tolerance, not on the point.
              final shift = _shift.value.abs() < .002 ? 0.0 : _shift.value;
              final at = widget.page + shift;
              final first = at.floor();
              final part = at - first;
              return SizedBox(
                height: lerpDouble(
                  widget.heightOf(first),
                  widget.heightOf(first + 1),
                  part,
                ),
                child: Stack(
                  children: [
                    for (final page in [first, if (part > 0) first + 1])
                      Positioned(
                        key: ValueKey(page),
                        left: (page - at) * _width,
                        top: 0,
                        width: _width,
                        height: widget.heightOf(page),
                        child: RepaintBoundary(
                          child: _pages.putIfAbsent(
                            page,
                            () => widget.builder(page),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
