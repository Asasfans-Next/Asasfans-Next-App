import 'dart:async';

import 'package:asasfans_next/core/domain/content_identity.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/preferences/application/preferences_controller.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_fixture.dart';
import 'visual_harness.dart';

/// Songs saved on the device, as the downloads page lists them.
class _Saved extends MusicDownloadStore {
  _Saved() : super(Dio(), () => throw StateError('no files'));
  @override
  Future<List<MusicDownload>> list() async => [
    for (final (index, track) in fixtureSongs.indexed)
      MusicDownload(
        track: track,
        path: '/${track.id}.mp3',
        gain: 0,
        bytes: 9 << 20,
        savedAt: DateTime.utc(2026, 9, 20, index),
      ),
  ];
}

/// U21: every page at the awkward sizes, large text included. A layout
/// error fails the test; with capture on, the 2.0 renders are kept for
/// review. Not a golden suite: the point is to find breakage.
void main() {
  setUpAll(Visual.setUp);

  const pages = {
    'today': '/today',
    'videos': '/content/videos',
    'fanart': '/content/fanart',
    'dynamics': '/content/dynamics',
    'novels': '/content/novels',
    'calendar': '/calendar',
    'music': '/music',
    'recent': '/music/recent',
    'search': '/search',
    'mine': '/mine',
    'settings': '/mine/settings',
    'updates': '/mine/updates',
    'rules': '/mine/rules',
  };
  const widths = {
    '320': Size(320, 640),
    '600': Size(600, 900),
    '840': Size(840, 1000),
  };

  for (final page in pages.entries) {
    for (final width in widths.entries) {
      for (final scale in [1.3, 2.0]) {
        final view = VisualView(
          'stress-${width.key}',
          width.value,
          pixelRatio: 1,
        ).scaled(scale);
        testVisual('${page.key} ${view.name}', (tester) async {
          await pumpVisualApp(tester, view: view, location: page.value);
          expect(tester.takeException(), isNull);
          if (scale == 2.0) await shoot(tester, page.key, view);
        });
      }
    }
  }

  // The pages that list what was kept, read or saved, with some of it.
  const filled = {
    'mine-filled': '/mine',
    'history-filled': '/mine/history',
    'later-filled': '/mine/later',
    'settings-filled': '/mine/settings',
    'downloads-filled': '/music/downloads',
    'favorites-filled': '/music/favorites',
  };
  for (final page in filled.entries) {
    for (final (name, size, scale) in const [
      ('stress-320', Size(320, 640), 1.3),
      ('stress-320', Size(320, 640), 2.0),
      ('stress-600', Size(600, 900), 2.0),
    ]) {
      final view = VisualView(name, size, pixelRatio: 1).scaled(scale);
      testVisual('${page.key} ${view.name}', (tester) async {
        final container = await pumpVisualApp(
          tester,
          view: view,
          overrides: [
            ...visualOverrides(),
            musicDownloadsProvider.overrideWith(
              (ref) =>
                  MusicDownloads(_Saved(), MusicStreamRepository(Dio()))
                    ..load(),
            ),
          ],
        );
        await tester.runAsync(() async {
          final library = container.read(libraryRepositoryProvider);
          for (var i = 0; i < 4; i++) {
            final work = ContentSnapshot(
              identity: ContentIdentity(
                source: ContentSource.bilibiliDynamic,
                value: '$i',
              ),
              title: '一张标题很长很长很长的手书作品 $i',
              body: '',
              authorName: '名字也不短的画师 $i',
              authorId: '$i',
            );
            await library.setCollected(work, 'default', true);
            await library.setLater(work, true);
            await library.recordHistory(work, HistoryAction.detail);
          }
          for (final track in fixtureSongs) {
            await library.setMusicFavorite(track, true);
          }
          await library.setLaterDone(
            const ContentIdentity(
              source: ContentSource.bilibiliDynamic,
              value: '0',
            ),
            true,
          );
        });
        unawaited(
          container
              .read(preferencesControllerProvider.notifier)
              .setHomeOrder(AppPreferences.defaultHomeOrder.reversed.toList()),
        );
        visualRouter(tester).go(page.value);
        await settleVisual(tester);
        if (page.key == 'later-filled') {
          await tester.tap(find.text('全部'));
          await settleVisual(tester);
        }
        if (page.key == 'settings-filled') {
          await tester.scrollUntilVisible(
            find.text('恢复默认顺序'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await settleVisual(tester);
        }
        if (page.key == 'favorites-filled') {
          // Every kept song is saved already.
          expect(find.byTooltip('已全部下载'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        if (scale == 2.0) await shoot(tester, page.key, view);
      });
    }
  }

  testVisual('tools sheet at 320 and double text', (tester) async {
    const view = VisualView('stress-320', Size(320, 640), pixelRatio: 1);
    await pumpVisualApp(tester, view: view.scaled(2));
    await tester.tap(find.byIcon(AppIcons.tools));
    await settleVisual(tester);
    expect(tester.takeException(), isNull);
    await shoot(tester, 'tools', view.scaled(2));
  });
}
