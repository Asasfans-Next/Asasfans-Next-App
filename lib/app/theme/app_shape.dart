import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Central shape contract using continuous curvature
/// (`RoundedSuperellipseBorder` / `ClipRSuperellipse`).
abstract final class AppShape {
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
  }) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );

  static OutlinedBorder verticalTop(
    double radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
    side: side,
  );

  /// Concentric inner radius: outer radius minus padding, floored at [smallRadius].
  static double inner(double outer, double padding, {double? minRadius}) =>
      math.max(minRadius ?? AppTokens.smallRadius, outer - padding);

  /// Clips [child] to [radius] with continuous corner curvature.
  static Widget clip(
    double radius,
    Widget child, {
    Key? key,
    Clip clipBehavior = Clip.antiAlias,
  }) => ClipRSuperellipse(
    key: key,
    borderRadius: BorderRadius.circular(radius),
    clipBehavior: clipBehavior,
    child: child,
  );
}
