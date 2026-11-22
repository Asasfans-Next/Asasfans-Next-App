import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Central shape contract. In Wave 1 [useContinuousCurvature] is `false`
/// (`RoundedRectangleBorder` / `ClipRRect`) so baseline screenshots stay
/// identical; Wave 1.9 flips it to `true` (`RoundedSuperellipseBorder` /
/// `ClipRSuperellipse`).
abstract final class AppShape {
  static const bool useContinuousCurvature = false;

  static OutlinedBorder get card => border(AppTokens.cardRadius);
  static OutlinedBorder get control => border(AppTokens.controlRadius);
  static OutlinedBorder get small => border(AppTokens.smallRadius);
  static OutlinedBorder get panel => border(AppTokens.panelRadius);

  static const OutlinedBorder pill = StadiumBorder();
  static const OutlinedBorder circle = CircleBorder();

  /// Returns an [OutlinedBorder] (supports `.copyWith(side: ...)`).
  static OutlinedBorder border(
    double radius, {
    BorderSide side = BorderSide.none,
    bool? continuous,
  }) => (continuous ?? useContinuousCurvature)
      ? RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(radius),
          side: side,
        )
      : RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: side,
        );

  static OutlinedBorder verticalTop(
    double radius, {
    BorderSide side = BorderSide.none,
    bool? continuous,
  }) => (continuous ?? useContinuousCurvature)
      ? RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          side: side,
        )
      : RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          side: side,
        );

  /// Concentric inner radius: outer radius minus padding, floored at [smallRadius].
  static double inner(double outer, double padding, {double? minRadius}) =>
      math.max(minRadius ?? AppTokens.smallRadius, outer - padding);

  /// Clips [child] to [radius] with the active corner curve.
  static Widget clip(
    double radius,
    Widget child, {
    Key? key,
    Clip clipBehavior = Clip.antiAlias,
    bool? continuous,
  }) => (continuous ?? useContinuousCurvature)
      ? ClipRSuperellipse(
          key: key,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: clipBehavior,
          child: child,
        )
      : ClipRRect(
          key: key,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: clipBehavior,
          child: child,
        );
}
