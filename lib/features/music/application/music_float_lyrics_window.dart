import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../preferences/application/preferences_controller.dart';
import '../domain/music_track.dart';
import 'music_browse.dart';
import 'music_lyric_cursor.dart';
import 'music_providers.dart';

final musicFloatSettingsProvider = preferencesControllerProvider.select(
  (state) => state.values.musicFloatLyrics,
);

const _channel = MethodChannel('asasfans.next/float_lyrics');

/// The desktop window's colours for the current line, by
/// [MusicFloatLyricSettings.color].
const musicFloatColors = [
  ('粉', Color(0xFFFF6FAE)),
  ('蓝', Color(0xFF5BC8FF)),
  ('绿', Color(0xFF5EE0A0)),
  ('黄', Color(0xFFFFD45C)),
  ('白', Color(0xFFFFFFFF)),
];

/// Whether this platform has a lyrics window over other apps.
bool get musicFloatWindowAvailable =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows;

/// Whether the in-app lyrics bar is offered: macOS and Windows show the
/// window over other apps instead.
bool get musicFloatBarAvailable =>
    defaultTargetPlatform != TargetPlatform.macOS &&
    defaultTargetPlatform != TargetPlatform.windows;

/// Moves the window over other apps back to its first place.
Future<void> resetMusicFloatWindow() async {
  try {
    await _channel.invokeMethod<void>('resetPosition');
  } on MissingPluginException {
    // No window on this platform.
  } on PlatformException {
    // The window keeps its place.
  }
}

