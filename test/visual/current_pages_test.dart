import 'dart:async';

import 'package:asasfans_next/features/calendar/application/calendar_providers.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/content/presentation/fanart_card.dart';
import 'package:asasfans_next/features/content/presentation/fanart_detail_page.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/application/music_recent.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/data/music_queue_store.dart';
import 'package:asasfans_next/features/music/data/music_recent_store.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/novels/presentation/novel_reader_page.dart';
import 'package:asasfans_next/features/search/application/search_providers.dart';
import 'package:asasfans_next/features/tools/presentation/tools_sheet.dart';
import 'package:asasfans_next/shared/widgets/media_card_surface.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual_fixture.dart';
import 'visual_harness.dart';

class _FixtureDownloadStore extends MusicDownloadStore {
  _FixtureDownloadStore([this._items = const []])
    : super(Dio(), () => throw StateError('no folder'));

  final List<MusicDownload> _items;

  @override
  Future<List<MusicDownload>> list() async => _items;

  @override
  Future<void> delete(MusicDownload download) async {}
}

class _FixtureRecentStore extends MusicRecentStore {
  _FixtureRecentStore([this._plays = const []])
    : super(() => throw StateError('no file'));

  final List<MusicPlay> _plays;

  @override
  Future<List<MusicPlay>> read() async => _plays;

  @override
  Future<void> write(List<MusicPlay> plays) async {}
}

class _FixtureQueueStore extends MusicQueueStore {
  _FixtureQueueStore([this._saved]) : super(() => throw StateError('no file'));

  final ({List<MusicTrack> tracks, int index, Duration at})? _saved;

  @override
  Future<({List<MusicTrack> tracks, int index, Duration at})?> read() async =>
      _saved;

  @override
  Future<void> write(List<MusicTrack> tracks, int index, Duration at) async {}
}

List<Override> _musicOverrides({bool activeQueue = false}) {
  final downloads = [
    MusicDownload(
      track: fixtureSongs.first,
      path: '/fixture/${fixtureSongs.first.id}.mp3',
      gain: 0,
      bytes: 4 * 1024 * 1024,
      savedAt: DateTime.utc(2026, 9, 25, 8),
    ),
  ];
  final recentPlays = <MusicPlay>[
    (track: fixtureSongs[2], playedAt: DateTime.utc(2026, 9, 26, 3)),
    (track: fixtureSongs[0], playedAt: DateTime.utc(2026, 9, 25, 14)),
  ];
  final savedQueue = activeQueue
      ? (
          tracks: fixtureSongs.take(5).toList(),
          index: 2,
          at: const Duration(minutes: 1, seconds: 24),
        )
      : null;

  return visualOverrides(
    extra: [
      musicDownloadsProvider.overrideWith((ref) {
        final state = MusicDownloads(
          _FixtureDownloadStore(downloads),
          ref.watch(musicStreamRepositoryProvider),
        );
        unawaited(state.load());
        return state;
      }),
      musicRecentProvider.overrideWith((ref) {
        final state = MusicRecent(
          _FixtureRecentStore(recentPlays),
          now: () => fixtureNow,
        );
        unawaited(state.load());
        return state;
      }),
      musicQueueStoreProvider.overrideWithValue(_FixtureQueueStore(savedQueue)),
    ],
  );
}

Future<(String, String)> _seedMusicLibrary(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final library = container.read(libraryRepositoryProvider);
  late String autumnId;
  late String duetId;
  await tester.runAsync(() async {
    await library.setMusicFavorite(fixtureSongs[0], true);
    await library.setMusicFavorite(fixtureSongs[2], true);
    await library.setMusicFavorite(fixtureSongs[5], true);
    autumnId = await library.createMusicPlaylist(
      '秋日歌单',
      fixtureSongs.take(3).toList(),
    );
    duetId = await library.createMusicPlaylist('双人合唱', [
      fixtureSongs[2],
      fixtureSongs[7],
    ]);
  });
  container
    ..invalidate(musicFavoriteIdsProvider)
    ..invalidate(musicFavoritesProvider)
    ..invalidate(musicPlaylistsProvider);
  await settleVisual(tester, rounds: 4);
  return (autumnId, duetId);
}

