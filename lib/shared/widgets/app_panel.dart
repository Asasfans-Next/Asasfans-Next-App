import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../app/theme/app_tokens.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'app_toast.dart';
import 'glass/app_glass_scope.dart';
import 'glass/app_glass_surface.dart';

/// Inset floating glass sheet at half detent, transitioning to edge-to-edge
/// solid at full detent (Wave 1.9+).
const bool useInsetGlassSheet = true;

bool _canAnimateSheet(BuildContext context) =>
    AppGlassScope.of(context).canAnimate &&
    !MediaQuery.disableAnimationsOf(context);

double _effectiveKeyboardBottom(
  BuildContext routeContext,
  BuildContext callerContext,
  double initialCallerKeyboard,
) {
  final routeKb = MediaQuery.viewInsetsOf(routeContext).bottom;
  final callerKb = callerContext.mounted
      ? (callerContext
                .getInheritedWidgetOfExactType<MediaQuery>()
                ?.data
                .viewInsets
                .bottom ??
            initialCallerKeyboard)
      : initialCallerKeyboard;
  return math.max(routeKb, callerKb);
}

List<double> _normalizeDetents(List<double> detents) {
  if (detents.isEmpty) return const [0.80];
  final clamped = [
    for (final d in detents.take(2)) d.clamp(0.25, 1.0).toDouble(),
  ]..sort();
  if (clamped.length == 2 && (clamped[1] - clamped[0]).abs() < 0.06) {
    return [clamped.last];
  }
  return clamped;
}

/// Primary sheet / popover entry point.
/// Compact (< 840): modal bottom sheet supporting 1 or 2 [detents] (Wave 1.9:
/// inset 8 + glass at half detent, solid edge-to-edge at full detent; keyboard-safe).
/// Wide (>= 840): anchored popover beside [anchorContext] when provided, else
/// centered panel constrained to [maxWidth].
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  List<double> detents = const [0.80],
  double maxWidth = 680,
  BuildContext? anchorContext,
  bool showDragHandle = true,
  bool isDismissible = true,
  bool? insetGlass,
}) {
  final normalizedDetents = _normalizeDetents(detents);
  final wide = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
  final initialCallerKb = MediaQuery.viewInsetsOf(context).bottom;
  final canAnimate = _canAnimateSheet(context);
  final useGlassSheet = insetGlass ?? useInsetGlassSheet;

  if (wide) {
    if (anchorContext != null && anchorContext.mounted) {
      final navigator = Navigator.of(context, rootNavigator: true);
      final anchorBox = anchorContext.findRenderObject();
      final overlayBox = navigator.overlay?.context.findRenderObject();
      if (anchorBox is RenderBox &&
          anchorBox.hasSize &&
          overlayBox is RenderBox &&
          overlayBox.hasSize) {
        final topLeft = anchorBox.localToGlobal(
          Offset.zero,
          ancestor: overlayBox,
        );
        final bottomRight = anchorBox.localToGlobal(
          anchorBox.size.bottomRight(Offset.zero),
          ancestor: overlayBox,
        );
        final anchorRect = Rect.fromPoints(topLeft, bottomRight);
        final dark = Theme.of(context).brightness == Brightness.dark;
        final barrierLabel = MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel;
        return navigator.push<T>(
          _AppAnchoredPopoverRoute<T>(
            anchorRect: anchorRect,
            maxWidth: maxWidth,
            heightFactor: normalizedDetents.last,
            isDismissible: isDismissible,
            barrierLabel: barrierLabel,
            barrierColor: Colors.black.withValues(alpha: dark ? .20 : .08),
            canAnimate: canAnimate,
            callerContext: context,
            initialCallerKeyboard: initialCallerKb,
            builder: builder,
          ),
        );
      }
    }

    Widget wideDialogContent(BuildContext dialogContext) {
      final mq = MediaQuery.of(dialogContext);
      final kb = _effectiveKeyboardBottom(
        dialogContext,
        context,
        initialCallerKb,
      );
      final available = math.max(
        0.0,
        mq.size.height - kb - mq.padding.vertical - 96,
      );
      return Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: EdgeInsets.fromLTRB(24, 24, 24, 24 + kb),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(
            width: maxWidth,
            height: math.min(
              mq.size.height * normalizedDetents.last,
              available,
            ),
            child: builder(dialogContext),
          ),
        ),
      );
    }

    if (!canAnimate) {
      return showGeneralDialog<T>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: isDismissible,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: Colors.black54,
        transitionDuration: Duration.zero,
        pageBuilder: (dialogContext, _, _) => wideDialogContent(dialogContext),
      );
    }

    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: isDismissible,
      builder: wideDialogContent,
    );
  }

  if (!useGlassSheet && normalizedDetents.length <= 1) {
    final factor = normalizedDetents.first;
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: showDragHandle,
      isDismissible: isDismissible,
      enableDrag: isDismissible,
      constraints: BoxConstraints(maxWidth: maxWidth),
      builder: (sheetContext) {
        final mq = MediaQuery.of(sheetContext);
        final kb = _effectiveKeyboardBottom(
          sheetContext,
          context,
          initialCallerKb,
        );
        final available = math.max(
          0.0,
          mq.size.height - kb - mq.padding.vertical - 96,
        );
        return Padding(
          padding: EdgeInsets.only(bottom: kb),
          child: SizedBox(
            width: maxWidth,
            height: math.min(mq.size.height * factor, available),
            child: builder(sheetContext),
          ),
        );
      },
    );
  }

  final dark = Theme.of(context).brightness == Brightness.dark;
  final barrierLabel = MaterialLocalizations.of(
    context,
  ).modalBarrierDismissLabel;
  return Navigator.of(context, rootNavigator: true).push<T>(
    _AppDetentSheetRoute<T>(
      detents: normalizedDetents,
      maxWidth: maxWidth,
      showDragHandle: showDragHandle,
      isDismissible: isDismissible,
      barrierLabel: barrierLabel,
      barrierColor: Colors.black.withValues(alpha: dark ? .52 : .22),
      canAnimate: canAnimate,
      callerContext: context,
      initialCallerKeyboard: initialCallerKb,
      builder: builder,
    ),
  );
}

