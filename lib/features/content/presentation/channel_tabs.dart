import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../../../shared/widgets/glass/app_glass_scope.dart';
import '../../../shared/widgets/glass/app_glass_surface.dart';

/// Content channels as one floating capsule: the thumb under the selected
/// channel slides to a tapped one and follows a finger dragging it. They
/// double as the page's title.
class ChannelTabs<T> extends StatefulWidget {
  const ChannelTabs({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
  });
  final List<T> values;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  /// 48 at 1x, the touch band; the capsule inside it is [_band] shorter on
  /// each side. The label line grows with the text scale.
  static double heightFor(TextScaler scaler) =>
      math.max(48, (scaler.scale(17) * 1.3).ceilToDouble() + 20);

  static const _band = 2.0;

  @override
  State<ChannelTabs<T>> createState() => _ChannelTabsState<T>();
}

class _ChannelTabsState<T> extends State<ChannelTabs<T>>
    with SingleTickerProviderStateMixin {
  /// Space around the capsule's segments, and a label's room on each side:
  /// what it takes when there is enough, and the least it may have.
  static const _inset = 4.0;
  static const _roomy = 15.0;
  static const _tight = 8.0;

  /// A drag released faster than this carries on to the next channel.
  static const _flick = 260.0;

  /// The thumb's place, in channels.
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: _index.toDouble(),
  );

  int get _index => math.max(0, widget.values.indexOf(widget.selected));

  /// The channel under the thumb while it is dragged.
  int? _dragged;

  /// Where on the thumb the finger holds it.
  double _grip = 0;

  @override
  void didUpdateWidget(ChannelTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected && _dragged == null) {
      unawaited(_position.springTo(context, _index.toDouble()));
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _select(int index) {
    // The selected tab stays a focus stop; activating it again changes
    // nothing.
    if (index == _index) return;
    unawaited(AppHaptics.selection(context));
    widget.onChanged(widget.values[index]);
  }

  void _dragStart(DragStartDetails details, double segment) {
    final x = details.localPosition.dx - _inset;
    final center = (_position.value + .5) * segment;
    _grip = (x - center).abs() <= segment / 2 ? x - center : 0;
    _position.stop();
    setState(() => _dragged = _index);
    _dragTo(details.localPosition.dx, segment);
  }

  void _dragTo(double dx, double segment) {
    _position.value = ((dx - _inset - _grip) / segment - .5).clamp(
      0,
      widget.values.length - 1,
    );
    final nearest = _position.value.round();
    if (nearest == _dragged) return;
    setState(() => _dragged = nearest);
    unawaited(AppHaptics.selection(context));
  }

  void _dragEnd(double velocity, double segment) {
    if (_dragged == null) return;
    final place = _position.value;
    final target =
        (velocity > _flick
                ? place.ceil()
                : velocity < -_flick
                ? place.floor()
                : place.round())
            .clamp(0, widget.values.length - 1);
    setState(() => _dragged = null);
    unawaited(
      _position.springTo(
        context,
        target.toDouble(),
        velocity: velocity / segment,
      ),
    );
    if (target != _index) widget.onChanged(widget.values[target]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final height = ChannelTabs.heightFor(scaler);
    final style = theme.textTheme.titleMedium!.copyWith(height: 1.3);
    // Every tab is as wide as the widest bold label, so selecting one never
    // shifts its neighbours and the thumb keeps one size.
    var labelWidth = 0.0;
    for (final value in widget.values) {
      final painter = TextPainter(
        text: TextSpan(
          text: widget.labelOf(value),
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      labelWidth = math.max(labelWidth, painter.width.ceilToDouble());
      painter.dispose();
    }
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = widget.values.length;
          final segment = math.max(
            labelWidth + _tight * 2,
            math.min(
              labelWidth + _roomy * 2,
              (constraints.maxWidth - _inset * 2) / count,
            ),
          );
          final width = segment * count + _inset * 2;
          // Large text may need more than the width; the tabs then scroll
          // rather than shrink or clip, and a drag moves them instead.
          final scrolls = width > constraints.maxWidth + .5;
          final tabs = _tabs(context, style, segment, height);
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: math.min(width, constraints.maxWidth),
              child: scrolls
                  ? _capsule(
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppTokens.pillRadius,
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: tabs,
                        ),
                      ),
                      height,
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      // The band above and below the capsule.
                      onTapUp: (details) => _select(
                        ((details.localPosition.dx - _inset) / segment)
                            .floor()
                            .clamp(0, count - 1),
                      ),
                      onHorizontalDragStart: (details) =>
                          _dragStart(details, segment),
                      onHorizontalDragUpdate: (details) =>
                          _dragTo(details.localPosition.dx, segment),
                      onHorizontalDragEnd: (details) =>
                          _dragEnd(details.primaryVelocity ?? 0, segment),
                      onHorizontalDragCancel: () => _dragEnd(0, segment),
                      child: _capsule(tabs, height),
                    ),
            ),
          );
        },
      ),
    );
  }

  Widget _capsule(Widget child, double height) => Padding(
    padding: const EdgeInsets.symmetric(vertical: ChannelTabs._band),
    child: AppGlassSurface(
      radius: height / 2 - ChannelTabs._band,
      solidShape: AppShape.pill,
      child: child,
    ),
  );

  Widget _tabs(
    BuildContext context,
    TextStyle style,
    double segment,
    double height,
  ) {
    final theme = Theme.of(context);
    final liquid = AppGlassScope.of(context).usesLiquid;
    final brightness = theme.brightness;
    final selectedColor = AppGlassButton.selectedForeground(
      brightness,
      liquid: liquid,
    );
    final shown = _dragged ?? _index;
    return Padding(
      padding: const EdgeInsets.all(_inset),
      child: SizedBox(
        width: segment * widget.values.length,
        height: height - (ChannelTabs._band + _inset) * 2,
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: _position,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: AppGlassButton.selectedFill(
                      brightness,
                      liquid: liquid,
                    ),
                    shape: AppShape.pill.copyWith(
                      side: MediaQuery.highContrastOf(context)
                          ? BorderSide(color: theme.colorScheme.outline)
                          : BorderSide.none,
                    ),
                  ),
                ),
              ),
              builder: (context, child) => Positioned(
                left: _position.value * segment,
                top: 0,
                bottom: 0,
                width: segment,
                child: child!,
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, value) in widget.values.indexed)
                  Semantics(
                    selected: value == widget.selected,
                    button: true,
                    inMutuallyExclusiveGroup: true,
                    // The selected channel is the page's title.
                    header: value == widget.selected,
                    child: AppPressable(
                      shape: AppShape.pill,
                      onTap: () => _select(i),
                      child: SizedBox(
                        width: segment,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: appMotion(
                              context,
                              AppTokens.controlMotion,
                            ),
                            curve: AppCurves.standard,
                            style: style.copyWith(
                              fontWeight: i == shown
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == shown
                                  ? selectedColor
                                  : AppGlassSurface.foregroundColor(brightness),
                            ),
                            child: Text(widget.labelOf(value), maxLines: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
