import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../app/theme/app_tokens.dart';
import 'app_controls.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'app_pressable.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_glass_surface.dart';

bool _canAnimateDialog(BuildContext context) =>
    AppGlassScope.of(context).canAnimate &&
    !MediaQuery.disableAnimationsOf(context);

/// Confirmation prompt. Returns `true` only when confirmed, `false` on cancel
/// or barrier dismiss.
/// Wave 1: centered dialog matching current `AlertDialog`.
/// Wave 1.9: compact width uses bottom action sheet (omits explicit cancel
/// button ONLY when `barrierDismissible == true`; keeps [cancelLabel] button
/// when `barrierDismissible == false`); wide width uses compact left-aligned
/// dialog. When [destructive] is true, confirm action uses `colorScheme.error`.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  IconData? icon,
  String confirmLabel = '确认',
  String cancelLabel = '取消',
  bool destructive = false,
  bool barrierDismissible = true,
  bool? adaptiveSheet,
}) async {
  final useAdaptive = adaptiveSheet ?? AppDialog.useAdaptiveConfirmSheet;
  final width = MediaQuery.sizeOf(context).width;

  if (useAdaptive && width < AppTokens.expanded) {
    final canAnimate = _canAnimateDialog(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final barrierLabel = MaterialLocalizations.of(
      context,
    ).modalBarrierDismissLabel;
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      _AppConfirmSheetRoute(
        barrierDismissible: barrierDismissible,
        barrierLabel: barrierLabel,
        barrierColor: Colors.black.withValues(alpha: dark ? .54 : .36),
        canAnimate: canAnimate,
        builder: (sheetContext) => AppConfirmSheetSurface(
          title: title,
          message: message,
          content: content,
          icon: icon,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          destructive: destructive,
          showCancelButton: !barrierDismissible,
          onConfirm: () {
            unawaited(AppHaptics.light(sheetContext));
            Navigator.of(sheetContext).pop(true);
          },
          onCancel: () => Navigator.of(sheetContext).pop(false),
        ),
      ),
    );
    return result ?? false;
  }

  Widget? body;
  if (message != null && content != null) {
    body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        const SizedBox(height: 12),
        content,
      ],
    );
  } else if (message != null) {
    body = Text(message);
  } else {
    body = content;
  }

  final confirmed = await showAppDialog<bool>(
    context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) => AppDialog(
      modernLayout: useAdaptive,
      maxWidth: useAdaptive ? 380 : 420,
      icon: icon == null
          ? null
          : Icon(
              icon,
              size: 24,
              color: destructive
                  ? Theme.of(dialogContext).colorScheme.error
                  : Theme.of(dialogContext).colorScheme.primary,
            ),
      title: Text(title),
      content: body,
      actions: [
        AppButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        if (destructive)
          _DestructiveDialogButton(
            label: confirmLabel,
            onPressed: () {
              unawaited(AppHaptics.light(dialogContext));
              Navigator.of(dialogContext).pop(true);
            },
          )
        else
          AppButton(
            primary: true,
            onPressed: () {
              unawaited(AppHaptics.light(dialogContext));
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(confirmLabel),
          ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Presents a custom dialog (such as [AppDialog] with form inputs or previews)
/// on the root navigator.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  if (!_canAnimateDialog(context)) {
    return showGeneralDialog<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: Duration.zero,
      pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    );
  }
  return showDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: barrierDismissible,
    builder: builder,
  );
}

/// Structured dialog surface replacing `AlertDialog` and `SimpleDialog`.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    this.actions = const [],
    this.scrollable = false,
    this.maxWidth = 420,
    this.contentPadding,
    this.modernLayout,
  });

  /// Wave 1 keeps `false` so mechanical replacements match baseline `AlertDialog`;
  /// Wave 1.9 flips this to `true` (compact left-aligned bold-title dialog on
  /// wide viewports and bottom action sheet for mobile confirmations).
  static const bool useAdaptiveConfirmSheet = false;

  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final bool scrollable;
  final double maxWidth;
  final EdgeInsetsGeometry? contentPadding;
  final bool? modernLayout;

  @override
  Widget build(BuildContext context) {
    final useModern = modernLayout ?? useAdaptiveConfirmSheet;
    if (!useModern) {
      return AlertDialog(
        icon: icon,
        title: title,
        content: content == null
            ? null
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(120, maxWidth - 48),
                ),
                child: content,
              ),
        contentPadding: contentPadding,
        scrollable: scrollable,
        actions: actions.isEmpty ? null : actions,
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final resolvedContentPadding =
        contentPadding ??
        EdgeInsets.fromLTRB(
          24,
          title == null && icon == null ? 24 : 12,
          24,
          actions.isEmpty ? 24 : 20,
        );

    Widget? headerSection;
    if (icon != null || title != null) {
      headerSection = Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          content == null && actions.isEmpty ? 24 : 0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              icon!,
              if (title != null) const SizedBox(height: 12),
            ],
            if (title != null)
              DefaultTextStyle.merge(
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
                textAlign: TextAlign.start,
                child: title!,
              ),
          ],
        ),
      );
    }

    Widget? bodySection;
    if (content != null) {
      final styledContent = Padding(
        padding: resolvedContentPadding,
        child: DefaultTextStyle.merge(
          style: textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          child: content!,
        ),
      );
      bodySection = scrollable
          ? Flexible(child: SingleChildScrollView(child: styledContent))
          : Flexible(child: SingleChildScrollView(child: styledContent));
    }

    Widget? actionsSection;
    if (actions.isNotEmpty) {
      actionsSection = Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          content == null ? 20 : 0,
          24,
          20,
        ),
        child: OverflowBar(
          alignment: MainAxisAlignment.end,
          spacing: 8,
          overflowAlignment: OverflowBarAlignment.end,
          overflowSpacing: 8,
          children: actions,
        ),
      );
    }

    final Widget column = scrollable && content != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ?headerSection,
                      Padding(
                        padding: resolvedContentPadding,
                        child: DefaultTextStyle.merge(
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          child: content!,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ?actionsSection,
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?headerSection,
              ?bodySection,
              ?actionsSection,
            ],
          );

    return Dialog(
      backgroundColor: colors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: AppShape.border(
        AppTokens.panelRadius,
        side: highContrast
            ? BorderSide(color: colors.outline, width: 1.5)
            : BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: column,
      ),
    );
  }
}

