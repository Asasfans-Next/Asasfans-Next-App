import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../preferences/application/preferences_controller.dart';
import '../../preferences/domain/app_preferences.dart';
import '../domain/music_track.dart';
import '../application/music_float_lyrics_window.dart';
import '../application/music_lyric_cursor.dart';
import '../application/music_providers.dart';

class MusicFloatLyrics extends ConsumerStatefulWidget {
  const MusicFloatLyrics({
    super.key,
    required this.sidebar,
    required this.docked,
  });
  final double sidebar;
  final bool docked;

  @override
  ConsumerState<MusicFloatLyrics> createState() => _MusicFloatLyricsState();
}

class _MusicFloatLyricsState extends ConsumerState<MusicFloatLyrics> {
  Offset? _drag;
  bool _tools = false;
  Timer? _hide;
  void _reveal() {
    if (!_tools) setState(() => _tools = true);
    _hide?.cancel();
    _hide = Timer(
      const Duration(seconds: 3),
      () => setState(() => _tools = false),
    );
  }

  final _focus = FocusNode();

  @override
  void dispose() {
    _hide?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save(MusicFloatLyricSettings settings) async {
    final saved = await ref
        .read(preferencesControllerProvider.notifier)
        .setMusicFloatLyrics(settings);
    if (!saved && mounted) showAppToast(context, '歌词设置没有保存');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(musicFloatSettingsProvider);
    if (!settings.shown ||
        ref.watch(musicFloatWindowProvider).value ||
        ModalRoute.isCurrentOf(context) == false) {
      return const SizedBox.shrink();
    }
    final track = ref.watch(musicAudioHandlerProvider.select((h) => h.current));
    if (track == null) return const SizedBox.shrink();
    final cursor = ref.watch(musicLyricCursorProvider);
    final current = cursor.current;
    final secondary = settings.next ? cursor.next?.text : null;
    final dual = settings.next && (current != null || secondary != null);
    final top = cursor.index.isEven;
    final text = Theme.of(context).textTheme;
    final size = settings.size;
    final main =
        [
          text.titleMedium,
          text.titleLarge,
          text.headlineSmall,
          text.headlineMedium,
        ][size]!.copyWith(
          height: 1.35,
          color: Colors.white,
          fontWeight: FontWeight.w700,
          shadows: const [
            Shadow(blurRadius: 3, color: Colors.black, offset: Offset(0, 1)),
          ],
        );
    final ink = musicFloatColors[settings.color].$2;
    final active = _SungLine(
      progress: cursor.sweep,
      line: current,
      title: track.title,
      style: main,
      ink: ink,
      align: !dual
          ? TextAlign.center
          : top
          ? TextAlign.left
          : TextAlign.right,
    );
    final other = Text(
      secondary ?? ' ',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: top ? TextAlign.right : TextAlign.left,
      style: main.copyWith(color: Colors.white.withValues(alpha: .78)),
    );
    Widget button(String label, IconData icon, MusicFloatLyricSettings value) =>
        AppButton.icon(
          tooltip: label,
          icon: Icon(icon, color: Colors.white),
          onPressed: () => _save(value),
        );
    final bar = DecoratedBox(
      decoration: ShapeDecoration(
        shape: AppShape.card,
        color: Theme.of(
          context,
        ).colorScheme.scrim.withValues(alpha: settings.opacity),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (dual && !top) Flexible(child: other),
            Flexible(child: active),
            if (dual && top) Flexible(child: other),
          ],
        ),
      ),
    );
    final controls = DecoratedBox(
      decoration: const ShapeDecoration(
        shape: AppShape.pill,
        color: Colors.black87,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            '字号调小',
            AppIcons.zoomOut,
            settings.copyWith(size: math.max(0, size - 1)),
          ),
          button(
            '字号调大',
            AppIcons.add,
            settings.copyWith(size: math.min(3, size + 1)),
          ),
          button(
            '歌词颜色',
            AppIcons.material,
            settings.copyWith(
              color: (settings.color + 1) % musicFloatColors.length,
            ),
          ),
          button(
            '锁定悬浮歌词',
            AppIcons.restricted,
            settings.copyWith(locked: true),
          ),
          button('关闭悬浮歌词', AppIcons.close, settings.copyWith(shown: false)),
        ],
      ),
    );

    final padding = MediaQuery.paddingOf(context);
    return ValueListenableBuilder(
      valueListenable: AppTokens.bottomChromeObstruction,
      builder: (context, bottom, _) => LayoutBuilder(
        builder: (context, constraints) {
          final window = constraints.biggest;
          final left = 12 + (widget.docked ? widget.sidebar : padding.left);
          final top = padding.top + 12;
          final right = window.width - padding.right - 12;
          final foot = window.height - math.max(bottom, padding.bottom) - 12;
          if (foot <= top) return const SizedBox.shrink();
          final width = math.min(620.0, right - left);
          final height = math.min(
            foot - top,
            20.0 +
                math.max(
                  40.0,
                  MediaQuery.textScalerOf(context).scale(main.fontSize!) *
                      1.45 *
                      (dual ? 2 : 1),
                ),
          );
          Offset clamp(Offset p) => Offset(
            p.dx.clamp(left + width / 2, right - width / 2),
            p.dy.clamp(
              top + height / 2,
              math.max(top + height / 2, foot - height / 2),
            ),
          );
          final center = clamp(
            _drag ??
                Offset(
                  settings.x == null
                      ? (window.width + widget.sidebar) / 2
                      : settings.x! * window.width,
                  (settings.y ?? 1) * window.height,
                ),
          );
          Future<void> commit(Offset p) async {
            final point = clamp(p);
            setState(() => _drag = point);
            await _save(
              settings.copyWith(
                position: (point.dx / window.width, point.dy / window.height),
              ),
            );
            if (mounted && identical(_drag, point)) {
              setState(() => _drag = null);
            }
          }

          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: center,
                  width: width,
                  height: height,
                ),
                child: IgnorePointer(
                  ignoring: settings.locked,
                  child: CallbackShortcuts(
                    bindings: {
                      if (!settings.locked)
                        for (final entry in {
                          LogicalKeyboardKey.arrowLeft: Offset(-.02, 0),
                          LogicalKeyboardKey.arrowRight: Offset(.02, 0),
                          LogicalKeyboardKey.arrowUp: Offset(0, -.02),
                          LogicalKeyboardKey.arrowDown: Offset(0, .02),
                        }.entries)
                          SingleActivator(entry.key): () => commit(
                            center +
                                entry.value.scale(window.width, window.height),
                          ),
                    },
                    child: Focus(
                      focusNode: _focus,
                      canRequestFocus: !settings.locked,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        onEnter: (_) => _reveal(),
                        onHover: (_) => _reveal(),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _focus.requestFocus();
                            _reveal();
                          },
                          onPanStart: (_) => _focus.requestFocus(),
                          onPanUpdate: (event) => setState(
                            () =>
                                _drag = clamp((_drag ?? center) + event.delta),
                          ),
                          onPanEnd: (_) => commit(_drag ?? center),
                          onPanCancel: () => setState(() => _drag = null),
                          child: foot - center.dy <= height / 2 + 1
                              ? AppToastKeepout(child: bar)
                              : bar,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!settings.locked && _tools)
                Positioned(
                  left: center.dx - width / 2,
                  width: width,
                  top: center.dy - height / 2 >= top + 52
                      ? center.dy - height / 2 - 50
                      : center.dy + height / 2 + 2,
                  child: Center(
                    child: MouseRegion(
                      onHover: (_) => _reveal(),
                      child: controls,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SungLine extends StatelessWidget {
  const _SungLine({
    required this.progress,
    required this.line,
    required this.title,
    required this.style,
    required this.ink,
    required this.align,
  });
  final ValueListenable<LyricSweep?> progress;
  final MusicLyricLine? line;
  final String title;
  final TextStyle style;
  final Color ink;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final text = line?.text ?? title;
    if (progress.value == null) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: style.copyWith(color: ink),
      );
    }
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      container: true,
      label: text,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, scaler.scale(style.fontSize!) * 1.4),
          painter: _SungPainter(text, style, ink, align, scaler, progress),
        ),
      ),
    );
  }
}

