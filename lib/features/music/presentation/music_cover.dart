import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';

/// A song's cover: its real cover or replay still cropped square from the
/// centre when available, with the generated cover as placeholder and
/// fallback (a flat archival block at list sizes, and an archival sleeve
/// housing a grooved vinyl disc at player size, `size >= 120`).
///
/// When [cover] and [frame] are both absent and [trackId] is given (for a
/// saved song from before the radio catalogue), [musicCurrentProvider] is
/// asked for the current cover.
class MusicCover extends StatelessWidget {
  const MusicCover({
    super.key,
    required this.members,
    required this.size,
    this.radius = AppTokens.smallRadius,
    this.glyph = true,
    this.cover,
    this.frame,
    this.trackId,
  });

  factory MusicCover.fromTrack(MusicTrack? track, {required double size}) =>
      MusicCover(
        members: track?.members ?? const [],
        size: size,
        cover: track?.cover,
        frame: track?.frame,
        trackId: track?.id,
      );

  final List<String> members;
  final double size;
  final double radius;

  /// The note on compact covers; left out when a state mark is drawn over it.
  final bool glyph;

  /// The song's cover URL from the radio catalogue, if known.
  final String? cover;

  /// The song's replay still prefix from the radio catalogue, preferred over
  /// [cover] when present.
  final String? frame;

  /// Saved song id used to look up a current cover when [cover] and [frame]
  /// are both absent.
  final String? trackId;

  /// From this size up the cover renders the archival vinyl sleeve and disc.
  static const _vinylThreshold = 120.0;

  @override
  Widget build(BuildContext context) {
    if (cover == null && frame == null && trackId != null) {
      return _LookupMusicCover(
        trackId: trackId!,
        members: members,
        size: size,
        radius: radius,
        glyph: glyph,
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brightness = theme.brightness;
    final isCircle = radius >= size / 2;
    final shape = isCircle ? AppShape.circle : AppShape.border(radius);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final imageUrl = musicImageUrl(
      cover: cover,
      frame: frame,
      pixels: size * dpr,
    );

    final Widget fallback;
    final Color borderColor;
    if (size >= _vinylThreshold) {
      final dark = brightness == Brightness.dark;
      final sleeveColor = dark
          ? const Color(0xFF17171B)
          : colors.surfaceContainerLow;
      final labelColor = dark
          ? const Color(0xFF242329)
          : const Color(0xFFF6F3F1);
      borderColor = colors.outlineVariant;
      fallback = ColoredBox(
        color: sleeveColor,
        child: CustomPaint(
          painter: _VinylPainter(
            members: members,
            brightness: brightness,
            labelColor: labelColor,
          ),
        ),
      );
    } else {
      final singleTone = members.length == 1
          ? MemberTone.of(members.single, brightness)
          : null;
      final fillColor = singleTone?.wash ?? colors.surfaceContainerHigh;
      borderColor = imageUrl != null
          ? colors.outlineVariant
          : (singleTone != null
                ? singleTone.color.withValues(alpha: .20)
                : colors.outlineVariant);
      final iconColor = singleTone != null
          ? singleTone.text
          : (members.isEmpty ? colors.primary : colors.onSurfaceVariant);
      fallback = ColoredBox(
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
    }

    final Widget content;
    if (imageUrl != null) {
      final bucket = MediaImagePolicy.decodeWidth(size, dpr);
      content = Image(
        image: CoverDecodeImage(
          MediaImagePolicy.previewSource(imageUrl),
          width: bucket,
          height: bucket,
        ),
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        frameBuilder: (_, child, imageFrame, wasSynchronouslyLoaded) =>
            wasSynchronouslyLoaded || imageFrame != null ? child : fallback,
        errorBuilder: (_, _, _) => fallback,
      );
    } else {
      content = fallback;
    }

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: shape.copyWith(side: BorderSide(color: borderColor)),
          ),
          child: isCircle
              ? ClipOval(child: content)
              : AppShape.clip(radius, content),
        ),
      ),
    );
  }
}

class _LookupMusicCover extends ConsumerWidget {
  const _LookupMusicCover({
    required this.trackId,
    required this.members,
    required this.size,
    required this.radius,
    required this.glyph,
  });

  final String trackId;
  final List<String> members;
  final double size;
  final double radius;
  final bool glyph;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = ref.watch(
      musicCurrentProvider(trackId).select(
        (value) => switch (value.valueOrNull) {
          final song? => (
            cover: song.cover,
            frame: song.frame,
            members: song.members,
          ),
          null => null,
        },
      ),
    );
    return MusicCover(
      members: resolved?.members ?? members,
      size: size,
      radius: radius,
      glyph: glyph,
      cover: resolved?.cover,
      frame: resolved?.frame,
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
          ? AppTheme.brand
          : MemberTone.of(members.single, brightness).color;
      canvas.drawArc(ringRect, -math.pi / 2, math.pi * 2, false, ringPaint);
    } else {
      const gap = 2 * math.pi / 180;
      final count = members.length;
      final sweep = math.max(0.01, (math.pi * 2 - gap * count) / count);
      for (var i = 0; i < count; i++) {
        ringPaint.color = AppTheme.memberColors[members[i]] ?? AppTheme.brand;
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
    this.cover,
    this.frame,
    this.trackId,
  });
  final List<String> members;
  final String label;
  final VoidCallback? onTap;
  final IconData? mark;
  final bool loading;
  final String? cover;
  final String? frame;
  final String? trackId;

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
                  cover: widget.cover,
                  frame: widget.frame,
                  trackId: widget.trackId,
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