/// Preserved named-parameter wrapper forwarding to [showAppSheet] so all
/// existing `showAppPanel` call sites remain source-compatible.
Future<T?> showAppPanel<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 680,
  double heightFactor = .80,
  List<double>? detents,
  BuildContext? anchorContext,
}) => showAppSheet<T>(
  context,
  builder: builder,
  detents: detents ?? [heightFactor],
  maxWidth: maxWidth,
  anchorContext: anchorContext,
);

/// Visual surface for [showAppSheet]'s detent-aware container. At
/// `fullProgress == 0` renders an inset floating glass sheet (`panelRadius` on
/// all four corners); at `fullProgress == 1` renders an edge-to-edge solid
/// sheet (`panelRadius` on top corners only, zero backdrop sampling).
class AppSheetSurface extends StatelessWidget {
  const AppSheetSurface({
    super.key,
    required this.child,
    this.fullProgress = 0.0,
    this.showDragHandle = true,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
  });

  final Widget child;
  final double fullProgress;
  final bool showDragHandle;
  final GestureDragStartCallback? onDragStart;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final clampedFull = fullProgress.clamp(0.0, 1.0);
    final isSolidFull = clampedFull >= 0.98;
    final handleColor = colors.outline.withValues(
      alpha: highContrast ? 1.0 : 0.45,
    );