class _SungPainter extends CustomPainter {
  _SungPainter(
    this.text,
    this.style,
    this.ink,
    this.align,
    this.scaler,
    this.progress,
  ) : super(repaint: progress);
  final String text;
  final TextStyle style;
  final Color ink;
  final TextAlign align;
  final TextScaler scaler;
  final ValueListenable<LyricSweep?> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final sweep = progress.value;
    if (sweep == null) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          color: ink == Colors.white ? Colors.white60 : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    double edge(int index) => index == text.length
        ? painter.width
        : painter.getOffsetForCaret(TextPosition(offset: index), Rect.zero).dx;
    final start = edge(sweep.from);
    final point = start + (edge(sweep.to) - start) * sweep.fraction;
    final free = size.width - painter.width;
    final x = free < 0
        ? -(point - size.width * .55).clamp(0.0, -free)
        : align == TextAlign.left
        ? 0.0
        : align == TextAlign.right
        ? free
        : free / 2;
    final origin = Offset(x, (size.height - painter.height) / 2);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    painter.paint(canvas, origin);
    canvas.clipRect(Rect.fromLTWH(x, 0, point, size.height));
    painter.text = TextSpan(
      text: text,
      style: style.copyWith(color: ink, shadows: const []),
    );
    painter.layout();
    painter.paint(canvas, origin);
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_SungPainter old) =>
      text != old.text ||
      ink != old.ink ||
      align != old.align ||
      style != old.style ||
      scaler != old.scaler ||
      progress != old.progress;
}
