import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';

/// The colours a song's cover runs through, first singer first.
List<Color> musicColors(List<String> members) {
  final tones = [
    for (final member in members)
      AppTheme.memberColors[member] ?? AppTheme.dianaPink,
  ];
  return switch (tones) {
    [] => [AppTheme.dianaPink, AppTheme.deepRose],
    [final one] => [one, Color.lerp(one, Colors.black, .3)!],
    _ => tones,
  };
}

/// A song's cover without pictures: its singers' colours run corner to
/// corner under a note, one singer's from her colour to a deeper shade.
class MusicCover extends StatelessWidget {
  const MusicCover({
    super.key,
    required this.members,
    required this.size,
    this.radius = 10,
    this.glyph = true,
  });
  final List<String> members;
  final double size;
  final double radius;

  /// The note; left out where something else is drawn over the cover.
  final bool glyph;

  @override
  Widget build(BuildContext context) {
    final colors = musicColors(members);
    final note = glyph
        ? Icon(
            Icons.music_note_rounded,
            size: size * .42,
            color: Colors.white.withValues(alpha: .9),
          )
        : null;
    final corners = BorderRadius.circular(radius);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
          // Light from the top left and a fine bright rim, so the cover
          // reads as a thing rather than a swatch.
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: corners,
              gradient: RadialGradient(
                center: const Alignment(-.8, -.9),
                radius: 1.2,
                colors: [
                  Colors.white.withValues(alpha: .30),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: .18),
                width: size >= _grooved ? 1 : .5,
              ),
            ),
            // At a player's size the cover is cut like a record.
            child: size >= _grooved
                ? CustomPaint(painter: const _Grooves(), child: note)
                : note,
          ),
        ),
      ),
    );
  }

  /// From this size up the cover shows grooves; a list's covers stay plain.
  static const _grooved = 120.0;
}

/// A record's grooves round a pale label, faint enough to sit under the note.
class _Grooves extends CustomPainter {
  const _Grooves();

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final side = size.shortestSide;
    canvas.drawCircle(
      centre,
      side * .17,
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .08);
    for (var r = side * .22; r < side * .47; r += side * .035) {
      canvas.drawCircle(centre, r, groove);
    }
  }

  @override
  bool shouldRepaint(_Grooves oldDelegate) => false;
}

/// A cover that is a button. It shows [mark] over a light scrim, or,
/// without one, its note, which turns into a play mark under a pointer.
/// On touch it is hit across 48 dp, as every control is.
class MusicCoverButton extends StatefulWidget {
  const MusicCoverButton({
    super.key,
    required this.members,
    required this.label,
    required this.onTap,
    this.mark,
    this.loading = false,
  });
  final List<String> members;
  final String label;
  final VoidCallback? onTap;
  final IconData? mark;
  final bool loading;

  static const size = 40.0;

  @override
  State<MusicCoverButton> createState() => _MusicCoverButtonState();
}

class _MusicCoverButtonState extends State<MusicCoverButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    const size = MusicCoverButton.size;
    final mark =
        widget.mark ??
        (_hovered && widget.onTap != null ? Icons.play_arrow_rounded : null);
    final hit = math.max(size, AppTokens.touchTarget(context));
    // One node with the tap on it: a screen reader reaches play and pause
    // here, and a keyboard focuses and presses it as any button.
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (hovered) => setState(() => _hovered = hovered),
        // The cover's own marks show the press; the ring is for focus.
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.controlRadius),
        child: SizedBox.square(
          dimension: hit,
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                MusicCover(
                  members: widget.members,
                  size: size,
                  radius: AppTokens.smallRadius,
                  glyph: mark == null && !widget.loading,
                ),
                if (widget.loading || mark != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(
                        AppTokens.smallRadius,
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: size,
                      child: widget.loading
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(mark, size: 24, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
