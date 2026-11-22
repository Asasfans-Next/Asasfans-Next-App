import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Platform-gated haptics: fires only on Android and iOS; no-op on macOS/Windows.
abstract final class AppHaptics {
  static bool isSupported([BuildContext? context]) {
    final platform = context != null
        ? Theme.of(context).platform
        : defaultTargetPlatform;
    return platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS;
  }

  static Future<void> selection([BuildContext? context]) =>
      isSupported(context) ? HapticFeedback.selectionClick() : Future.value();

  static Future<void> light([BuildContext? context]) =>
      isSupported(context) ? HapticFeedback.lightImpact() : Future.value();

  static Future<void> medium([BuildContext? context]) =>
      isSupported(context) ? HapticFeedback.mediumImpact() : Future.value();

  static Future<void> success([BuildContext? context]) =>
      isSupported(context)
      ? HapticFeedback.successNotification()
      : Future.value();

  static Future<void> warning([BuildContext? context]) =>
      isSupported(context)
      ? HapticFeedback.warningNotification()
      : Future.value();
}
