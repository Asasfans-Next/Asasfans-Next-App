import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../preferences/application/preferences_controller.dart';
import 'music_browse.dart';
import 'music_lyric_cursor.dart';
import 'music_providers.dart';

final musicFloatSettingsProvider = preferencesControllerProvider.select(
  (state) => state.values.musicFloatLyrics,
);

const _channel = MethodChannel('asasfans.next/float_lyrics');

/// Drives the window independently of frame scheduling while the app is
/// backgrounded. The shell uses the acknowledged visibility for its own bar.
final musicFloatWindowProvider =
    ChangeNotifierProvider.autoDispose<ValueNotifier<bool>>((ref) {
      final visible = ValueNotifier(false);
      final handler = ref.watch(musicAudioHandlerProvider.notifier);
      ProviderSubscription<MusicLyricCursor>? lyrics;
      ProviderSubscription<Object?>? loaded;
      var permitted = false;
      var requested = false;
      var disposed = false;
      var check = 0;
      var showing = false;

      Future<void> update() async {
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
          showing = true;
          await _channel.invokeMethod<void>('show', {
            'line':
                cursor.current?.text ??
                [
                  track.title,
                  if (track.singers.isNotEmpty) track.singers,
                ].join(' - '),
            'next': settings.next ? cursor.next?.text : null,
            'playing': handler.playing,
            'locked': settings.locked,
            'size': settings.size,
            'opacity': settings.opacity,
          });
          if (!disposed && showing) visible.value = true;
        } on MissingPluginException {
          permitted = false;
          if (!disposed) visible.value = false;
        } on PlatformException catch (error) {
          if (error.code != 'permission') rethrow;
          permitted = false;
          if (!disposed) visible.value = false;
        }
      }

      Future<void> connect() async {
        final id = ++check;
        final enabled = ref.read(musicFloatSettingsProvider).overApps;
        if (!enabled) requested = false;
        var allowed = false;
        try {
          if (enabled &&
              await _channel.invokeMethod<bool>('available') == true) {
            allowed = await _channel.invokeMethod<bool>('permitted') == true;
            if (check != id) return;
            if (!allowed && !requested) {
              requested = true;
              await _channel.invokeMethod<void>('requestPermission');
            }
          }
        } on MissingPluginException {
          allowed = false;
        }
        if (check != id) return;
        permitted = allowed;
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
              'lock' => settings.copyWith(locked: true),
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
          unawaited(connect());
        } else if (permitted) {
          unawaited(update());
        }
      }, fireImmediately: true);
      // A stop can leave the paused song selected in the queue.
      final playback = handler.playbackState
          .map(
            (state) => (
              state.playing,
              state.processingState == AudioProcessingState.idle,
              handler.current,
              handler.lyricsTiming,
            ),
          )
          .distinct()
          .listen((_) {
            if (permitted) unawaited(update());
          });
      final lifecycle = AppLifecycleListener(
        onResume: () => unawaited(connect()),
      );
      ref.onDispose(() {
        disposed = true;
        check++;
        lifecycle.dispose();
        unawaited(playback.cancel());
        _channel.setMethodCallHandler(null);
        if (showing) unawaited(_channel.invokeMethod<void>('hide'));
      });
      return visible;
    });
