import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// The canvas behind the main pages: the page colour, with a soft haze of
/// 嘉然's pink and the group's coral at the top of the window, where the
/// titles sit. It fades out well above the dock and the player, so they
/// refract the content scrolling beneath them, not a colour put there for
/// them.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _Haze(dark: theme.brightness == Brightness.dark),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// The backdrop as it lies under this box: the page colour and whatever of
/// the haze falls here. A bar over a main page fills with it to hide what
/// scrolls beneath, without cutting a band out of the haze.
class AppBackdropCanvas extends LeafRenderObjectWidget {
  const AppBackdropCanvas({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCanvas(_page(context), _dark(context), MediaQuery.sizeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderCanvas)
        ..page = _page(context)
        ..dark = _dark(context)
        ..window = MediaQuery.sizeOf(context);

  static Color _page(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;
  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}

class _RenderCanvas extends RenderBox {
  _RenderCanvas(this._page, this._dark, this._window);

  Color _page;
  set page(Color value) {
    if (value == _page) return;
    _page = value;
    markNeedsPaint();
  }

  bool _dark;
  set dark(bool value) {
    if (value == _dark) return;
    _dark = value;
    markNeedsPaint();
  }

  Size _window;
  set window(Size value) {
    if (value == _window) return;
    _window = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final rect = offset & size;
    canvas.drawRect(rect, Paint()..color = _page);
    // The haze is laid out on the window, as the shell's backdrop fills it.
    final origin = localToGlobal(Offset.zero);
    canvas
      ..save()
      ..clipRect(rect)
      ..translate(offset.dx - origin.dx, offset.dy - origin.dy);
    _Haze(dark: _dark).paint(canvas, _window);
    canvas.restore();
  }
}

class _Haze extends CustomPainter {
  const _Haze({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = (size.width * 1.05).clamp(360.0, 720.0);
    void glow(Offset centre, Color color, double alpha) {
      canvas.drawCircle(
        centre,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: centre, radius: reach)),
      );
    }

    glow(
      Offset(size.width * .1, -reach * .25),
      AppTheme.dianaPink,
      dark ? .18 : .32,
    );
    glow(
      Offset(size.width * .95, -reach * .1),
      AppTheme.memberColors['A-SOUL']!,
      dark ? .10 : .18,
    );
  }

  @override
  bool shouldRepaint(_Haze oldDelegate) => oldDelegate.dark != dark;
}
