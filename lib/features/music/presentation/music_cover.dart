import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';

/// A song's cover without pictures: a flat archival block at list sizes
/// (single-singer wash or neutral surface with a bottom [MemberBar]), and an
/// archival sleeve housing a grooved vinyl disc and segmented member-color
/// record label at player size (`size >= 120`).
class MusicCover extends StatelessWidget {
  const MusicCover({
    super.key,
    required this.members,
    required this.size,
    this.radius = AppTokens.smallRadius,
    this.glyph = true,
  });

  final List<String> members;
  final double size;
  final double radius;

  /// The note on compact covers; left out when a state mark is drawn over it.
  final bool glyph;

  /// From this size up the cover renders the archival vinyl sleeve and disc.
  static const _vinylThreshold = 120.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brightness = theme.brightness;
    final isCircle = radius >= size / 2;
    final shape = isCircle ? AppShape.circle : AppShape.border(radius);

    if (size >= _vinylThreshold) {
      final dark = brightness == Brightness.dark;
      final sleeveColor = dark
          ? const Color(0xFF17171B)
          : colors.surfaceContainerLow;
      final labelColor = dark
          ? const Color(0xFF242329)
          : const Color(0xFFF6F3F1);
      final sleeve = DecoratedBox(
        decoration: ShapeDecoration(
          color: sleeveColor,
          shape: shape.copyWith(side: BorderSide(color: colors.outlineVariant)),
        ),
        child: CustomPaint(
          painter: _VinylPainter(
            members: members,
            brightness: brightness,
            labelColor: labelColor,
          ),
        ),
      );
      return ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: isCircle
              ? ClipOval(child: sleeve)
              : AppShape.clip(radius, sleeve),
        ),
      );
    }

    final singleTone = members.length == 1
        ? MemberTone.of(members.single, brightness)
        : null;
    final fillColor = singleTone?.wash ?? colors.surfaceContainerHigh;
    final borderColor = singleTone != null
        ? singleTone.color.withValues(alpha: .20)
        : colors.outlineVariant;
    final iconColor = singleTone != null
        ? singleTone.text
        : (members.isEmpty ? colors.primary : colors.onSurfaceVariant);

    final inner = ColoredBox(
      color: fillColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (glyph)
            Center(
              child: Icon(
                AppIcons.music,
                size: (size * .46).roundToDouble(),
                color: iconColor,
              ),
            ),
          if (members.length > 1 && !isCircle)
            Align(
              alignment: Alignment.bottomCenter,
              child: MemberBar(
                members: members,
                fallback: colors.primary,
                thickness: 3,
                horizontal: true,
              ),
            ),
        ],
      ),
    );

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: shape.copyWith(side: BorderSide(color: borderColor)),
          ),
          child: isCircle
              ? ClipOval(child: inner)
              : AppShape.clip(radius, inner),
        ),
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter({
    required this.members,
    required this.brightness,
    required this.labelColor,
  });

  final List<String> members;
  final Brightness brightness;
  final Color labelColor;

  static const _vinylColor = Color(0xFF18181D);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final discDiameter = size.shortestSide * .86;
    final discRadius = discDiameter / 2;

    // Matte charcoal vinyl disc and subtle outer rim.
    canvas.drawCircle(center, discRadius, Paint()..color = _vinylColor);
    canvas.drawCircle(
      center,
      discRadius - .5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .10),
    );

    final labelDiameter = discDiameter * .40;
    final labelRadius = labelDiameter / 2;

    // Subtle concentric lathe grooves across the playing surface.
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .055);
    final grooveStep = discDiameter * .032;
    for (
      var r = labelRadius + discDiameter * .045;
      r < discRadius - discDiameter * .035;
      r += grooveStep
    ) {
      canvas.drawCircle(center, r, groovePaint);
    }

    // Archival record label core surrounded by crisp flat member-color ring.
    final ringStroke = discDiameter * .035;
    final ringRadius = labelRadius - ringStroke / 2;
    final coreRadius = math.max(4.0, labelRadius - ringStroke - 2.0);
    canvas.drawCircle(center, coreRadius, Paint()..color = labelColor);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringStroke
      ..strokeCap = StrokeCap.butt;
    final ringRect = Rect.fromCircle(center: center, radius: ringRadius);

    if (members.length <= 1) {
      ringPaint.color = members.isEmpty
          ? AppTheme.dianaPink
          : MemberTone.of(members.single, brightness).color;
      canvas.drawArc(ringRect, -math.pi / 2, math.pi * 2, false, ringPaint);
    } else {
      const gap = 2 * math.pi / 180;
      final count = members.length;
      final sweep = math.max(0.01, (math.pi * 2 - gap * count) / count);
      for (var i = 0; i < count; i++) {
        ringPaint.color =
            AppTheme.memberColors[members[i]] ?? AppTheme.dianaPink;
        final start = -math.pi / 2 + gap / 2 + i * (sweep + gap);
        canvas.drawArc(ringRect, start, sweep, false, ringPaint);
      }
    }

    // Clean 6px center spindle hole.
    canvas.drawCircle(center, 3, Paint()..color = _vinylColor);
  }

  @override
  bool shouldRepaint(_VinylPainter oldDelegate) =>
      oldDelegate.brightness != brightness ||
      oldDelegate.labelColor != labelColor ||
      !listEquals(oldDelegate.members, members);
}

/// A cover that is a button. It shows [mark] over a high-contrast scrim, or,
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
        (_hovered && widget.onTap != null ? AppIcons.play : null);
    final hit = math.max(size, AppTokens.touchTarget(context));
    // One node with the tap on it: a screen reader reaches play and pause
    // here, and a keyboard focuses and presses it as any button.
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: AppPressable(
        onTap: widget.onTap,
        onHover: (hovered) => setState(() => _hovered = hovered),
        // The cover's own marks show hover and press; the ring is for focus.
        enableHoverPlate: false,
        radius: AppTokens.controlRadius,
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
                    decoration: ShapeDecoration(
                      color: Colors.black.withValues(alpha: .36),
                      shape: AppShape.border(AppTokens.smallRadius),
                    ),
                    child: SizedBox.square(
                      dimension: size,
                      child: widget.loading
                          ? const Center(
                              child: AppLoading.inline(
                                size: 16,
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
