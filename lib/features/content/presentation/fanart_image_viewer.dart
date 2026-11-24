import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';

import '../../../shared/widgets/media_image_policy.dart';

/// One picture on two routes: opening and closing read as that picture
/// changing shape. In flight it covers a box that goes from one end's shape
/// to the other's, so a cropped tile opens up into the whole work.
class ArtworkHero extends StatelessWidget {
  const ArtworkHero({
    required this.tag,
    required this.imageFor,
    required this.child,
    this.radius = 0,
    this.alignment = Alignment.center,
    this.enabled = true,
    super.key,
  });

  /// One of its kind on its route; null keeps the picture where it is.
  final Object? tag;

  /// The picture as this end draws it in a box of that size, so a flight
  /// shows what is already decoded.
  final ImageProvider? Function(Size size) imageFor;
  final double radius;

  /// Where this end anchors a cropped picture.
  final Alignment alignment;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => tag == null
      ? child
      : HeroMode(
          // Reduced motion: the other route simply appears.
          enabled: enabled && !MediaQuery.disableAnimationsOf(context),
          child: Hero(
            tag: tag!,
            createRectTween: (begin, end) => RectTween(begin: begin, end: end),
            flightShuttleBuilder: _shuttle,
            child: child,
          ),
        );

  static (ArtworkHero, ImageProvider?) _end(BuildContext hero) {
    final art = hero.findAncestorWidgetOfExactType<ArtworkHero>()!;
    return (art, art.imageFor((hero.findRenderObject()! as RenderBox).size));
  }

