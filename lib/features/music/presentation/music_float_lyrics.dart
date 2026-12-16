import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../preferences/application/preferences_controller.dart';
import '../../preferences/domain/app_preferences.dart';
import '../application/music_browse.dart';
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
  final _focus = FocusNode();

  @override
  void dispose() {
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
    final lyrics = ref.watch(musicLyricsProvider);
    final secondary = switch (lyrics) {
      AsyncLoading() => '正在加载歌词',
      AsyncError() => '歌词没有加载出来',
      _ when cursor.synced => settings.next ? cursor.next?.text : null,
      _ when cursor.lyrics?.lines.isNotEmpty == true => '这段演唱提供文本歌词',
      _ => '这首歌还没有收录歌词',
    };
    final text = Theme.of(context).textTheme;
    final main = [
      text.titleMedium,
      text.titleLarge,
      text.headlineMedium,
      text.headlineSmall,
    ][settings.size]!;
    const shadow = [
      Shadow(blurRadius: 5, color: Colors.black),
      Shadow(blurRadius: 2, color: Colors.black),
    ];
    Widget words(String value, TextStyle style, Color color) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(
        color: color,
        shadows: shadow,
        fontWeight: FontWeight.w700,
      ),
    );
    Widget button(String label, IconData icon, MusicFloatLyricSettings value) =>
        AppButton.icon(
          tooltip: label,
          icon: Icon(icon, color: Colors.white),
          onPressed: () => _save(value),
        );
    final size = settings.size;
    final bar = DecoratedBox(
      decoration: ShapeDecoration(
        shape: AppShape.card,
        color: Colors.black.withValues(alpha: settings.opacity),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    flex: size > 1 ? 2 : 1,
                    child: words(
                      cursor.current?.text ?? track.title,
                      main,
                      Colors.white,
                    ),
                  ),
                  if (secondary != null)
                    Flexible(
                      child: words(
                        secondary,
                        text.bodyMedium!,
                        Colors.white.withValues(alpha: .84),
                      ),
                    ),
                ],
              ),
            ),
            if (!settings.locked)
              DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: AppShape.pill,
                  color: Colors.black54,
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
                      '锁定悬浮歌词',
                      AppIcons.restricted,
                      settings.copyWith(locked: true),
                    ),
                    button(
                      '关闭悬浮歌词',
                      AppIcons.close,
                      settings.copyWith(shown: false),
                    ),
                  ],
                ),
              ),
          ],
        ),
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
                  48.0,
                  MediaQuery.textScalerOf(context).scale(
                    secondary == null
                        ? main.fontSize! * 1.4
                        : (size > 1 ? 72 : 54),
                  ),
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
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _focus.requestFocus,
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
            ],
          );
        },
      ),
    );
  }
}
