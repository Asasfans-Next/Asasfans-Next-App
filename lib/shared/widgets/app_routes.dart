import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';

import '../../app/theme/app_tokens.dart';
import 'app_motion.dart';
import 'glass/app_glass_scope.dart';

enum AppRootTransition { platform, sheet, viewer }

/// Pushes [page] onto the root `Navigator` above the shell using a standard
/// [AppRootTransition.platform] route, a bottom [AppRootTransition.sheet], or
/// a non-opaque drag-to-dismiss [AppRootTransition.viewer] (honoring disabled
/// animations and `AppGlassScope.of(context).canAnimate`).
Future<T?> pushRootPage<T>(
  BuildContext context,
  Widget page, {
  RouteSettings? settings,
  bool fullscreenDialog = false,
  AppRootTransition transition = AppRootTransition.platform,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final canAnimate =
      AppGlassScope.of(context).canAnimate &&
      !MediaQuery.disableAnimationsOf(context);

  final Route<T> route = switch (transition) {
    AppRootTransition.platform => MaterialPageRoute<T>(
      settings: settings,
      fullscreenDialog: fullscreenDialog,
      builder: (_) => page,
    ),
    AppRootTransition.sheet =>
      canAnimate
          ? CupertinoSheetRoute<T>(
              settings: settings,
              scrollableBuilder: (_, _) => page,
            )
          : PageRouteBuilder<T>(
              settings: settings,
              fullscreenDialog: true,
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (_, _, _) => page,
            ),
    AppRootTransition.viewer => PageRouteBuilder<T>(
      settings: settings,
      fullscreenDialog: fullscreenDialog,
      opaque: false,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: canAnimate ? AppTokens.controlMotion : Duration.zero,
      reverseTransitionDuration: canAnimate
          ? AppTokens.controlMotion
          : Duration.zero,
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) {
        if (!canAnimate) return child;
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppCurves.enter,
            reverseCurve: AppCurves.exit,
          ),
          child: child,
        );
      },
    ),
  };

  return navigator.push<T>(route);
}
