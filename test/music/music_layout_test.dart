import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_catalog_repository.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_favorites_page.dart';
import 'package:asasfans_next/features/music/presentation/music_page.dart';
import 'package:asasfans_next/features/music/presentation/music_player_page.dart';
import 'package:asasfans_next/features/music/presentation/music_recent_page.dart';
import 'package:asasfans_next/features/music/application/music_recent.dart';
import 'package:asasfans_next/features/music/data/music_recent_store.dart';
import 'package:asasfans_next/features/music/presentation/music_widgets.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/library_fixture.dart';
import '../helpers/preferences_fixture.dart';
import 'package:asasfans_next/features/preferences/application/preferences_controller.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';

final _track = MusicTrack(
  id: '123',
  date: DateTime(2026, 10, 15),
  title: '带着很长歌名的五人合唱歌回',
  members: const ['嘉然', '乃琳', '贝拉', '心宜', '思诺'],
  duration: const Duration(minutes: 5),
  status: 'Live',
);

/// Metadata only: never initializes AudioPlayer, AudioService or a network call.
class _QueueFixture extends MusicAudioHandler {
  _QueueFixture() : super(MusicStreamRepository(Dio()));
  List<MusicTrack> played = [];
  @override
  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool? shuffle,
  }) async {
    played = values;
    if (shuffle != null) {
      await setShuffleMode(
        shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
      );
    }
  }

  int plays = 0;
  @override
  Future<void> play() async => plays++;

  final skips = <String>[];
  @override
  Future<void> skipToNext() async => skips.add('next');
  @override
  Future<void> skipToPrevious() async => skips.add('previous');

  @override
  MusicTrack get current => _track;
  @override
  List<MusicTrack> get tracks => [_track];
  @override
  int get index => 0;

  @override
  List<int> get playOrder => [0];
}

/// Saves in memory, at once.
class _MemoryStore extends MusicDownloadStore {
  _MemoryStore() : super(Dio(), () => throw StateError('no folder'));
  @override
  Future<List<MusicDownload>> list() async => const [];
  @override
  Future<void> delete(MusicDownload download) async {}
  @override
  Future<MusicDownload> save(
    MusicTrack track,
    MusicStream stream, {
    CancelToken? cancel,
    void Function(int received, int total)? onProgress,
  }) async => MusicDownload(
    track: track,
    path: '/${track.id}.mp3',
    gain: 0,
    bytes: 4,
    savedAt: DateTime(2026, 11, 11),
  );
}

class _ServedStreams extends MusicStreamRepository {
  _ServedStreams() : super(Dio());
  @override
  Future<MusicStream?> resolve(String id) async =>
      MusicStream(Uri.parse('https://example.com/$id.mp3'), 0, DateTime(2100));
}

Widget _app(
  Widget home, {
  List<MusicTrack>? tracks,
  double textScale = 2,
  List<Override> overrides = const [],
}) => ProviderScope(
  // A fresh scope and navigator for each pumped app.
  key: UniqueKey(),
  overrides: [
    ...offlineLibrary(),
    offlinePreferences(),
    musicCatalogProvider.overrideWith(
      (ref) async => MusicCatalog(tracks ?? [_track]),
    ),
    musicAudioHandlerProvider.overrideWith((ref) => _QueueFixture()),
    memberAvatarsProvider.overrideWithValue(const {}),
    ...overrides,
  ],
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  ),
);

