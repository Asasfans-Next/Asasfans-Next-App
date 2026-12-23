import 'package:flutter/material.dart';

/// The logo's stroke: leaning strokes side by side, one per colour. In
/// members' colours it says who appears; in the brand colour it marks where
/// one is. [SlantClipper] cuts other shapes to the same lean.
class SlantStrokes extends StatelessWidget {
  const SlantStrokes({
    super.key,
    required this.colors,
    required this.height,
    required this.stroke,
    this.gap = 2,
  });

  final List<Color> colors;
  final double height;

  /// Each stroke's width along the baseline.
  final double stroke;
  final double gap;

  /// How far a stroke leans for its height, as the logo's do (20°).
  static const lean = .36;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(
        colors.isEmpty
            ? 0
            : colors.length * (stroke + gap) - gap + height * lean,
        height,
      ),
      painter: _SlantPainter(colors, stroke, gap),
    ),
  );
}

/// Cuts a box to a leaning stroke [stroke] wide, or, with none, only leans
/// its leading edge: a picture let into a card's end.
class SlantClipper extends CustomClipper<Path> {
  const SlantClipper([this.stroke]);
  final double? stroke;

  @override
  Path getClip(Size size) {
    final shift = size.height * SlantStrokes.lean;
    final top = stroke == null ? size.width : shift + stroke!;
    return Path()
      ..moveTo(shift, 0)
      ..lineTo(top, 0)
      ..lineTo(stroke ?? size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(SlantClipper old) => old.stroke != stroke;
}

class _SlantPainter extends CustomPainter {
  const _SlantPainter(this.colors, this.stroke, this.gap);
  final List<Color> colors;
  final double stroke;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final shift = size.height * SlantStrokes.lean;
    for (final (i, color) in colors.indexed) {
      final x = i * (stroke + gap);
      canvas.drawPath(
        Path()
          ..moveTo(x + shift, 0)
          ..lineTo(x + shift + stroke, 0)
          ..lineTo(x + stroke, size.height)
          ..lineTo(x, size.height)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_SlantPainter old) =>
      old.colors != colors || old.stroke != stroke || old.gap != gap;
}