    Widget inner = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDragHandle)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: onDragStart,
            onVerticalDragUpdate: onDragUpdate,
            onVerticalDragEnd: onDragEnd,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Center(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: handleColor,
                    shape: AppShape.pill,
                  ),
                  child: const SizedBox(width: 36, height: 4),
                ),
              ),
            ),
          ),
        Expanded(child: child),
      ],
    );

    if (isSolidFull) {
      final topShape = AppShape.verticalTop(
        AppTokens.panelRadius,
        side: highContrast
            ? BorderSide(color: colors.outline, width: 1.5)
            : BorderSide.none,
      );
      return DecoratedBox(
        decoration: ShapeDecoration(color: colors.surface, shape: topShape),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: topShape),
          child: inner,
        ),
      );
    }

    if (clampedFull > 0.01) {
      inner = DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: clampedFull),
        ),
        child: inner,
      );
    }

    return AppGlassSurface(
      radius: AppTokens.panelRadius,
      wash: AppGlassSurface.backing(colors),
      child: inner,
    );
  }
}

class _AppDetentSheetRoute<T> extends PopupRoute<T> {
  _AppDetentSheetRoute({
    required this.detents,
    required this.maxWidth,
    required this.showDragHandle,
    required this.isDismissible,
    required this.barrierLabel,
    required this.barrierColor,
    required this.canAnimate,
    required this.callerContext,
    required this.initialCallerKeyboard,
    required this.builder,
  });

  final List<double> detents;
  final double maxWidth;
  final bool showDragHandle;
  final bool isDismissible;
  final bool canAnimate;
  final BuildContext callerContext;
  final double initialCallerKeyboard;
  final WidgetBuilder builder;

  @override
  bool get barrierDismissible => isDismissible;

  @override
  final String barrierLabel;

  @override
  final Color barrierColor;

  @override
  Duration get transitionDuration =>
      canAnimate ? const Duration(milliseconds: 450) : Duration.zero;

  @override
  Duration get reverseTransitionDuration =>
      canAnimate ? const Duration(milliseconds: 260) : Duration.zero;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: barrierLabel,
      child: Material(
        type: MaterialType.transparency,
        child: _AppDetentSheetView(
          detents: detents,
          maxWidth: maxWidth,
          showDragHandle: showDragHandle,
          isDismissible: isDismissible,
          routeAnimation: animation,
          canAnimate: canAnimate,
          callerContext: callerContext,
          initialCallerKeyboard: initialCallerKeyboard,
          builder: builder,
        ),
      ),
    );
  }
}

class _AppDetentSheetView extends StatefulWidget {
  const _AppDetentSheetView({
    required this.detents,
    required this.maxWidth,
    required this.showDragHandle,
    required this.isDismissible,
    required this.routeAnimation,
    required this.canAnimate,
    required this.callerContext,
    required this.initialCallerKeyboard,
    required this.builder,
  });

  final List<double> detents;
  final double maxWidth;
  final bool showDragHandle;
  final bool isDismissible;
  final Animation<double> routeAnimation;
  final bool canAnimate;
  final BuildContext callerContext;
  final double initialCallerKeyboard;
  final WidgetBuilder builder;

  @override
  State<_AppDetentSheetView> createState() => _AppDetentSheetViewState();
}