class _DestructiveDialogButton extends StatelessWidget {
  const _DestructiveDialogButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final target = AppTokens.controlTarget(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size(target, target),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        backgroundColor: colors.error,
        foregroundColor: colors.onError,
        disabledBackgroundColor: colors.onSurface.withValues(alpha: .08),
        disabledForegroundColor: colors.onSurface.withValues(alpha: .38),
        shape: AppShape.pill,
        splashFactory: NoSplash.splashFactory,
        tapTargetSize: theme.materialTapTargetSize,
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 14,
          height: 1.3,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Visual surface of the compact-viewport confirmation bottom action sheet
/// (`docs/ui-overhaul.md` 3.5 & 6.3). Exposed internally in the library so
/// gallery tests can also render static specimens side-by-side.
class AppConfirmSheetSurface extends StatelessWidget {
  const AppConfirmSheetSurface({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.confirmLabel = '确认',
    this.cancelLabel = '取消',
    this.destructive = false,
    this.showCancelButton = false,
    required this.onConfirm,
    this.onCancel,
  });

  final String title;
  final String? message;
  final Widget? content;
  final IconData? icon;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final bool showCancelButton;
  final VoidCallback onConfirm;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final brightness = colors.brightness;
    final foreground = AppGlassSurface.foregroundColor(brightness);
    final secondaryForeground = MediaQuery.highContrastOf(context)
        ? foreground
        : colors.onSurfaceVariant;
    final minActionHeight = math.max(
      48.0,
      MediaQuery.textScalerOf(context).scale(14) * 1.3 + 18,
    );

    final confirmFill = destructive ? colors.error : colors.primary;
    final confirmText = destructive ? colors.onError : colors.onPrimary;
    final cancelFill = brightness == Brightness.dark
        ? Colors.white.withValues(alpha: .10)
        : Colors.black.withValues(alpha: .06);

    return AppGlassSurface(
      radius: AppTokens.panelRadius,
      foreground: foreground,
      child: Padding(
        // Clear of panelRadius corners on all four sides.
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (icon != null) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(
                    icon,
                    size: 26,
                    color: destructive ? colors.error : colors.primary,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(
                title,
                textAlign: TextAlign.start,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.start,
                  style: textTheme.bodyMedium?.copyWith(
                    color: secondaryForeground,
                  ),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: 12),
                DefaultTextStyle.merge(
                  style: textTheme.bodyMedium?.copyWith(
                    color: secondaryForeground,
                  ),
                  child: content!,
                ),
              ],
              const SizedBox(height: 20),
              AppPressable(
                onTap: onConfirm,
                shape: AppShape.pill,
                semanticLabel: confirmLabel,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minActionHeight),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: confirmFill,
                      shape: AppShape.pill,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      child: Center(
                        child: Text(
                          confirmLabel,
                          textAlign: TextAlign.center,
                          style: textTheme.labelLarge?.copyWith(
                            color: confirmText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (showCancelButton) ...[
                const SizedBox(height: 10),
                AppPressable(
                  onTap: onCancel,
                  shape: AppShape.pill,
                  semanticLabel: cancelLabel,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minActionHeight),
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: cancelFill,
                        shape: AppShape.pill.copyWith(
                          side: MediaQuery.highContrastOf(context)
                              ? BorderSide(color: colors.outline)
                              : BorderSide.none,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Center(
                          child: Text(
                            cancelLabel,
                            textAlign: TextAlign.center,
                            style: textTheme.labelLarge?.copyWith(
                              color: foreground,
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
}

class _AppConfirmSheetRoute extends PopupRoute<bool> {
  _AppConfirmSheetRoute({
    required this.builder,
    required this.barrierDismissible,
    required this.barrierLabel,
    required this.barrierColor,
    required this.canAnimate,
  });

  final WidgetBuilder builder;
  final bool canAnimate;

  @override
  final bool barrierDismissible;

  @override
  final String barrierLabel;

  @override
  final Color barrierColor;

  @override
  Duration get transitionDuration =>
      canAnimate ? const Duration(milliseconds: 420) : Duration.zero;

  @override
  Duration get reverseTransitionDuration =>
      canAnimate ? const Duration(milliseconds: 240) : Duration.zero;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final mq = MediaQuery.of(context);
    final bottomInset =
        math.max(8.0, mq.padding.bottom + 8.0) + mq.viewInsets.bottom;

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: barrierLabel,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            8,
            mq.padding.top + 24,
            8,
            bottomInset,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: builder(context),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!canAnimate) return child;
    final spring = SpringSimulation(AppSprings.smooth, 0, 1, 0);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final isReverse = animation.status == AnimationStatus.reverse;
        final t = isReverse
            ? 1.0 - AppCurves.exit.transform(1.0 - animation.value)
            : (animation.isCompleted
                  ? 1.0
                  : spring.x(animation.value * 0.75).clamp(0.0, 1.0));
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 72.0),
            child: child,
          ),
        );
      },
    );
  }
}