void main() {
  testWidgets('player controls fit a 320 wide phone', (tester) async {
    tester.view.physicalSize = const Size(320, 693);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const MusicPlayerPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getCenter(find.byType(MusicPlayButton)).dx, closeTo(160, .5));
    // The only song, with no repeat: nothing comes next.
    AppButton next() => tester.widget<AppButton>(
      find.ancestor(
        of: find.byIcon(AppIcons.skipNext),
        matching: find.byType(AppButton),
      ),
    );
    expect(next().onPressed, isNull);
    await ProviderScope.containerOf(
      tester.element(find.byType(MusicPlayerPage)),
    ).read(musicAudioHandlerProvider).setRepeatMode(AudioServiceRepeatMode.all);
    await tester.pump();
    expect(next().onPressed, isNotNull);
  });

  testWidgets('the song menu downloads and deletes after it has closed', (
    tester,
  ) async {
    final downloads = MusicDownloads(_MemoryStore(), _ServedStreams());
    await tester.pumpWidget(
      _app(
        const MusicPage(),
        textScale: 1,
        overrides: [musicDownloadsProvider.overrideWith((ref) => downloads)],
      ),
    );
    unawaited(downloads.load());
    await tester.pumpAndSettle();
    await tester.longPress(find.text(_track.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下载到本机'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(downloads.of(_track.id), isNotNull);
    await tester.longPress(find.text(_track.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除下载'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(downloads.of(_track.id), isNull);
  });

  testWidgets('the song menu plays every version after it has closed', (
    tester,
  ) async {
    final earlier = MusicTrack(
      id: '124',
      date: DateTime(2025, 10, 15),
      title: _track.title,
      members: const ['嘉然'],
      duration: const Duration(minutes: 4),
      status: 'Live',
    );
    await tester.pumpWidget(
      _app(const MusicPage(), tracks: [earlier, _track], textScale: 1),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text(_track.title).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放所有版本 · 2 首'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final handler =
        ProviderScope.containerOf(
              tester.element(find.byType(MusicPage)),
            ).read(musicAudioHandlerProvider)
            as _QueueFixture;
    expect(handler.played.map((song) => song.id), ['123', '124']);
  });

  testWidgets('music page, favorites and player fit 360 wide at 2x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(const MusicPage()));
    await tester.pumpAndSettle();
    expect(find.text('搜索歌名'), findsOneWidget);
    expect(find.text(_track.title), findsOneWidget);
    // A phone's card keeps its menu for a long press.
    await tester.longPress(find.text(_track.title));
    await tester.pumpAndSettle();
    expect(find.text('去 B 站搜这首'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('去 B 站搜这首'), findsNothing);
    // Members who have left wait behind 更多成员.
    expect(find.text('嘉然'), findsOneWidget);
    expect(find.text('向晚'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicPage)),
    );
    unawaited(
      Navigator.of(tester.element(find.byType(MusicPage))).push(
        MaterialPageRoute<void>(builder: (_) => const MusicFavoritesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.text('下载全部'), findsOneWidget);
    expect(find.text(_track.title), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(await container.read(musicFavoriteIdsProvider.future), {_track.id});
    await tester.pumpWidget(_app(const MusicPlayerPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining(_track.singers), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shuffling the kept songs draws from all of them', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const MusicFavoritesPage(), textScale: 1));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicFavoritesPage)),
    );
    await tester.runAsync(() async {
      final library = container.read(libraryRepositoryProvider);
      for (var i = 0; i < MusicAudioHandler.maxQueue + 1; i++) {
        await library.setMusicFavorite(
          MusicTrack(
            id: '${9000 + i}',
            date: DateTime(2026, 10, 15),
            title: '歌$i',
            members: const ['嘉然'],
            duration: const Duration(minutes: 3),
            status: 'Live',
          ),
          true,
        );
      }
    });
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, '随机播放'));
    await tester.pumpAndSettle();
    final handler = container.read(musicAudioHandlerProvider) as _QueueFixture;
    expect(handler.played, hasLength(MusicAudioHandler.maxQueue + 1));
    expect(handler.shuffled, isTrue);
    await tester.tap(find.widgetWithText(AppButton, '播放全部'));
    await tester.pumpAndSettle();
    expect(handler.played, hasLength(MusicAudioHandler.maxQueue));
  });

  testWidgets('the player lists every day the song was sung', (tester) async {
    final earlier = MusicTrack(
      id: '124',
      date: DateTime(2025, 10, 15),
      title: _track.title,
      members: const ['嘉然'],
      duration: const Duration(minutes: 4),
      status: 'Live',
    );
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const MusicPlayerPage(), tracks: [earlier, _track], textScale: 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('唱过 2 次'));
    await tester.pumpAndSettle();
    expect(find.text('${_track.title} · 2 次'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(AppButton, '播放全部'));
    await tester.pumpAndSettle();
    final handler =
        ProviderScope.containerOf(
              tester.element(find.byType(MusicPlayerPage)),
            ).read(musicAudioHandlerProvider)
            as _QueueFixture;
    expect(handler.played.map((track) => track.id), ['123', '124']);
  });

  testWidgets('Space plays, Ctrl and the arrows change song and Esc puts '
      'the player away', (tester) async {
    await tester.pumpWidget(
      _app(const Scaffold(body: Text('外面')), textScale: 1),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const MusicPlayerPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    final handler =
        ProviderScope.containerOf(
              tester.element(find.byType(MusicPlayerPage)),
            ).read(musicAudioHandlerProvider)
            as _QueueFixture;
    expect(handler.plays, 1);
    // A held key toggles once.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(handler.plays, 2);
    // Ctrl and the arrows change song, here as over the sections.
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowLeft,
    ]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }
    await tester.pump();
    expect(handler.skips, ['next', 'previous']);
    // A focused control keeps Space for itself.
    Focus.of(
      tester.element(find.byIcon(AppIcons.dismissPlayer)),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(handler.plays, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(find.text('外面'), findsOneWidget);
  });

  testWidgets('recent plays are headed by the day they were played', (
    tester,
  ) async {
    final dir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('asasfans-recent-page-'),
    );
    addTearDown(() => dir!.delete(recursive: true));
    var at = DateTime.now().subtract(const Duration(days: 1));
    final recent = MusicRecent(
      MusicRecentStore(() async => File('${dir!.path}/music_recent.json')),
      now: () => at,
    );
    MusicTrack song(String id) => MusicTrack(
      id: id,
      date: DateTime(2026, 10, 15),
      title: '歌$id',
      members: const ['嘉然'],
      duration: const Duration(minutes: 3),
      status: '完整',
    );
    recent.add(song('1'));
    recent.add(song('2'));
    at = DateTime.now();
    recent.add(song('3'));
    await tester.runAsync(recent.load);
    await tester.pumpWidget(
      _app(
        const MusicRecentPage(),
        textScale: 1,
        overrides: [musicRecentProvider.overrideWith((ref) => recent)],
      ),
    );
    await tester.pumpAndSettle();
    final today = tester.getTopLeft(find.text('今天')).dy;
    final yesterday = tester.getTopLeft(find.text('昨天')).dy;
    expect(tester.getTopLeft(find.text('歌3')).dy, greaterThan(today));
    expect(tester.getTopLeft(find.text('歌3')).dy, lessThan(yesterday));
    expect(tester.getTopLeft(find.text('歌1')).dy, greaterThan(yesterday));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full player bar fits a 320 phone at double text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 693);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final earlier = MusicTrack(
      id: '124',
      date: DateTime(2025, 10, 15),
      title: _track.title,
      members: const ['嘉然'],
      duration: const Duration(minutes: 4),
      status: 'Live',
    );
    await tester.pumpWidget(
      _app(const MusicPlayerPage(), tracks: [earlier, _track]),
    );
    final handler =
        ProviderScope.containerOf(
              tester.element(find.byType(MusicPlayerPage)),
            ).read(musicAudioHandlerProvider)
            as _QueueFixture;
    // Disposing the handler with the app cancels it.
    handler.setSleepTimer(const Duration(minutes: 30));
    await tester.pumpAndSettle();
    expect(find.byTooltip('唱过 2 次'), findsOneWidget);
    expect(find.text('30 分'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a song sung once has no versions button', (tester) async {
    await tester.pumpWidget(_app(const MusicPlayerPage(), textScale: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('唱过'), findsNothing);
  });

  testWidgets(
    'short desktop player keeps controls visible and scales its cover',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var lastCoverSize = 0.0;
      // Sung on two days, so the 唱过 2 次 row is there too.
      final versions = [
        _track,
        MusicTrack(
          id: '124',
          date: DateTime(2025, 10, 15),
          title: _track.title,
          members: const ['嘉然'],
          duration: const Duration(minutes: 4),
          status: 'Live',
        ),
      ];
      for (final height in [560.0, 680.0, 820.0]) {
        tester.view.physicalSize = Size(1100, height);
        await tester.pumpWidget(
          _app(const MusicPlayerPage(), tracks: versions, textScale: 1),
        );
        await tester.pumpAndSettle();
        final cover = find.byType(MusicCover).first;
        final size = tester.getSize(cover).width;
        expect(size, greaterThan(lastCoverSize));
        lastCoverSize = size;
        expect(tester.getTopLeft(cover).dy, greaterThanOrEqualTo(56));
        expect(
          tester.getBottomRight(find.text('搜录播')).dy,
          lessThanOrEqualTo(height),
        );
        expect(
          tester.getSize(find.byType(MusicPlayButton)),
          const Size(48, 48),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('member choices intersect and more members stay opt-in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MusicTrack song(String id, List<String> members) => MusicTrack(
      id: id,
      title: id,
      members: members,
      date: DateTime(2026, 10, 15),
      duration: const Duration(minutes: 3),
      status: 'Live',
    );
    await tester.pumpWidget(
      _app(
        const MusicPage(),
        tracks: [
          song('嘉然独唱', ['嘉然']),
          song('双人合唱', ['嘉然', '贝拉']),
          song('向晚独唱', ['向晚']),
          song('珈乐合唱', ['嘉然', '珈乐']),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('全部成员'), findsNothing);
    expect(find.text('嘉然独唱'), findsOneWidget);
    expect(find.text('向晚独唱'), findsNothing);
    expect(find.text('珈乐合唱'), findsNothing);
    await tester.tap(find.byTooltip('嘉然'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('贝拉'));
    await tester.pumpAndSettle();
    expect(find.text('双人合唱'), findsOneWidget);
    expect(find.text('嘉然独唱'), findsNothing);
    await tester.tap(find.byTooltip('嘉然'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('贝拉'));
    await tester.pumpAndSettle();
    final tile = find.ancestor(
      of: find.text('嘉然独唱'),
      matching: find.byType(MusicSongTile),
    );
    await tester.longPress(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放这天'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicPage)),
    );
    final handler = container.read(musicAudioHandlerProvider) as _QueueFixture;
    expect(handler.played.map((song) => song.id), ['嘉然独唱', '双人合唱']);

    // The same day as text, without the songs kept out of sight.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.longPress(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制这天的歌单'));
    await tester.pumpAndSettle();
    expect(copied, '2026年10月15日 歌回 · 2 首\n1. 嘉然独唱 · 嘉然\n2. 双人合唱 · 嘉然、贝拉');
    expect(find.text('已复制这天的歌单'), findsOneWidget);
    await tester.tap(find.text('随机播放'));
    await tester.pumpAndSettle();
    expect(handler.played.map((song) => song.id), ['嘉然独唱', '双人合唱']);
    expect(handler.shuffled, isTrue);
    await tester.tap(find.text('更多成员'));
    await tester.pumpAndSettle();
    if (find.text('我已了解，继续').evaluate().isNotEmpty) {
      await tester.tap(find.text('我已了解，继续'));
      await tester.pumpAndSettle();
    }
    expect(find.text('向晚独唱'), findsOneWidget);
    expect(find.text('珈乐合唱'), findsOneWidget);
    expect(AppTheme.memberColors['向晚'], const Color(0xFF5B9BD5));
    expect(AppTheme.memberColors['珈乐'], const Color(0xFF9B72CF));
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();
    expect(find.text('向晚独唱'), findsNothing);
  });

  testWidgets('player volume and hearts save through the personal library', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const MusicPlayerPage()));
    await tester.pumpAndSettle();
    final volume = find.descendant(
      of: find.byType(MusicVolumeControl),
      matching: find.byType(Slider),
    );
    await tester.ensureVisible(volume);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(volume));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicPlayerPage)),
    );
    expect(
      container.read(preferencesControllerProvider).values.musicVolume,
      closeTo(.5, .05),
    );
    await tester.ensureVisible(find.byTooltip('收藏'));
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏'), findsOneWidget);
    expect(await container.read(musicFavoriteIdsProvider.future), {_track.id});
    await tester.ensureVisible(find.byTooltip('随机播放'));
    await tester.tap(find.byTooltip('随机播放'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭随机播放'), findsOneWidget);
    expect(container.read(musicAudioHandlerProvider).shuffled, isTrue);
    await tester.tap(find.byTooltip('关闭随机播放'));
    await tester.pumpAndSettle();
    expect(container.read(musicAudioHandlerProvider).shuffled, isFalse);
  });

  testWidgets('players fit a phone, the rail and a wide window at 2x text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (width, player) in [
      (360.0, const MusicMiniPlayer() as Widget),
      (360.0, const MusicDockPlayer()),
      (816.0, const MusicPlayerBar()),
    ]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(alignment: Alignment.bottomLeft, child: player),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_track.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a sideways swipe on the mini player changes song', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: MusicMiniPlayer(),
          ),
        ),
        textScale: 1,
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicMiniPlayer)),
    );
    final handler = container.read(musicAudioHandlerProvider) as _QueueFixture;
    final card = find.text(_track.title);
    await tester.fling(card, const Offset(-160, 0), 1000);
    await tester.pumpAndSettle();
    await tester.fling(card, const Offset(160, 0), 1000);
    await tester.pumpAndSettle();
    // A slow drag is not a swipe.
    await tester.drag(card, const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(handler.skips, ['next', 'previous']);

    // Without a swipe, a screen reader goes back by the card's action.
    final semantics = tester.ensureSemantics();
    final node = tester.getSemantics(find.byType(MusicMiniPlayer));
    final back = node.getSemanticsData().customSemanticsActionIds!.single;
    node.owner!.performAction(node.id, SemanticsAction.customAction, back);
    await tester.pumpAndSettle();
    expect(handler.skips, ['next', 'previous', 'previous']);
    semantics.dispose();
  });

  testWidgets('the cover of the song that is on resumes it, also for a '
      'screen reader', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MusicSongTile(track: _track, selected: true, onPlay: () {}),
        ),
        textScale: 1,
      ),
    );
    await tester.pumpAndSettle();
    final handler =
        ProviderScope.containerOf(
              tester.element(find.byType(MusicSongTile)),
            ).read(musicAudioHandlerProvider)
            as _QueueFixture;
    final semantics = tester.ensureSemantics();
    final node = tester.getSemantics(find.bySemanticsLabel('继续播放'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(handler.plays, 1);
    semantics.dispose();
  });

  testWidgets('a kept song with members kept out of sight does not bring '
      'its day back', (tester) async {
    final hidden = MusicTrack(
      id: 'hidden',
      title: '向晚独唱',
      members: const ['向晚'],
      date: DateTime(2026, 10, 15),
      duration: const Duration(minutes: 3),
      status: 'Live',
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MusicSongTile(track: hidden, onPlay: () {}),
        ),
        tracks: [hidden, _track],
        textScale: 1,
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(MusicSongTile));
    await tester.pumpAndSettle();
    final menu = tester.widget<AppMenuSurface>(find.byType(AppMenuSurface));
    for (final label in ['播放这天', '复制这天的歌单']) {
      expect(find.text(label), findsOneWidget);
      final item = menu.items.whereType<AppMenuItem>().singleWhere(
        (entry) => entry.label == label,
      );
      expect(item.enabled, isFalse);
      expect(item.onSelected, isNull);
    }
  });
}
