import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/app_tokens.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'app_pressable.dart';
import 'slant.dart';

/// A page's channels standing as its title: the selected one is set at title
/// size over the logo's stroke, the others wait beside it on its baseline.
/// Short of width the line slides sideways, keeping the selected one in view.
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

  static const _selectedSize = 28.0;
  static const _size = 17.0;

  /// Title-sized already, so they grow less than body text does.
  static TextScaler _scaler(TextScaler scaler) =>
      scaler.clamp(maxScaleFactor: 1.4);

  /// 48 at 1x, all of it the touch band.
  static double heightFor(TextScaler scaler) =>
      math.max(48, _scaler(scaler).scale(_selectedSize) + 20);

  @override
  State<ChannelTabs<T>> createState() => _ChannelTabsState<T>();
}

class _ChannelTabsState<T> extends State<ChannelTabs<T>> {
  final _scroll = ScrollController();
  final _current = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(Duration.zero));
  }

  @override
  void didUpdateWidget(ChannelTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _show(
          mounted ? appMotion(context, AppTokens.controlMotion) : Duration.zero,
        ),
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(Duration duration) {
    final tab = _current.currentContext?.findRenderObject();
    if (!mounted || tab == null || !_scroll.hasClients) return;
    unawaited(
      _scroll.position.ensureVisible(
        tab,
        alignment: .5,
        duration: duration,
        curve: AppCurves.standard,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: ChannelTabs._scaler(scaler)),
      child: SizedBox(
        height: ChannelTabs.heightFor(scaler),
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, value) in widget.values.indexed)
                _tab(context, value, first: i == 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, T value, {required bool first}) {
    final selected = value == widget.selected;
    return Semantics(
      key: selected ? _current : null,
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      // The selected channel is the page's title.
      header: selected,
      child: AppPressable(
        shape: AppShape.small,
        enableHoverPlate: false,
        // The selected tab stays a focus stop; activating it again changes
        // nothing.
        onTap: () {
          if (selected) return;
          unawaited(AppHaptics.selection(context));
          widget.onChanged(value);
        },
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: first ? 0 : 9, end: 9),
          child: _ChannelLabel(widget.labelOf(value), selected: selected),
        ),
      ),
    );
  }
}

/// A root page's title where it has no channels: set as the selected channel
/// is on the pages that have them.
class RootTitle extends StatelessWidget {
  const RootTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: ChannelTabs.heightFor(MediaQuery.textScalerOf(context)),
    child: _ChannelLabel(title, selected: true),
  );
}

class _ChannelLabel extends StatelessWidget {
  const _ChannelLabel(this.label, {required this.selected});
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = appMotion(context, AppTokens.controlMotion);
    // One baseline for both sizes.
    final scaler = ChannelTabs._scaler(MediaQuery.textScalerOf(context));
    final baseline = scaler.scale(ChannelTabs._selectedSize) * .86 + 8;
    return Stack(
      children: [
        Baseline(
          baseline: baseline,
          baselineType: TextBaseline.alphabetic,
          child: AnimatedDefaultTextStyle(
            duration: duration,
            curve: AppCurves.standard,
            style: theme.textTheme.headlineSmall!.copyWith(
              fontFamily: AppTheme.titleFamily,
              fontSize: selected
                  ? ChannelTabs._selectedSize
                  : ChannelTabs._size,
              height: 1.1,
              color: selected ? colors.onSurface : colors.onSurfaceVariant,
            ),
            child: Text(label, maxLines: 1, textScaler: scaler),
          ),
        ),
        PositionedDirectional(
          start: 1,
          top: baseline + 6,
          child: AnimatedOpacity(
            opacity: selected ? 1 : 0,
            duration: duration,
            curve: AppCurves.standard,
            child: const SlantStrokes(
              colors: [AppTheme.brand],
              height: 5,
              stroke: 20,
            ),
          ),
        ),
      ],
    );
  }
}