class _AppDetentSheetViewState extends State<_AppDetentSheetView>
    with SingleTickerProviderStateMixin {
  final GlobalKey _bodyKey = GlobalKey();
  late final AnimationController _detentController =
      AnimationController.unbounded(value: widget.detents.first, vsync: this);
  late double _settledDetent = widget.detents.first;

  @override
  void dispose() {
    _detentController.dispose();
    super.dispose();
  }

  double _fullProgressFor(double fraction) {
    final topDetent = widget.detents.last;
    if (topDetent < 0.88 && widget.detents.length == 1) {
      return 0.0;
    }
    final fullStop = math.max(0.88, topDetent);
    const start = 0.70;
    if (fraction <= start) return 0.0;
    return ((fraction - start) / (fullStop - start)).clamp(0.0, 1.0);
  }

  void _handleDragStart(DragStartDetails details) {
    _detentController.stop();
  }

  void _handleDragUpdate(DragUpdateDetails details, double usableHeight) {
    if (usableHeight <= 0) return;
    final deltaFraction = -(details.primaryDelta ?? 0) / usableHeight;
    final minAllowed = widget.isDismissible
        ? widget.detents.first * 0.35
        : widget.detents.first * 0.88;
    final maxAllowed = math.min(1.0, widget.detents.last + 0.04);
    _detentController.value = (_detentController.value + deltaFraction).clamp(
      minAllowed,
      maxAllowed,
    );
  }

  void _handleDragEnd(DragEndDetails details, double usableHeight) {
    final dyVelocity = details.primaryVelocity ?? 0.0;
    final fractionVelocity = usableHeight > 0
        ? -dyVelocity / usableHeight
        : 0.0;
    final current = _detentController.value;
    final lowest = widget.detents.first;

    if (widget.isDismissible &&
        ((current < lowest * 0.72 && dyVelocity >= -100) ||
            (dyVelocity > 750 && current <= lowest + 0.08))) {
      Navigator.of(context).pop();
      return;
    }

    double target = lowest;
    if (widget.detents.length > 1) {
      final upper = widget.detents.last;
      final mid = (lowest + upper) / 2.0;
      if (dyVelocity < -520) {
        target = upper;
      } else if (dyVelocity > 520) {
        target = lowest;
      } else {
        target = current >= mid ? upper : lowest;
      }
    }

    if ((target - _settledDetent).abs() > 0.01) {
      _settledDetent = target;
      unawaited(AppHaptics.selection(context));
    }

    unawaited(
      _detentController.springTo(
        context,
        target,
        spring: AppSprings.smooth,
        velocity: fractionVelocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final kb = _effectiveKeyboardBottom(
      context,
      widget.callerContext,
      widget.initialCallerKeyboard,
    );
    final safeTop = mq.padding.top;
    final safeBottom = mq.padding.bottom;
    final usableHeight = math.max(120.0, mq.size.height - safeTop - kb);
    final enterSpring = SpringSimulation(AppSprings.smooth, 0, 1, 0);
    final keyedChild = KeyedSubtree(
      key: _bodyKey,
      child: Builder(builder: widget.builder),
    );

    return AnimatedBuilder(
      animation: Listenable.merge([widget.routeAnimation, _detentController]),
      builder: (context, _) {
        final fraction = _detentController.value;
        final fullProgress = _fullProgressFor(fraction);
        final sideInset = 8.0 * (1.0 - fullProgress);
        final restingBottomGap = kb > 0
            ? (8.0 * (1.0 - fullProgress))
            : (math.max(8.0, safeBottom > 0 ? 8.0 : 8.0) *
                  (1.0 - fullProgress));
        final bottomOffset = kb + restingBottomGap;

        final maxSheetHeight = math.max(
          120.0,
          mq.size.height - safeTop - bottomOffset - (1.0 - fullProgress) * 12.0,
        );
        final targetHeight = kb > 0
            ? math.min(
                maxSheetHeight,
                math.max(mq.size.height * fraction, maxSheetHeight * 0.85),
              )
            : math.min(maxSheetHeight, mq.size.height * fraction);

        final effectiveMaxWidth = fullProgress >= 0.98
            ? math.max(widget.maxWidth, mq.size.width)
            : widget.maxWidth;

        double slideProgress = 1.0;
        if (widget.canAnimate) {
          final isReverse =
              widget.routeAnimation.status == AnimationStatus.reverse;
          if (isReverse) {
            slideProgress =
                1.0 -
                AppCurves.exit.transform(1.0 - widget.routeAnimation.value);
          } else if (widget.routeAnimation.isCompleted) {
            slideProgress = 1.0;
          } else {
            slideProgress = enterSpring
                .x(widget.routeAnimation.value * 0.75)
                .clamp(0.0, 1.0);
          }
        }

        final sheet = SizedBox(
          width: math.min(effectiveMaxWidth, mq.size.width - sideInset * 2),
          height: targetHeight,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: _handleDragStart,
            onVerticalDragUpdate: (d) => _handleDragUpdate(d, usableHeight),
            onVerticalDragEnd: (d) => _handleDragEnd(d, usableHeight),
            child: AppSheetSurface(
              fullProgress: fullProgress,
              showDragHandle: widget.showDragHandle,
              onDragStart: _handleDragStart,
              onDragUpdate: (d) => _handleDragUpdate(d, usableHeight),
              onDragEnd: (d) => _handleDragEnd(d, usableHeight),
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: keyedChild,
              ),
            ),
          ),
        );

        return Padding(
          padding: EdgeInsets.fromLTRB(
            sideInset,
            safeTop,
            sideInset,
            bottomOffset,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: Offset(
                0,
                (1.0 - slideProgress) * (targetHeight + bottomOffset),
              ),
              child: AppToastKeepout(child: sheet),
            ),
          ),
        );
      },
    );
  }
}