/// The pages as they are, rendered from the real widgets with the fixture.
/// Run through tool/visual_capture.sh to write PNGs; plain `flutter test`
/// only checks that every scene builds without an exception.
void main() {
  setUpAll(Visual.setUp);

  const pages = {
    'today': '/today',
    'videos': '/content/videos',
    'fanart': '/content/fanart',
    'dynamics': '/content/dynamics',
    'novels': '/content/novels',
    'calendar': '/calendar',
    'mine': '/mine',
  };
  const views = [VisualView.phone, VisualView.wide];
  // Where the first real content item starts: the content-space budget.
  const firstItem = {
    'videos': 'VideoCard',
    'fanart': 'FanartCard',
    'dynamics': 'DynamicCard',
    'novels': '_NovelCard',
  };

  for (final page in pages.entries) {
    for (final view in [...views, VisualView.phone.dark]) {
      testVisual('${page.key} ${view.name}', (tester) async {
        await pumpVisualApp(tester, view: view, location: page.value);
        final item = firstItem[page.key];
        await shoot(
          tester,
          page.key,
          view,
          measurements: {
            if (item != null) 'first_item_top': firstTop(tester, item),
          },
        );
      });
    }
  }

  // The in-between widths where the layout changes: 600 (gutter), 840 (the
  // rail and Today's columns).
  for (final page in pages.entries) {
    for (final view in const [
      VisualView('600', Size(600, 960), pixelRatio: 1),
      VisualView.tablet,
    ]) {
      testVisual('${page.key} ${view.name}', (tester) async {
        await pumpVisualApp(tester, view: view, location: page.value);
        await shoot(tester, page.key, view);
      });
    }
  }

  for (final view in [VisualView.phone, VisualView.phone.dark]) {
    testVisual('fanart detail ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/content/fanart');
      await pushVisual(
        tester,
        MaterialPageRoute(
          builder: (_) => FanartDetailPage(item: fixtureFanart.first),
        ),
      );
      await shoot(tester, 'fanart-detail', view);
    });

    testVisual('novel reader ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/content/novels');
      await pushVisual(
        tester,
        MaterialPageRoute(
          builder: (_) => NovelReaderPage(item: fixtureNovels.first),
        ),
      );
      await shoot(tester, 'novel-reader', view);
    });
  }

  // Stress states: large text, the narrowest phone, failures and staleness.
  for (final (scenario, location) in [
    ('today', '/today'),
    ('fanart', '/content/fanart'),
    ('videos', '/content/videos'),
  ]) {
    for (final view in [VisualView.phone.scaled(2), VisualView.narrow]) {
      testVisual('$scenario ${view.name}', (tester) async {
        await pumpVisualApp(tester, view: view, location: location);
        await shoot(tester, scenario, view);
      });
    }
  }

  testVisual('fanart first-page failure', (tester) async {
    await pumpVisualApp(
      tester,
      view: VisualView.phone,
      location: '/content/fanart',
      overrides: visualOverrides(
        extra: [
          fanartRepositoryProvider.overrideWithValue(FixtureFanart(fail: true)),
        ],
      ),
    );
    await shoot(tester, 'fanart-failed', VisualView.phone);
  });

  testVisual('fanart no results', (tester) async {
    await pumpVisualApp(
      tester,
      view: VisualView.phone,
      location: '/content/fanart',
      overrides: visualOverrides(
        extra: [
          fanartRepositoryProvider.overrideWithValue(
            FixtureFanart(items: const []),
          ),
        ],
      ),
    );
    await shoot(tester, 'fanart-empty', VisualView.phone);
  });

  testVisual('today with a stale calendar and no fanart', (tester) async {
    await pumpVisualApp(
      tester,
      view: VisualView.phone,
      overrides: visualOverrides(
        extra: [
          calendarRepositoryProvider.overrideWithValue(
            FixtureCalendar(stale: true),
          ),
          fanartRepositoryProvider.overrideWithValue(
            FixtureFanart(items: const []),
          ),
        ],
      ),
    );
    await shoot(tester, 'today-stale', VisualView.phone);
  });

  testVisual('today with nothing scheduled', (tester) async {
    await pumpVisualApp(
      tester,
      view: VisualView.phone,
      overrides: visualOverrides(
        extra: [
          calendarRepositoryProvider.overrideWithValue(
            FixtureCalendar(list: const []),
          ),
        ],
      ),
    );
    await shoot(tester, 'today-no-events', VisualView.phone);
  });

  // --- Music, player, library, and search coverage ---

  // Music root page across breakpoints, brightness, and text scale.
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
    const VisualView('600', Size(600, 960), pixelRatio: 1),
    VisualView.tablet,
    VisualView.phone.scaled(2),
    VisualView.narrow,
  ]) {
    testVisual('music ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      await _seedMusicLibrary(tester, container);
      await shoot(tester, 'music', view);
    });
  }

  // Music full player page (phone light/dark + wide with inline queue).
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('music player ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(activeQueue: true),
      );
      await _seedMusicLibrary(tester, container);
      unawaited(visualRouter(tester).push('/music/player'));
      await settleVisual(tester);
      await shoot(tester, 'music-player', view);
    });
  }

  // Shell pages with mini-player / wide player bar / sidebar dock player active.
  for (final (scenario, location, targetViews) in [
    (
      'today-miniplayer',
      '/today',
      [VisualView.phone, VisualView.phone.dark, VisualView.wide],
    ),
    ('fanart-miniplayer', '/content/fanart', [VisualView.phone]),
    ('music-miniplayer', '/music', [VisualView.phone, VisualView.wide]),
    ('mine-miniplayer', '/mine', [VisualView.phone]),
  ]) {
    for (final view in targetViews) {
      testVisual('$scenario ${view.name}', (tester) async {
        final container = await pumpVisualApp(
          tester,
          view: view,
          location: location,
          overrides: _musicOverrides(activeQueue: true),
        );
        // Ensure the audio handler initializes and restores the fixture queue.
        container.read(musicAudioHandlerProvider);
        await settleVisual(tester, rounds: 4);
        await shoot(tester, scenario, view);
      });
    }
  }

  // Playlists list & Playlist detail page.
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('music playlists and detail ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      final (autumnId, _) = await _seedMusicLibrary(tester, container);

      visualRouter(tester).go('/music/playlists');
      await settleVisual(tester);
      await shoot(tester, 'music-playlists', view);

      visualRouter(tester).go('/music/playlists/$autumnId');
      await settleVisual(tester);
      await shoot(tester, 'music-playlist-detail', view);
    });
  }

  // Favorite songs page.
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('music favorites ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      await _seedMusicLibrary(tester, container);
      visualRouter(tester).go('/music/favorites');
      await settleVisual(tester);
      await shoot(tester, 'music-favorites', view);
    });
  }

  // Global Search page (recent history + active results).
  for (final view in [VisualView.phone, VisualView.wide]) {
    testVisual('search idle ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/search',
      );
      await tester.runAsync(() async {
        final recent = container.read(recentSearchesProvider.notifier);
        await recent.add('秋日团播');
        await recent.add('嘉然');
        await recent.add('晴天');
      });
      await settleVisual(tester, rounds: 4);
      await shoot(tester, 'search', view);
    });
  }

  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('search results ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/search');
      await tester.enterText(find.byType(TextField).first, '晴天');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settleVisual(tester);
      await shoot(tester, 'search-results', view);
    });
  }

  // Settings page.
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('settings ${view.name}', (tester) async {
      await pumpVisualApp(
        tester,
        view: view,
        location: '/mine/settings',
        overrides: _musicOverrides(),
      );
      await shoot(tester, 'settings', view);
    });
  }

  // Account page.
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('account ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/mine/account');
      await shoot(tester, 'account', view);
    });
  }

  // Open states: sheet (Tools sheet & Content actions sheet).
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('sheet tools open ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/today');
      unawaited(showToolsSheet(tester.element(find.byType(Scaffold).first)));
      await settleVisual(tester);
      await shoot(tester, 'sheet-tools', view);
      await Navigator.of(
        tester.element(find.byType(ToolsSheet)),
        rootNavigator: true,
      ).maybePop();
      await settleVisual(tester, rounds: 2);
    });
  }

  for (final view in [VisualView.phone, VisualView.phone.dark]) {
    testVisual('sheet content actions open ${view.name}', (tester) async {
      await pumpVisualApp(tester, view: view, location: '/content/fanart');
      await tester.tap(
        find
            .descendant(
              of: find.byType(FanartCard),
              matching: find.byType(MediaMoreButton),
            )
            .hitTestable()
            .first,
      );
      await settleVisual(tester);
      await shoot(tester, 'sheet-content-actions', view);
      Navigator.of(tester.element(find.text('稍后看')), rootNavigator: true).pop();
      await settleVisual(tester, rounds: 2);
    });
  }

  // Open state: confirm dialog (delete playlist confirmation).
  for (final view in [
    VisualView.phone,
    VisualView.phone.dark,
    VisualView.wide,
  ]) {
    testVisual('confirm dialog open ${view.name}', (tester) async {
      final container = await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      final (autumnId, _) = await _seedMusicLibrary(tester, container);
      visualRouter(tester).go('/music/playlists/$autumnId');
      await settleVisual(tester);
      await tester.tap(find.byTooltip('歌单操作'));
      await settleVisual(tester, rounds: 3);
      await tester.tap(find.text('删除歌单'));
      await settleVisual(tester, rounds: 3);
      await shoot(tester, 'dialog-confirm', view);
      if (find.text('取消').evaluate().isNotEmpty) {
        await tester.tap(find.text('取消'));
      } else {
        await tester.tapAt(const Offset(16, 16));
      }
      await settleVisual(tester, rounds: 2);
    });
  }

  // Open states: menu (year filter MenuAnchor & song action menu).
  for (final view in [VisualView.phone, VisualView.phone.dark]) {
    testVisual('menu music year open ${view.name}', (tester) async {
      await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      await tester.tap(find.text('全部年份'));
      await settleVisual(tester, rounds: 3);
      await shoot(tester, 'menu-music-year', view);
      await tester.tapAt(const Offset(8, 8));
      await settleVisual(tester, rounds: 2);
    });
  }

  for (final view in [VisualView.phone, VisualView.wide]) {
    testVisual('menu song actions open ${view.name}', (tester) async {
      await pumpVisualApp(
        tester,
        view: view,
        location: '/music',
        overrides: _musicOverrides(),
      );
      if (view == VisualView.wide) {
        await tester.tap(find.byTooltip('歌曲操作').first);
      } else {
        await tester.longPress(find.text(fixtureSongs.first.title).first);
      }
      await settleVisual(tester, rounds: 3);
      await shoot(tester, 'menu-song-actions', view);
      await tester.tapAt(const Offset(8, 8));
      await settleVisual(tester, rounds: 2);
    });
  }
}
