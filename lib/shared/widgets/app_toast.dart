import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/app_tokens.dart';
import 'app_motion.dart';
import 'app_pressable.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_glass_surface.dart';

typedef AppToastCallback =
    void Function(
      String message, {
      String? actionLabel,
      VoidCallback? onAction,
      Duration? duration,
    });

abstract interface class AppToastController {
  void show(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  });

  void hide();
}

class _ToastEntry {
  const _ToastEntry({
    required this.id,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final int id;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _AppToastScope extends InheritedWidget {
  const _AppToastScope({required this.controller, required super.child});

  final _AppToastHostState controller;

  @override
  bool updateShouldNotify(_AppToastScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Mounted inside `AsasfansApp`'s `MaterialApp.router(builder: ...)` inside
/// [AppGlassScope] so root routes (`/music/player`, `/search`, `/collections/:id`)
/// and shell routes share one toast host above [AppTokens.bottomChromeObstruction]
/// and `MediaQuery.viewInsetsOf(context).bottom`.
class AppToastHost extends StatefulWidget {
  const AppToastHost({super.key, required this.child, this.glassCapsule});

  /// Floating glass capsule toast appearance enabled by default (Wave 1.9+).
  static const bool useGlassCapsule = true;

  final Widget child;
  final bool? glassCapsule;

  static AppToastController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AppToastScope>()?.controller;

  @override
  State<AppToastHost> createState() => _AppToastHostState();
}

class _AppToastHostState extends State<AppToastHost>
    with SingleTickerProviderStateMixin
    implements AppToastController {
  static const Duration _defaultDuration = Duration(seconds: 3);
  static const Duration _actionDuration = Duration(seconds: 5);

  late final AnimationController _controller = AnimationController.unbounded(
    value: 0,
    vsync: this,
  );

  Timer? _timer;
  _ToastEntry? _current;
  int _serial = 0;
  bool _hiding = false;

  bool get _mountedAndActive => mounted;

  bool _canAnimate(BuildContext context) =>
      AppGlassScope.of(context).canAnimate &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void show(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    if (!mounted) return;
    _timer?.cancel();
    _timer = null;

    final nextId = ++_serial;
    final hadVisibleToast =
        _current != null && !_hiding && _controller.value > 0.2;
    final effectiveDuration =
        duration ?? (actionLabel != null ? _actionDuration : _defaultDuration);

    setState(() {
      _hiding = false;
      _current = _ToastEntry(
        id: nextId,
        message: message,
        actionLabel: actionLabel,
        onAction: onAction,
      );
    });

    if (!_canAnimate(context)) {
      _controller.stop();
      _controller.value = 1;
    } else {
      _controller.stop();
      _controller.value = hadVisibleToast ? 0.86 : 0.0;
      unawaited(_controller.springTo(context, 1, spring: AppSprings.snappy));
    }

    if (effectiveDuration > Duration.zero) {
      _timer = Timer(effectiveDuration, () {
        if (mounted && _current?.id == nextId) {
          hide();
        }
      });
    }
  }

  @override
  void hide() {
    _timer?.cancel();
    _timer = null;
    final entry = _current;
    if (!mounted || entry == null || _hiding) return;

    if (!_canAnimate(context)) {
      _controller.stop();
      _controller.value = 0;
      setState(() {
        _current = null;
        _hiding = false;
      });
      return;
    }

    final closingId = entry.id;
    setState(() => _hiding = true);
    unawaited(
      _controller
          .animateTo(0, duration: AppTokens.pressMotion, curve: AppCurves.exit)
          .then((_) {
            if (mounted && _hiding && _current?.id == closingId) {
              setState(() {
                _current = null;
                _hiding = false;
              });
            }
          }),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildToastSurface(BuildContext context, _ToastEntry entry) {
    final useCapsule = widget.glassCapsule ?? AppToastHost.useGlassCapsule;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final hasAction = entry.actionLabel != null && entry.onAction != null;

    void handleAction() {
      final callback = entry.onAction;
      hide();
      callback?.call();
    }

    if (!useCapsule) {
      final snackTheme = theme.snackBarTheme;
      final bg = snackTheme.backgroundColor ?? colors.inverseSurface;
      final fg = snackTheme.contentTextStyle?.color ?? colors.onInverseSurface;
      final actionColor =
          snackTheme.actionTextColor ??
          (colors.brightness == Brightness.dark
              ? AppTheme.deepRose
              : AppTheme.dianaPink);
      final shape =
          snackTheme.shape ?? AppShape.border(AppTokens.controlRadius);

      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, minHeight: 48),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: bg,
            shape: shape,
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: colors.brightness == Brightness.dark ? .38 : .18,
                ),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              hasAction ? 6 : 12,
              hasAction ? 8 : 16,
              hasAction ? 6 : 12,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    entry.message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: (snackTheme.contentTextStyle ?? textTheme.bodyMedium)
                        ?.copyWith(color: fg),
                  ),
                ),
                if (hasAction) ...[
                  const SizedBox(width: 8),
                  AppPressable(
                    onTap: handleAction,
                    shape: AppShape.pill,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 36),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: Text(
                            entry.actionLabel!,
                            style: textTheme.labelLarge?.copyWith(
                              color: actionColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final brightness = colors.brightness;
    final foreground = AppGlassSurface.foregroundColor(brightness);
    final actionColor = brightness == Brightness.dark
        ? AppTheme.dianaPink
        : AppTheme.deepRose;
    final actionFill = brightness == Brightness.dark
        ? AppTokens.selectedDark.withValues(alpha: .72)
        : AppTokens.selectedLight.withValues(alpha: .78);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520, minHeight: 44),
      child: AppGlassSurface(
        radius: 24,
        shape: const LiquidRoundedRectangle(borderRadius: AppTokens.pillRadius),
        solidShape: AppShape.pill,
        foreground: foreground,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            18,
            hasAction ? 5 : 11,
            hasAction ? 6 : 18,
            hasAction ? 5 : 11,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  entry.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (hasAction) ...[
                const SizedBox(width: 10),
                AppPressable(
                  onTap: handleAction,
                  shape: AppShape.pill,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 34),
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: actionFill,
                        shape: AppShape.pill,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: Text(
                            entry.actionLabel!,
                            maxLines: 1,
                            style: textTheme.labelLarge?.copyWith(
                              color: actionColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = _current;
    return _AppToastScope(
      controller: this,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (entry != null)
            ListenableBuilder(
              listenable: Listenable.merge([
                AppTokens.bottomChromeObstruction,
                _AppToastKeepoutState.height,
              ]),
              builder: (context, _) {
                final window = MediaQuery.sizeOf(context);
                final padding = MediaQuery.paddingOf(context);
                final keepout = _AppToastKeepoutState.height.value;
                final clearance = [
                  MediaQuery.viewInsetsOf(context).bottom,
                  padding.bottom,
                  AppTokens.bottomChromeObstruction.value,
                  // A sheet pulled to the top leaves no room above it.
                  if (window.height - keepout - padding.top >= 72) keepout,
                ].reduce(math.max);
                final horizontalGutter = AppTokens.gutter(window.width);

                return Positioned(
                  left: horizontalGutter,
                  right: horizontalGutter,
                  bottom: clearance + 12,
                  child: IgnorePointer(
                    ignoring: _hiding,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        heightFactor: 1,
                        child: AnimatedBuilder(
                          animation: _controller,
                          child: Semantics(
                            key: ValueKey<int>(entry.id),
                            container: true,
                            liveRegion: true,
                            child: _buildToastSurface(context, entry),
                          ),
                          builder: (context, child) {
                            final raw = _controller.value;
                            final opacity = raw.clamp(0.0, 1.0);
                            final slideY = (1.0 - raw) * 14.0;
                            final scale = 0.94 + 0.06 * raw;
                            return Opacity(
                              opacity: opacity,
                              child: Transform.translate(
                                offset: Offset(0, slideY),
                                child: Transform.scale(
                                  scale: scale,
                                  child: child,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Keeps toasts above [child], which covers the foot of the window: a sheet,
/// or a bar floating over the end of a page. The topmost route's one counts.
class AppToastKeepout extends StatefulWidget {
  const AppToastKeepout({super.key, required this.child});
  final Widget child;

  @override
  State<AppToastKeepout> createState() => _AppToastKeepoutState();
}

class _AppToastKeepoutState extends State<AppToastKeepout>
    with WidgetsBindingObserver {
  /// From the foot of the window to the top of what covers it.
  static final height = ValueNotifier<double>(0);
  static _AppToastKeepoutState? _owner;

  double _window = 0;
  bool _current = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // The tree is locked while this one is taken down.
    scheduleMicrotask(_release);
    super.dispose();
  }

  void _release() {
    if (_owner != this) return;
    _owner = null;
    height.value = 0;
  }

  void _measure(Duration _) {
    if (!mounted) return;
    if (!_current) return _release();
    final box = context.findRenderObject()! as RenderBox;
    _owner = this;
    height.value = math.max(0, _window - box.localToGlobal(Offset.zero).dy);
  }

  @override
  Widget build(BuildContext context) {
    _window = MediaQuery.sizeOf(context).height;
    _current = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    return widget.child;
  }
}

void _showFallbackSnackBar(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  if (!messenger.mounted) return;
  final effectiveDuration =
      duration ??
      (actionLabel != null
          ? const Duration(seconds: 5)
          : const Duration(seconds: 3));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: effectiveDuration,
        content: Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}

/// Shows a single-line toast replacing any active toast (default 3s, or 5s when
/// [actionLabel] is provided) with `Semantics(liveRegion: true)`.
/// Fallback: if no [AppToastHost] ancestor is mounted (standalone widget tests
/// pumping bare `MaterialApp`), delegates to `ScaffoldMessenger.maybeOf(context)`.
void showAppToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final host = AppToastHost.maybeOf(context);
  if (host != null) {
    host.show(
      message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
    return;
  }
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger != null) {
    _showFallbackSnackBar(
      messenger,
      message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }
}

/// Captures a toast sender before an `await` whose widget may unmount before
/// completion (e.g., `downloadMusic` / `deleteMusicDownload`).
AppToastCallback captureAppToast(BuildContext context) {
  final host = context
      .getInheritedWidgetOfExactType<_AppToastScope>()
      ?.controller;
  final messenger = host == null ? ScaffoldMessenger.maybeOf(context) : null;
  return (
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    if (host != null) {
      if (host._mountedAndActive) {
        host.show(
          message,
          actionLabel: actionLabel,
          onAction: onAction,
          duration: duration,
        );
      }
      return;
    }
    if (messenger != null) {
      _showFallbackSnackBar(
        messenger,
        message,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
      );
    }
  };
}

void hideAppToast(BuildContext context) {
  final host = AppToastHost.maybeOf(context);
  if (host != null) {
    host.hide();
    return;
  }
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
}