  static Widget _shuttle(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    final push = direction == HeroFlightDirection.push;
    final (small, preview) = _end(push ? from : to);
    final (large, picture) = _end(push ? to : from);
    final tone = Theme.of(context).colorScheme.surfaceContainerHigh;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return ClipRRect(
          borderRadius: BorderRadius.circular(
            lerpDouble(small.radius, large.radius, t)!,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: tone),
              for (final image in [?preview, ?picture])
                Image(
                  image: image,
                  fit: BoxFit.cover,
                  alignment: Alignment.lerp(
                    small.alignment,
                    large.alignment,
                    t,
                  )!,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One finger pulling down. An upward drag stays with the page, and a second
/// finger means a pinch, which belongs to the zoom.
class _PullRecognizer extends VerticalDragGestureRecognizer {
  _PullRecognizer({super.debugOwner})
    : super(
        // A trackpad's scroll zooms, and a mouse has the close button.
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
        },
      ) {
    onlyAcceptDragOnThreshold = true;
  }

  bool Function() canPull = () => true;
  bool _tracking = false;
  bool _won = false;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      canPull() && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_tracking) {
      if (!_won) resolve(GestureDisposition.rejected);
      return;
    }
    _tracking = true;
    super.addAllowedPointer(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved > 0 &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );

  @override
  void acceptGesture(int pointer) {
    _won = true;
    super.acceptGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _tracking = false;
    _won = false;
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Root-navigator artwork route: touch/trackpad zoom, keyboard paging and a
/// separate fit-width reading mode for very long images.
///
/// The picture has the whole screen. The controls float over it and a tap
/// hides or brings them back; a double tap zooms in where it lands, and a
/// strip of thumbnails moves through a set. Pulled down before it is zoomed,
/// the picture follows the finger and shrinks, and the page beneath shows
/// through; let go, it goes back there or to its place here.
class FanartImageViewer extends StatefulWidget {
  const FanartImageViewer({
    required this.images,
    this.initial = 0,
    this.onOpenOriginal,
    this.heroTagOf,
    this.preview,
    super.key,
  });
  final List<Uri> images;
  final int initial;

  /// Opens a picture's own address outside the app, where it can be saved.
  final ValueChanged<Uri>? onOpenOriginal;

  /// The tag each picture has on the page this was opened from.
  final Object Function(int index)? heroTagOf;

  /// The first picture as that page shows it, drawn until the original has
  /// loaded.
  final ImageProvider? preview;
  @override
  State<FanartImageViewer> createState() => _FanartImageViewerState();
}

class _FanartImageViewerState extends State<FanartImageViewer>
    with SingleTickerProviderStateMixin {
  late int _index = widget.images.isEmpty
      ? 0
      : widget.initial.clamp(0, widget.images.length - 1);
  late PageController _controller = PageController(
    initialPage: _index,
    keepPage: false,
  );
  late List<TransformationController> _transforms = List.generate(
    widget.images.length,
    (_) => TransformationController()..addListener(_onTransform),
  );
  bool _zoomed = false;
  bool _reading = false;
  bool _chrome = true;
  Size _viewport = Size.zero;
  Offset? _doubleTapAt;
  late List<GlobalKey> _thumbs = [for (final _ in widget.images) GlobalKey()];

  /// How far the picture is pulled from its place, and the point it is held
  /// at, which stays under the finger as it shrinks.
  final _pull = ValueNotifier(Offset.zero);
  Offset _hold = Offset.zero;
  Offset _origin = Offset.zero;
  Offset _released = Offset.zero;
  bool _pulling = false;
  late final AnimationController _settle;

  /// Let go beyond this share of the height, or faster than this, the
  /// picture goes back to the page beneath.
  static const _pullShare = .16;
  static const _flick = 700.0;

  /// The preview's shape, which the original's box has too.
  late final int _previewIndex = _index;
  ImageStream? _previewStream;
  double? _previewRatio;
  late final _previewListener = ImageStreamListener((info, synchronous) {
    final ratio = info.image.width / info.image.height;
    info.dispose();
    if (!mounted || ratio == _previewRatio) return;
    // A decoded preview answers before the first build.
    if (synchronous) {
      _previewRatio = ratio;
    } else {
      setState(() => _previewRatio = ratio);
    }
  }, onError: (_, _) {});

  @override
  void initState() {
    super.initState();
    _settle = AnimationController.unbounded(vsync: this)
      ..addListener(() => _pull.value = _released * _settle.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_previewStream != null || widget.preview == null) return;
    _previewStream = widget.preview!.resolve(
      createLocalImageConfiguration(context),
    )..addListener(_previewListener);
  }

  void _pullStart(DragStartDetails details) {
    if (_settle.isAnimating) {
      _settle.stop();
    } else {
      _hold = details.localPosition;
    }
    _origin = details.globalPosition - _pull.value;
    setState(() => _pulling = true);
  }

  void _pullUpdate(DragUpdateDetails details) =>
      _pull.value = details.globalPosition - _origin;

  Future<void> _pullEnd(DragEndDetails details) async {
    final speed = details.primaryVelocity ?? 0;
    final distance = _pull.value.dy;
    if (distance > 0 &&
        speed > -_flick &&
        (speed > _flick || distance > _viewport.height * _pullShare) &&
        await Navigator.maybePop(context)) {
      return;
    }
    if (!mounted) return;
    setState(() => _pulling = false);
    _released = _pull.value;
    _settle.value = 1;
    unawaited(
      _settle.springTo(
        context,
        0,
        velocity: speed / math.max(1, _released.distance),
      ),
    );
  }

  @override
  void didUpdateWidget(FanartImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(widget.images, oldWidget.images) &&
        widget.initial == oldWidget.initial) {
      return;
    }
    _controller.dispose();
    for (final transform in _transforms) {
      transform.dispose();
    }
    _index = widget.images.isEmpty
        ? 0
        : widget.initial.clamp(0, widget.images.length - 1);
    _controller = PageController(initialPage: _index, keepPage: false);
    _transforms = List.generate(
      widget.images.length,
      (_) => TransformationController()..addListener(_onTransform),
    );
    _thumbs = [for (final _ in widget.images) GlobalKey()];
    _zoomed = false;
    _reading = false;
    _previewRatio = null;
  }

  void _onTransform() {
    if (!mounted || _transforms.isEmpty) return;
    final zoomed = _transforms[_index].value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  void _page(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.images.length || !_controller.hasClients) {
      return;
    }
    final duration = appMotion(context, AppTokens.controlMotion);
    if (duration == Duration.zero) {
      _controller.jumpToPage(next);
    } else {
      _controller.animateToPage(
        next,
        duration: duration,
        curve: AppCurves.standard,
      );
    }
  }

  void _zoom(double factor, {Offset? focal}) {
    if (_transforms.isEmpty) return;
    if (_reading) setState(() => _reading = false);
    final transform = _transforms[_index];
    final scale = (transform.value.getMaxScaleOnAxis() * factor).clamp(
      1.0,
      6.0,
    );
    if (scale == 1) {
      _reset();
      return;
    }
    final center = focal ?? Offset(_viewport.width / 2, _viewport.height / 2);
    final scene = transform.toScene(center);
    transform.value = Matrix4.identity()
      ..translateByDouble(
        center.dx - scene.dx * scale,
        center.dy - scene.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _reset() {
    if (_transforms.isNotEmpty) _transforms[_index].value = Matrix4.identity();
  }

  /// In to 2.5x where the finger landed, or back out when already in.
  void _doubleTap() {
    if (_zoomed) {
      _reset();
    } else {
      _zoom(2.5, focal: _doubleTapAt);
    }
  }

  void _onPage(int index) {
    setState(() => _index = index);
    _onTransform();
    final thumb = _thumbs[index].currentContext;
    if (thumb != null) {
      Scrollable.ensureVisible(
        thumb,
        alignment: .5,
        duration: appMotion(context, AppTokens.controlMotion),
        curve: AppCurves.standard,
      );
    }
  }

  void _show(int index) {
    if (!_controller.hasClients) return;
    final duration = appMotion(context, AppTokens.controlMotion);
    if (duration == Duration.zero) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: duration,
        curve: AppCurves.standard,
      );
    }
  }

  @override
  void dispose() {
    _previewStream?.removeListener(_previewListener);
    _settle.dispose();
    _pull.dispose();
    _controller.dispose();
    for (final transform in _transforms) {
      transform.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _page(-1),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => _page(1),
      const SingleActivator(LogicalKeyboardKey.pageUp): () => _page(-1),
      const SingleActivator(LogicalKeyboardKey.pageDown): () => _page(1),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
      const SingleActivator(LogicalKeyboardKey.equal): () => _zoom(1.5),
      const SingleActivator(LogicalKeyboardKey.equal, shift: true): () =>
          _zoom(1.5),
      const SingleActivator(LogicalKeyboardKey.minus): () => _zoom(1 / 1.5),
      const SingleActivator(LogicalKeyboardKey.digit0): _reset,
    },
    // Always the dark scheme: light-page colours vanish on black.
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: Brightness.dark,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Theme(
        data: AppTheme.dark,
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: widget.images.isEmpty
                ? Stack(
                    children: [
                      const Positioned.fill(
                        child: ColoredBox(color: Colors.black),
                      ),
                      const Center(
                        child: Text(
                          '没有图片',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                      _topBar(context, wide: false),
                    ],
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      _viewport = constraints.biggest;
                      final wide = constraints.maxWidth >= AppTokens.medium;
                      return Stack(
                        children: [
                          Positioned.fill(child: _stage(context)),
                          _topBar(context, wide: wide),
                          if (widget.images.length > 1)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: _overlay(_thumbStrip(context)),
                            ),
                          if (wide && widget.images.length > 1) ...[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _overlay(
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: AppGlassButton.icon(
                                    tooltip: '上一张',
                                    icon: const Icon(AppIcons.previous),
                                    onPressed: _index == 0
                                        ? null
                                        : () => _page(-1),
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: _overlay(
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: AppGlassButton.icon(
                                    tooltip: '下一张',
                                    icon: const Icon(AppIcons.next),
                                    onPressed:
                                        _index == widget.images.length - 1
                                        ? null
                                        : () => _page(1),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
          ),
        ),
      ),
    ),
  );

  /// The pictures on their black, both following a pull. The route under an
  /// opaque one is not painted, so the black then stays.
  Widget _stage(BuildContext context) {
    final clears = !(ModalRoute.of(context)?.opaque ?? true);
    return ValueListenableBuilder<Offset>(
      valueListenable: _pull,
      builder: (context, pull, child) {
        final progress = (pull.dy / math.max(1, _viewport.height)).clamp(
          0.0,
          1.0,
        );
        final scale = 1 - progress * .4;
        final shift =
            pull + (_hold - _viewport.center(Offset.zero)) * (1 - scale);
        return ColoredBox(
          color: Colors.black.withValues(
            alpha: clears ? (1 - progress * 1.8).clamp(0.0, 1.0) : 1,
          ),
          child: Transform(
            transform: Matrix4.identity()
              ..translateByDouble(shift.dx, shift.dy, 0, 1)
              ..scaleByDouble(scale, scale, 1, 1),
            alignment: Alignment.center,
            child: child,
          ),
        );
      },
      child: RawGestureDetector(
        excludeFromSemantics: true,
        gestures: {
          _PullRecognizer:
              GestureRecognizerFactoryWithHandlers<_PullRecognizer>(
                () => _PullRecognizer(debugOwner: this),
                (recognizer) => recognizer
                  ..canPull = (() => !_zoomed && !_reading)
                  ..onStart = _pullStart
                  ..onUpdate = _pullUpdate
                  ..onEnd = _pullEnd
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(
                    context,
                  ),
              ),
        },
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.images.length,
          physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
          onPageChanged: _onPage,
          itemBuilder: (context, index) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _chrome = !_chrome),
            onDoubleTapDown: _reading
                ? null
                : (details) => _doubleTapAt = details.localPosition,
            onDoubleTap: _reading ? null : _doubleTap,
            child: _reading
                ? SingleChildScrollView(
                    key: PageStorageKey('artwork-reading-$index'),
                    child: _image(index, fitWidth: true),
                  )
                : InteractiveViewer(
                    key: ValueKey('artwork-zoom-$index'),
                    transformationController: _transforms[index],
                    minScale: 1,
                    maxScale: 6,
                    trackpadScrollCausesScale: true,
                    child: Center(child: _image(index)),
                  ),
          ),
        ),
      ),
    );
  }

  /// Fades the controls with the chrome, and while the picture is pulled;
  /// hidden ones take no taps.
  Widget _overlay(Widget child) {
    final shown = _chrome && !_pulling;
    return IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: appMotion(context, AppTokens.controlMotion),
        curve: AppCurves.standard,
        child: child,
      ),
    );
  }

  Widget _topBar(BuildContext context, {required bool wide}) {
    final top = MediaQuery.paddingOf(context).top;
    final count = widget.images.length;
    final original = widget.onOpenOriginal;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: _overlay(
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x00000000)],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, top + 8, 12, 24),
            child: Row(
              spacing: 4,
              children: [
                AppGlassButton.icon(
                  tooltip: '关闭',
                  icon: const Icon(AppIcons.close),
                  onPressed: () => Navigator.maybePop(context),
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DecoratedBox(
                      decoration: const ShapeDecoration(
                        color: Color(0x66000000),
                        shape: StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          count == 0 ? '图片' : '${_index + 1} / $count',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontFeatures: AppTheme.tabular,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (count > 0) ...[
                  if (wide) ...[
                    AppGlassButton.icon(
                      tooltip: '缩小',
                      icon: const Icon(AppIcons.zoomOut),
                      onPressed: _zoomed ? () => _zoom(1 / 1.5) : null,
                    ),
                    AppGlassButton.icon(
                      tooltip: '放大',
                      icon: const Icon(AppIcons.zoomIn),
                      onPressed: () => _zoom(1.5),
                    ),
                  ],
                  if (_zoomed)
                    AppGlassButton.icon(
                      tooltip: '重置缩放',
                      icon: const Icon(AppIcons.resetZoom),
                      onPressed: _reset,
                    ),
                  AppGlassButton.icon(
                    tooltip: _reading ? '适应屏幕' : '长图阅读',
                    icon: Icon(
                      _reading ? AppIcons.fitPage : AppIcons.longStrip,
                    ),
                    onPressed: () {
                      _reset();
                      setState(() => _reading = !_reading);
                    },
                  ),
                  if (original != null)
                    AppGlassButton.icon(
                      tooltip: '在浏览器打开原图',
                      icon: const Icon(AppIcons.openOriginal),
                      onPressed: () => original(widget.images[_index]),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The set as small squares, the current one outlined.
  Widget _thumbStrip(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    const side = 52.0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0x99000000), Color(0x00000000)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: 24, bottom: bottom + 12),
        child: SizedBox(
          height: side + 4,
          child: Center(
            child: ListView.separated(
              shrinkWrap: true,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: widget.images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final selected = index == _index;
                return Semantics(
                  key: _thumbs[index],
                  button: true,
                  selected: selected,
                  label: '第 ${index + 1} 张',
                  child: GestureDetector(
                    onTap: () => _show(index),
                    child: AnimatedOpacity(
                      opacity: selected ? 1 : .55,
                      duration: appMotion(context, AppTokens.pressMotion),
                      child: Container(
                        width: side + 4,
                        height: side + 4,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            AppTokens.smallRadius,
                          ),
                          border: Border.all(
                            color: selected ? Colors.white : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppTokens.nestedThumbRadius,
                          ),
                          child: Image(
                            image: MediaImagePolicy.preview(
                              widget.images[index],
                              logicalWidth: side,
                              logicalHeight: side,
                              devicePixelRatio: MediaQuery.devicePixelRatioOf(
                                context,
                              ),
                            ),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const ColoredBox(color: Colors.white12),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // The original, decoded to the viewport width and a total-pixel budget, so
  // a very long image cannot allocate an unbounded texture.
  Widget _image(int index, {bool fitWidth = false}) {
    final original = MediaImagePolicy.original(
      widget.images[index],
      viewportWidth: _viewport.width,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
    final ratio = index == _previewIndex ? _previewRatio : null;
    return ArtworkHero(
      tag: widget.heroTagOf?.call(index),
      // The neighbour a swipe brings in is not the picture being closed.
      enabled: index == _index,
      imageFor: (_) => original,
      child: Image(
        image: original,
        width: fitWidth ? _viewport.width : null,
        fit: fitWidth ? BoxFit.fitWidth : BoxFit.contain,
        errorBuilder: (_, _, _) => const Padding(
          padding: EdgeInsets.all(24),
          child: Text('图片加载失败', style: TextStyle(color: Colors.white70)),
        ),
        frameBuilder: (_, child, frame, synchronous) {
          if (synchronous || frame != null) return child;
          const loading = Center(
            child: AppLoading.inline(size: 28, color: Colors.white70),
          );
          if (ratio == null) return loading;
          // Already in the original's box, so loading changes only detail.
          return AspectRatio(
            aspectRatio: ratio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: widget.preview!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                loading,
              ],
            ),
          );
        },
      ),
    );
  }
}