/// Drives the window independently of frame scheduling while the app is
/// backgrounded. The shell uses the acknowledged visibility for its own bar.
final musicFloatWindowProvider =
    ChangeNotifierProvider.autoDispose<ValueNotifier<bool>>((ref) {
      final visible = ValueNotifier(false);
      final handler = ref.watch(musicAudioHandlerProvider.notifier);
      ProviderSubscription<MusicLyricCursor>? lyrics;
      ProviderSubscription<Object?>? loaded;
      var permitted = false;
      var disposed = false;
      var check = 0;
      var showing = false;
      MusicLyricCursor? playingCursor;
      MusicLyricLine? activeLine;
      Map<String, Object> sweepFields(LyricSweep? sweep) => {
        if (sweep != null) ...{
          'from': sweep.from,
          'to': sweep.to,
          'fraction': sweep.fraction,
        },
      };

      // The native view keeps its text and geometry. Only send the moving
      // edge of the current word. A seek while paused must move it too.
      void paintProgress() {
        if (disposed ||
            !showing ||
            !permitted ||
            playingCursor?.current != activeLine) {
          return;
        }
        final sweep = playingCursor?.sweep.value;
        if (sweep == null) return;
        unawaited(_channel.invokeMethod<void>('progress', sweepFields(sweep)));
      }

      // Without the permission the switch shows off, as the return entry's
      // does, so a refusal or a revoked permission is not left looking on.
      Future<void> turnOff() async {
        if (disposed) return;
        final settings = ref.read(musicFloatSettingsProvider);
        if (!settings.overApps) return;
        await ref
            .read(preferencesControllerProvider.notifier)
            .setMusicFloatLyrics(settings.copyWith(overApps: false));
      }

      Future<void> update() async {
        playingCursor?.sweep.removeListener(paintProgress);
        playingCursor = null;
        activeLine = null;
        final settings = ref.read(musicFloatSettingsProvider);
        final track = handler.current;
        final stopped =
            handler.playbackState.value.processingState ==
            AudioProcessingState.idle;
        try {
          if (!permitted || !settings.overApps || track == null || stopped) {
            if (showing) {
              showing = false;
              await _channel.invokeMethod<void>('hide');
              if (!disposed) visible.value = false;
            }
            return;
          }
          final cursor = ref.read(musicLyricCursorProvider);
          final current = cursor.current;
          showing = true;
          activeLine = current;
          playingCursor = cursor;
          cursor.sweep.addListener(paintProgress);
          // Two rows take turns, as in desktop music players: even lines sit
          // in the top row and odd ones in the bottom row.
          await _channel.invokeMethod<void>('show', {
            ...sweepFields(cursor.sweep.value),
            'line':
                current?.text ??
                [
                  track.title,
                  if (track.singers.isNotEmpty) track.singers,
                ].join(' - '),
            'next': settings.next ? cursor.next?.text : null,
            'first': settings.next && (current != null || cursor.next != null)
                ? cursor.index.isEven
                : null,
            'rows': settings.next ? 2 : 1,
            'color': musicFloatColors[settings.color].$2.toARGB32(),
            'playing': handler.playing,
            'locked': settings.locked,
            'size': settings.size,
          });
          if (!disposed && showing) visible.value = true;
        } on MissingPluginException {
          permitted = false;
          showing = false;
          if (!disposed) visible.value = false;
        } on PlatformException {
          // The window could not be shown (no permission, or the system
          // refused it): drop it and show the switch off.
          permitted = false;
          showing = false;
          if (!disposed) visible.value = false;
          await turnOff();
        }
      }

      /// [ask] is true only right after the user turns the window on: the
      /// permission screen opens then, never by itself at start or resume.
      Future<void> connect({bool ask = false}) async {
        final id = ++check;
        final enabled = ref.read(musicFloatSettingsProvider).overApps;
        var allowed = false;
        var refused = false;
        try {
          if (enabled &&
              await _channel.invokeMethod<bool>('available') == true) {
            allowed = await _channel.invokeMethod<bool>('permitted') == true;
            if (check != id) return;
            if (!allowed && ask) {
              await _channel.invokeMethod<void>('requestPermission');
            } else if (!allowed) {
              // Back from the permission screen without it, or it was
              // taken away since.
              refused = true;
            }
          }
        } on MissingPluginException {
          allowed = false;
        } on PlatformException {
          allowed = false;
          refused = true;
        }
        if (check != id) return;
        permitted = allowed;
        if (refused) await turnOff();
        if (allowed) {
          lyrics ??= ref.listen(
            musicLyricCursorProvider,
            (_, _) => unawaited(update()),
          );
          // In the background there may be no frame to rebuild the cursor
          // when the new track's lyrics finish loading.
          loaded ??= ref.listen(musicLyricsProvider, (_, _) {
            scheduleMicrotask(() {
              if (permitted && !disposed) ref.read(musicLyricCursorProvider);
            });
          });
        } else {
          loaded?.close();
          loaded = null;
          lyrics?.close();
          lyrics = null;
        }
        await update();
      }

      _channel.setMethodCallHandler((call) async {
        if (call.method != 'action') throw MissingPluginException();
        final settings = ref.read(musicFloatSettingsProvider);
        switch (call.arguments) {
          case 'previous':
            await handler.skipToPrevious();
          case 'toggle':
            await (handler.playing ? handler.pause() : handler.play());
          case 'next':
            await handler.skipToNext();
          default:
            final value = switch (call.arguments) {
              'smaller' => settings.copyWith(
                size: (settings.size - 1).clamp(0, 3),
              ),
              'larger' => settings.copyWith(
                size: (settings.size + 1).clamp(0, 3),
              ),
              'color' => settings.copyWith(
                color: (settings.color + 1) % musicFloatColors.length,
              ),
              'lock' => settings.copyWith(locked: true),
              'unlock' => settings.copyWith(locked: false),
              'close' => settings.copyWith(overApps: false),
              _ => throw MissingPluginException(),
            };
            final saved = await ref
                .read(preferencesControllerProvider.notifier)
                .setMusicFloatLyrics(value);
            if (!saved) {
              throw PlatformException(code: 'settings', message: '歌词设置没有保存');
            }
        }
      });

      ref.listen(musicFloatSettingsProvider, (old, settings) {
        if (old?.overApps != settings.overApps) {
          unawaited(connect(ask: old != null && settings.overApps));
        } else if (permitted) {
          unawaited(update());
        }
      }, fireImmediately: true);
      // A stop can leave the paused song selected in the queue.
      final playback = handler.playbackState
          .map(
            (state) => (
              state.playing,
              state.processingState,
              handler.current,
              handler.lyricsTiming,
            ),
          )
          .distinct()
          .listen((_) {
            if (permitted) unawaited(update());
          });
      final lifecycle = AppLifecycleListener(
        // Back from the permission screen, or from settings that took it.
        onResume: () => unawaited(connect()),
      );
      ref.onDispose(() {
        disposed = true;
        playingCursor?.sweep.removeListener(paintProgress);
        check++;
        lifecycle.dispose();
        unawaited(playback.cancel());
        _channel.setMethodCallHandler(null);
        if (showing) unawaited(_channel.invokeMethod<void>('hide'));
      });
      return visible;
    });