class _AppAnchoredPopoverRoute<T> extends PopupRoute<T> {
  _AppAnchoredPopoverRoute({
    required this.anchorRect,
    required this.maxWidth,
    required this.heightFactor,
    required this.isDismissible,
    required this.barrierLabel,
    required this.barrierColor,
    required this.canAnimate,
    required this.callerContext,
    required this.initialCallerKeyboard,
    required this.builder,
  });

  final Rect anchorRect;
  final double maxWidth;
  final double heightFactor;
  final bool isDismissible;
  final bool canAnimate;
  final BuildContext callerContext;
  final double initialCallerKeyboard;
  final WidgetBuilder builder;

  @override
  bool get barrierDismissible => isDismissible;

  @override
  final String barrierLabel;

  @override
  final Color barrierColor;

  @override
  Duration get transitionDuration =>
      canAnimate ? const Duration(milliseconds: 400) : Duration.zero;

  @override
  Duration get reverseTransitionDuration =>
      canAnimate ? const Duration(milliseconds: 200) : Duration.zero;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final mq = MediaQuery.of(context);
    final kb = _effectiveKeyboardBottom(
      context,
      callerContext,
      initialCallerKeyboard,
    );
    final popoverWidth = math.min(
      math.min(maxWidth, 460.0),
      mq.size.width - 32.0,
    );
    final availableHeight = math.max(
      180.0,
      mq.size.height - mq.padding.vertical - kb - 32.0,
    );
    final popoverHeight = math.min(
      mq.size.height * heightFactor,
      availableHeight,
    );
    final spring = SpringSimulation(AppSprings.snappy, 0, 1, 0);
    final alignRight = anchorRect.center.dx > mq.size.width * 0.55;
    final alignBottom = anchorRect.bottom > mq.size.height * 0.65;
    final origin = Alignment(alignRight ? 0.8 : -0.8, alignBottom ? 1.0 : -1.0);

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: barrierLabel,
      child: Material(
        type: MaterialType.transparency,
        child: CustomSingleChildLayout(
          delegate: _PopoverPositionDelegate(
            anchorRect: anchorRect,
            padding: mq.padding + EdgeInsets.only(bottom: kb),
          ),
          child: AnimatedBuilder(
            animation: animation,
            child: SizedBox(
              width: popoverWidth,
              height: popoverHeight,
              child: AppGlassSurface(
                radius: AppTokens.panelRadius,
                wash: AppGlassSurface.backing(Theme.of(context).colorScheme),
                child: ClipPath(
                  clipper: ShapeBorderClipper(
                    shape: AppShape.border(AppTokens.panelRadius),
                  ),
                  child: builder(context),
                ),
              ),
            ),
            builder: (context, child) {
              if (!canAnimate) return child!;
              final isReverse = animation.status == AnimationStatus.reverse;
              final raw = isReverse
                  ? 1.0 - AppCurves.exit.transform(1.0 - animation.value)
                  : (animation.isCompleted
                        ? 1.0
                        : spring.x(animation.value * 0.65));
              final opacity = raw.clamp(0.0, 1.0);
              final scale = math.max(0.01, 0.40 + 0.60 * raw);
              return IgnorePointer(
                ignoring: isReverse,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    alignment: origin,
                    scale: scale,
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PopoverPositionDelegate extends SingleChildLayoutDelegate {
  const _PopoverPositionDelegate({
    required this.anchorRect,
    required this.padding,
  });

  final Rect anchorRect;
  final EdgeInsets padding;

  static const double _margin = 16.0;
  static const double _gap = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.max(
        200.0,
        constraints.maxWidth - padding.horizontal - _margin * 2,
      ),
      maxHeight: math.max(
        160.0,
        constraints.maxHeight - padding.vertical - _margin * 2,
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final preferRight = anchorRect.center.dx > size.width * 0.55;
    var dx = preferRight ? anchorRect.right - childSize.width : anchorRect.left;
    final minX = padding.left + _margin;
    final maxX = math.max(
      minX,
      size.width - padding.right - childSize.width - _margin,
    );
    dx = dx.clamp(minX, maxX);

    final minY = padding.top + _margin;
    final maxY = math.max(
      minY,
      size.height - padding.bottom - childSize.height - _margin,
    );
    var dy = anchorRect.bottom + _gap;
    if (dy > maxY && anchorRect.top - _gap - childSize.height >= minY) {
      dy = anchorRect.top - _gap - childSize.height;
    }
    dy = dy.clamp(minY, maxY);

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_PopoverPositionDelegate oldDelegate) =>
      oldDelegate.anchorRect != anchorRect || oldDelegate.padding != padding;
}

/// Every feed's filter panel, the same in a bottom sheet and inline on a wide
/// window: the title with 重置 and close, titled [sections] in one column,
/// then 取消 and 应用筛选. Inline ([embedded]) it is as tall as its content.
class AppFilterPanel extends StatelessWidget {
  const AppFilterPanel({
    super.key,
    required this.title,
    required this.sections,
    required this.onReset,
    required this.onApply,
    required this.onClose,
    this.embedded = false,
  });
  final String title;
  final List<Widget> sections;
  final VoidCallback onReset;
  final VoidCallback onApply;
  final VoidCallback onClose;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final fields = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: sections,
      ),
    );
    return Column(
      mainAxisSize: embedded ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanelHeader(
          title: title,
          closeLabel: '关闭筛选',
          onClose: onClose,
          actions: [AppButton(onPressed: onReset, child: const Text('重置'))],
        ),
        if (embedded)
          fields
        else
          Expanded(child: SingleChildScrollView(child: fields)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              children: [
                AppButton(onPressed: onClose, child: const Text('取消')),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    primary: true,
                    onPressed: onApply,
                    child: const Text('应用筛选'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One titled group of an [AppFilterPanel].
class AppFilterSection extends StatelessWidget {
  const AppFilterSection({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
      child,
    ],
  );
}

/// Single-choice buttons that wrap, for a group with too many options to
/// sit side by side in [AppSegments].
class AppChoiceWrap<T> extends StatelessWidget {
  const AppChoiceWrap({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
  });
  final List<T> values;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        AppChoice(
          selected: value == selected,
          onSelected: (_) => onChanged(value),
          label: Text(labelOf(value)),
        ),
    ],
  );
}

/// Fixed title row; the panel body below it owns scrolling. The panel is a
/// solid surface, so the header is plain rather than a glass layer on nothing.
class AppPanelHeader extends StatelessWidget {
  const AppPanelHeader({
    super.key,
    required this.title,
    this.closeLabel = '关闭',
    this.actions = const [],
    this.onClose,
    this.canClose = true,
  });
  final String title;
  final String closeLabel;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final bool canClose;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Padding(
      // Clear of the panel's large corners: the title and the close button
      // sit inside the curve, not under it.
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ...actions,
          AppButton.icon(
            tooltip: closeLabel,
            onPressed: canClose
                ? (onClose ?? () => Navigator.pop(context))
                : null,
            icon: const Icon(AppIcons.close),
          ),
        ],
      ),
    ),
  );
}
