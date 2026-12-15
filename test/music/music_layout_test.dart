import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:asasfans_next/app/providers.dart';
import 'package:asasfans_next/core/platform/external_link_service.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_browse_views.dart';
import 'package:asasfans_next/features/music/presentation/music_downloads_page.dart';
import 'package:asasfans_next/features/music/presentation/music_favorites_page.dart';
import 'package:asasfans_next/features/music/presentation/music_page.dart';
import 'package:asasfans_next/features/music/presentation/music_player_page.dart';
import 'package:asasfans_next/features/music/presentation/music_playlist_pages.dart';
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
import 'package:go_router/go_router.dart';

import '../helpers/library_fixture.dart';
import '../helpers/preferences_fixture.dart';
import 'package:asasfans_next/features/preferences/application/preferences_controller.dart';
import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_fields.dart';
import 'package:asasfans_next/shared/widgets/app_list.dart';
import 'package:asasfans_next/shared/widgets/app_menu.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_surface.dart';

final _track = MusicTrack(
  id: '123',
  date: DateTime(2026, 10, 15),
  title: '带着很长歌名的五人合唱歌回',
  members: const ['嘉然', '乃琳', '贝拉', '心宜', '思诺'],
  duration: const Duration(minutes: 5),
  status: 'Live',
  workId: 'w_123',
  sessionId: '2026-10-15:BV1test123456',
  versionType: 'live_clip',
);

FmPerformance _perfFromTrack(
  MusicTrack track, {
  String? replayBvid,
  String? videoBvid,
  bool hasLyrics = true,
  bool studio = false,
}) => FmPerformance(
  id: track.id,
  workId: track.workId ?? 'w_${track.id}',
  sessionId:
      track.sessionId ??
      (track.date == null
          ? null
          : '${track.date!.year}-${track.date!.month.toString().padLeft(2, '0')}-${track.date!.day.toString().padLeft(2, '0')}:BV1test123456'),
  title: track.title,
  canonicalTitle: track.title,
  chineseTitle: null,
  originalArtist: null,
  language: '国语',
  genre: '流行',
  isOriginal: false,
  date: track.date,
  members: track.members,
  graduated: track.hasMoreMembers,
  duration: track.duration,
  status: track.status,
  versionType: track.versionType ?? 'live_clip',
  studio: studio || track.versionType == 'studio_remix',
  neteaseId: track.id,
  studioNeteaseId: null,
  biliBvid: videoBvid,
  biliPage: 1,
  biliStart: Duration.zero,
  biliEnd: null,
  videoBvid: videoBvid,
  neteaseStart: Duration.zero,
  neteaseEnd: null,
  replayBvid: replayBvid,
  replayTitle: null,
  cover: track.cover,
  frame: track.frame,
  hasAudio: true,
  hasLyrics: hasLyrics,
  audioHealth: 1,
  trackOrder: 1,
  versions: 1,
  anchors: const [],
);

class _FakeAsfmApi extends AsfmApi {
  _FakeAsfmApi({
    List<FmPerformance> Function()? performances,
    this.pendingSongs,
  }) : _performances = performances ?? (() => [_perfFromTrack(_track)]),
       super(Dio());

  final List<FmPerformance> Function() _performances;
  final Future<FmPage<FmPerformance>>? pendingSongs;
  final List<MusicSongQuery> songQueries = [];

  List<FmPerformance> get _all => _performances();

  List<FmSession> _sessions() {
    final grouped = <String, List<FmPerformance>>{};
    for (final item in _all) {
      if (item.sessionId case final sid? when item.date != null) {
        grouped.putIfAbsent(sid, () => []).add(item);
      }
    }
    return [
      for (final MapEntry(key: sid, value: list) in grouped.entries)
        FmSession(
          id: sid,
          date: list.first.date!,
          title: '歌回',
          host: list.first.members.firstOrNull,
          members: [
            ...{for (final item in list) ...item.members},
          ],
          replayUrl: null,
          replayCover: null,
          frame: null,
          replayDuration: null,
          eventTag: '普通直播',
          songCount: list.length,
          performances: list,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  @override
  Future<FmPage<FmPerformance>> songs(
    MusicSongQuery query, {
    String? cursor,
    int limit = 40,
  }) async {
    songQueries.add(query);
    if (pendingSongs != null) return pendingSongs!;
    final members = query.members.isEmpty
        ? const <String>[]
        : query.members.split(',');
    final q = query.q.trim().toLowerCase();
    final filtered = [
      for (final item in _all)
        if ((query.graduated || !item.graduated) &&
            (q.isEmpty || item.title.toLowerCase().contains(q)) &&
            members.every(item.members.contains) &&
            (query.year == null || item.date?.year == query.year) &&
            (query.versionType == null ||
                item.versionType == query.versionType) &&
            (!query.lyricsOnly || item.hasLyrics) &&
            (!query.studioOnly || item.studio))
          item,
    ];
    if (query.sort == 'oldest') {
      filtered.sort(
        (a, b) => (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
      );
    } else if (query.sort == 'newest') {
      filtered.sort(
        (a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)),
      );
    }
    return FmPage(filtered, filtered.length, null);
  }

  @override
  Future<FmFacets> facets(MusicSongQuery query) async {
    final visible = [
      for (final item in _all)
        if (query.graduated || !item.graduated) item,
    ];
    final byYear = <int, int>{};
    for (final item in visible) {
      if (item.date case final date?) {
        byYear[date.year] = (byYear[date.year] ?? 0) + 1;
      }
    }
    final years = [
      for (final entry in byYear.entries) (year: entry.key, count: entry.value),
    ]..sort((a, b) => a.year.compareTo(b.year));
    return FmFacets(visible.length, years, const {});
  }

  @override
  Future<FmPage<FmSession>> sessions(
    MusicSessionQuery query, {
    String? cursor,
    int limit = 30,
  }) async {
    final list = _sessions().take(limit).toList();
    return FmPage(list, list.length, null);
  }

  @override
  Future<FmWork> work(String id) async {
    final list = [
      for (final item in _all)
        if (item.workId == id) item,
    ];
    final first = list.first;
    return FmWork(
      id: id,
      title: first.title,
      chineseTitle: null,
      originalArtist: null,
      aliases: const [],
      language: first.language,
      genre: first.genre,
      mood: '',
      isOriginal: false,
      count: list.length,
      firstDate: list.last.date,
      lastDate: first.date,
      members: [
        ...{for (final item in list) ...item.members},
      ],
      hasStudio: false,
      hasLyrics: false,
      latestPerformanceId: first.id,
      cover: null,
      frame: null,
      performances: list,
    );
  }

  @override
  Future<FmSession> session(String idOrDate) async => _sessions().firstWhere(
    (s) => s.id == idOrDate,
    orElse: () => _sessions().first,
  );

  @override
  Future<FmLookup> lookup(Iterable<String> ids) async {
    final wanted = ids.toSet();
    return FmLookup({
      for (final item in _all)
        if (wanted.contains(item.id)) item.id: item,
    }, const {});
  }
}

class _RecordingLinks implements ExternalLinkService {
  final opened = <Uri>[];
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

/// Metadata only: never initializes AudioPlayer, AudioService or a network call.
class _QueueFixture extends MusicAudioHandler {
  _QueueFixture() : super(MusicStreamRepository(Dio()));
  List<MusicTrack> played = [];
  final enqueued = <(String id, bool next)>[];
  @override
  Future<void> enqueue(MusicTrack track, {bool next = false}) async {
    enqueued.add((track.id, next));
  }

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
  @override
  Future<List<MusicSource>> sources(String id) async => [
    MusicSource(MusicSourceKind.netease, neteaseId: id),
  ];
}

Widget _app(
  Widget home, {
  List<MusicTrack>? tracks,
  AsfmApi? api,
  double textScale = 2,
  List<Override> overrides = const [],
}) => ProviderScope(
  // A fresh scope and navigator for each pumped app.
  key: UniqueKey(),
  overrides: [
    ...offlineLibrary(),
    offlinePreferences(),
    asfmApiProvider.overrideWithValue(
      api ??
          _FakeAsfmApi(
            performances: () => [
              for (final t in tracks ?? [_track]) _perfFromTrack(t),
            ],
          ),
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
    await tester.scrollUntilVisible(
      find.text(_track.title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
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

  testWidgets('the song menu exposes radio links and hides 播放所有版本', (
    tester,
  ) async {
    final links = _RecordingLinks();
    final perf = _perfFromTrack(
      _track,
      replayBvid: 'BV1replay1234',
      videoBvid: 'BV1video12345',
    );
    await tester.pumpWidget(
      _app(
        const MusicPage(),
        api: _FakeAsfmApi(performances: () => [perf]),
        textScale: 1,
        overrides: [externalLinkServiceProvider.overrideWithValue(links)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(_track.title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text(_track.title).first);
    await tester.pumpAndSettle();
    expect(find.text('播放所有版本'), findsNothing);
    expect(find.text('查看作品'), findsOneWidget);
    expect(find.text('这场直播'), findsOneWidget);
    expect(find.text('看录播'), findsOneWidget);
    expect(find.text('看视频'), findsOneWidget);
    await tester.tap(find.text('看录播'));
    await tester.pumpAndSettle();
    expect(links.opened, [biliVideoLink('BV1replay1234')]);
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
    await tester.scrollUntilVisible(
      find.text(_track.title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(_track.title), findsOneWidget);
    // A phone's card keeps its menu for a long press.
    await tester.longPress(find.text(_track.title));
    await tester.pumpAndSettle();
    expect(find.text('去 B 站搜这首'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('去 B 站搜这首'), findsNothing);
    // Members who have left wait behind 更多成员.
    await tester.ensureVisible(find.text('嘉然'));
    await tester.pumpAndSettle();
    expect(find.text('嘉然'), findsOneWidget);
    expect(find.text('向晚'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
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
      workId: 'w_123',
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
      workId: 'w_123',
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
    expect(find.text('30 分'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('唱过 2 次'), findsOneWidget);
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
    await tester.tap(find.text('播放这天').last);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MusicPage)),
    );
    final handler = container.read(musicAudioHandlerProvider) as _QueueFixture;
    expect(handler.played.map((song) => song.id), ['嘉然独唱', '双人合唱']);

    // The session's performances honour 更多成员, and 随机播放 takes from the query.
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
    expect(find.byTooltip('向晚'), findsNothing);
    expect(find.byTooltip('珈乐'), findsNothing);
    expect(AppTheme.memberColors['向晚'], const Color(0xFF5B9BD5));
    expect(AppTheme.memberColors['珈乐'], const Color(0xFF9B72CF));
    await tester.tap(find.text('更多成员'));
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
      workId: 'w_hidden',
      sessionId: '2026-10-15:BV1test123456',
      graduated: true,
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
    expect(find.text('播放这天'), findsOneWidget);
    final item = menu.items.whereType<AppMenuItem>().singleWhere(
      (entry) => entry.label == '播放这天',
    );
    expect(item.enabled, isFalse);
    expect(item.onSelected, isNull);
  });

  testWidgets(
    'song menu actions keep working after the originating row unmounts while the menu is open',
    (tester) async {
      final songA = MusicTrack(
        id: '201',
        date: DateTime(2026, 10, 15),
        title: '原行歌曲A',
        members: const ['嘉然'],
        duration: const Duration(minutes: 4),
        status: 'Live',
      );
      final songAEarlier = MusicTrack(
        id: '202',
        date: DateTime(2025, 10, 15),
        title: '原行歌曲A',
        members: const ['乃琳'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );
      final songB = MusicTrack(
        id: '203',
        date: DateTime(2026, 10, 15),
        title: '同场歌曲B',
        members: const ['贝拉'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );
      final songReplacement = MusicTrack(
        id: '204',
        date: DateTime(2026, 10, 20),
        title: '刷新后歌曲C',
        members: const ['心宜'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );

      var currentTracks = [songA, songAEarlier, songB];
      final api = _FakeAsfmApi(
        performances: () => [for (final t in currentTracks) _perfFromTrack(t)],
      );
      Future<void> pumpMenuAndUnmountRow(
        WidgetTester tester, {
        required Size size,
        required bool useMoreButton,
        required String actionLabel,
      }) async {
        currentTracks = [songA, songAEarlier, songB];
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _app(const MusicPage(), api: api, textScale: 1),
        );
        await tester.pumpAndSettle();

        if (useMoreButton) {
          await tester.tap(find.byTooltip('歌曲操作').first);
        } else {
          await tester.longPress(find.text('原行歌曲A').first);
        }
        await tester.pumpAndSettle();
        expect(find.text(actionLabel).last, findsOneWidget);

        // Refresh the data source so the originating MusicSongTile unmounts.
        currentTracks = [songReplacement];
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MusicPage)),
        );
        container.invalidate(musicSongListProvider(musicSongQuery));
        await tester.pumpAndSettle();

        expect(find.text('原行歌曲A'), findsNothing);
        expect(find.text('刷新后歌曲C'), findsOneWidget);
        expect(find.text(actionLabel).last, findsOneWidget);

        await tester.tap(find.text(actionLabel).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // 1. Phone long-press menu -> 下一首播放 after row unmounts.
      await pumpMenuAndUnmountRow(
        tester,
        size: const Size(390, 844),
        useMoreButton: false,
        actionLabel: '下一首播放',
      );
      var handler =
          ProviderScope.containerOf(
                tester.element(find.byType(MusicPage)),
              ).read(musicAudioHandlerProvider)
              as _QueueFixture;
      expect(handler.enqueued, [('201', true)]);

      // 2. Wide more button -> 加入队列 after row unmounts.
      await pumpMenuAndUnmountRow(
        tester,
        size: const Size(900, 800),
        useMoreButton: true,
        actionLabel: '加入队列',
      );
      handler =
          ProviderScope.containerOf(
                tester.element(find.byType(MusicPage)),
              ).read(musicAudioHandlerProvider)
              as _QueueFixture;
      expect(handler.enqueued, [('201', false)]);

      // 3. 播放这天 after row unmounts.
      await pumpMenuAndUnmountRow(
        tester,
        size: const Size(390, 844),
        useMoreButton: false,
        actionLabel: '播放这天',
      );
      handler =
          ProviderScope.containerOf(
                tester.element(find.byType(MusicPage)),
              ).read(musicAudioHandlerProvider)
              as _QueueFixture;
      expect(handler.played.map((t) => t.id), ['204']);

      // 4. 加入歌单 picker opens cleanly from overlay context after row unmounts.
      await pumpMenuAndUnmountRow(
        tester,
        size: const Size(390, 844),
        useMoreButton: false,
        actionLabel: '加入歌单',
      );
      expect(find.text('新建歌单'), findsOneWidget);
      Navigator.of(
        tester.element(find.text('新建歌单')),
        rootNavigator: true,
      ).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow width and large text render MusicSongTile subtitle in two clean lines',
    (tester) async {
      for (final scale in [1.3, 2.0]) {
        final downloads = MusicDownloads(_MemoryStore(), _ServedStreams());
        await tester.runAsync(() async {
          await downloads.load();
          await downloads.download(_track);
        });

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: MusicSongTile(track: _track, onPlay: () {}),
            ),
            textScale: scale,
            overrides: [
              musicDownloadsProvider.overrideWith((ref) => downloads),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final singersFinder = find.text(_track.singers);
        final dateFinder = find.text(_track.dateLabel);
        final durationFinder = find.text(musicDuration(_track.duration));
        expect(singersFinder, findsOneWidget);
        expect(dateFinder, findsOneWidget);
        expect(durationFinder, findsOneWidget);
        expect(find.byIcon(AppIcons.downloaded), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('已下载')), findsOneWidget);
        expect(
          tester.getTopLeft(dateFinder).dy,
          greaterThan(tester.getTopLeft(singersFinder).dy),
        );
        // No per-row LayoutBuilder or Opacity layers in MusicSongTile.
        expect(
          find.descendant(
            of: find.byType(MusicSongTile),
            matching: find.byType(LayoutBuilder),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(MusicSongTile),
            matching: find.byType(Opacity),
          ),
          findsNothing,
        );
        semantics.dispose();
      }

      // Standard phone width keeps single-line subtitle; plain live omits version
      // tag, non-live versions append their label, and undated songs omit dates.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: MusicSongTile(track: _track, onPlay: () {}),
          ),
          textScale: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_track.singers), findsOneWidget);
      expect(find.text(' · ${_track.dateLabel}'), findsOneWidget);
      expect(
        tester.getCenter(find.text(_track.singers)).dy,
        closeTo(tester.getCenter(find.text(' · ${_track.dateLabel}')).dy, 2),
      );

      final studioTrack = MusicTrack(
        id: '125',
        date: DateTime(2026, 10, 15),
        title: '精修曲目',
        members: const ['嘉然'],
        duration: const Duration(minutes: 4),
        status: '完整',
        versionType: 'studio_remix',
      );
      final undatedTrack = MusicTrack(
        id: '126',
        date: null,
        title: '无日期原曲',
        members: const ['乃琳'],
        duration: const Duration(minutes: 3),
        status: '完整',
        versionType: 'original_recording',
      );
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Column(
              children: [
                MusicSongTile(track: studioTrack, onPlay: () {}),
                MusicSongTile(track: undatedTrack, onPlay: () {}),
              ],
            ),
          ),
          tracks: [studioTrack, undatedTrack],
          textScale: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(' · 2026.10.15 · 精修'), findsOneWidget);
      expect(find.text(' · 原曲'), findsOneWidget);
    },
  );

  testWidgets(
    'MusicPage pins floating AppPageBar.root, searches via AppSearchField, and sorts via AppMenu',
    (tester) async {
      final earlier = MusicTrack(
        id: '124',
        date: DateTime(2024, 5, 1),
        title: '晴天',
        members: const ['嘉然'],
        duration: const Duration(minutes: 4),
        status: 'Live',
      );
      final newer = MusicTrack(
        id: '125',
        date: DateTime(2026, 10, 15),
        title: '小幸运',
        members: const ['乃琳'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );
      final extra = [
        for (var i = 0; i < 12; i++)
          MusicTrack(
            id: 'extra-$i',
            date: DateTime(2025, 1, i + 1),
            title: '垫底曲目 $i',
            members: const ['贝拉'],
            duration: const Duration(minutes: 3),
            status: 'Live',
          ),
      ];

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(
          const MusicPage(),
          tracks: [earlier, newer, ...extra],
          textScale: 1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppPageBar), findsOneWidget);
      expect(find.byType(AppSearchField), findsOneWidget);
      expect(find.text('电台'), findsOneWidget);

      // Before scroll: bar title hidden, RootHeading visible.
      Opacity barTitleOpacity() => tester.widget<Opacity>(
        find.ancestor(
          of: find.descendant(
            of: find.byType(AppPageBar),
            matching: find.text('音乐'),
          ),
          matching: find.byType(Opacity),
        ),
      );
      expect(barTitleOpacity().opacity, 0.0);

      // Scroll down: bar title fades in and 电台 remains reachable.
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      expect(barTitleOpacity().opacity, 1.0);
      expect(find.text('电台'), findsOneWidget);

      // Sort via AppMenu: 最新 -> 最早 -> 最热 -> 最新.
      await tester.tap(find.text('最新'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最早'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('晴天')).dy,
        lessThan(tester.getTopLeft(find.text('垫底曲目 0')).dy),
      );

      await tester.tap(find.text('最早'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最热'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('最热'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最新'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(AppSearchField), '晴天');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('小幸运'), findsNothing);
      expect(find.byTooltip('清除搜索'), findsOneWidget);

      await tester.tap(find.byTooltip('清除搜索'));
      await tester.pumpAndSettle();
      expect(find.text('小幸运'), findsOneWidget);
    },
  );

  testWidgets('music subpages show AppLoading.list() on initial load', (
    tester,
  ) async {
    final pendingSongs = Completer<FmPage<FmPerformance>>();
    await tester.pumpWidget(
      _app(
        const MusicPage(),
        textScale: 1,
        api: _FakeAsfmApi(pendingSongs: pendingSongs.future),
      ),
    );
    await tester.pump();
    // Under the newest session's card, below the fold of this short window.
    final loading = find.byType(AppLoading, skipOffstage: false);
    expect(loading, findsOneWidget);
    expect(tester.widget<AppLoading>(loading).variant, AppLoadingVariant.list);

    final unreadyDownloads = MusicDownloads(_MemoryStore(), _ServedStreams());
    await tester.pumpWidget(
      _app(
        const MusicDownloadsPage(),
        textScale: 1,
        overrides: [
          musicDownloadsProvider.overrideWith((ref) => unreadyDownloads),
        ],
      ),
    );
    await tester.pump();
    expect(
      tester.widget<AppLoading>(find.byType(AppLoading)).variant,
      AppLoadingVariant.list,
    );

    final unreadyRecent = MusicRecent(_FailingRecentReadStore());
    await tester.pumpWidget(
      _app(
        const MusicRecentPage(),
        textScale: 1,
        overrides: [musicRecentProvider.overrideWith((ref) => unreadyRecent)],
      ),
    );
    await tester.pump();
    expect(
      tester.widget<AppLoading>(find.byType(AppLoading)).variant,
      AppLoadingVariant.list,
    );

    await tester.pumpWidget(
      _app(
        const MusicPlaylistsPage(),
        textScale: 1,
        overrides: [
          musicPlaylistsProvider.overrideWith(
            (ref) => Completer<Never>().future,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(
      tester.widget<AppLoading>(find.byType(AppLoading)).variant,
      AppLoadingVariant.list,
    );
  });

  testWidgets(
    'playlist detail, downloads, and recent plays support left-swipe removal',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> swipeRowLeft(String title) async {
        final y = tester.getCenter(find.text(title)).dy;
        final gesture = await tester.startGesture(Offset(320, y));
        await tester.pump();
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(-28, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
      }

      // 1. Playlist detail (non-arranging mode): swipe 移出 removes track while keeping 整理.
      final song1 = MusicTrack(
        id: '301',
        date: DateTime(2026, 10, 15),
        title: '歌单歌曲1',
        members: const ['嘉然'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );
      final song2 = MusicTrack(
        id: '302',
        date: DateTime(2026, 10, 15),
        title: '歌单歌曲2',
        members: const ['乃琳'],
        duration: const Duration(minutes: 3),
        status: 'Live',
      );
      late String playlistId;
      await tester.pumpWidget(
        _app(
          Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => const MusicPlaylistsPage(),
            ),
          ),
          textScale: 1,
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MusicPlaylistsPage)),
      );
      await tester.runAsync(() async {
        playlistId = await container
            .read(libraryRepositoryProvider)
            .createMusicPlaylist('左滑歌单', [song1, song2]);
      });
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.byType(MusicPlaylistsPage))).push(
          MaterialPageRoute<void>(
            builder: (_) => MusicPlaylistPage(id: playlistId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('整理'), findsOneWidget);
      expect(find.byType(AppSwipeActions), findsNWidgets(2));
      expect(find.text('歌单歌曲1'), findsOneWidget);
      await swipeRowLeft('歌单歌曲1');
      expect(find.text('歌单歌曲1'), findsNothing);
      expect(find.text('歌单歌曲2'), findsOneWidget);
      expect(
        (await container
                .read(libraryRepositoryProvider)
                .musicPlaylistTracks(playlistId))
            .map((t) => t.id),
        ['302'],
      );

      // 2. Downloads page: left-swipe triggers 删除下载 confirmation dialog.
      final downloads = MusicDownloads(_MemoryStore(), _ServedStreams());
      await tester.runAsync(() async {
        await downloads.load();
        await downloads.download(song1);
      });
      await tester.pumpWidget(
        _app(
          const MusicDownloadsPage(),
          textScale: 1,
          overrides: [musicDownloadsProvider.overrideWith((ref) => downloads)],
        ),
      );
      await tester.pumpAndSettle();
      await swipeRowLeft('歌单歌曲1');
      expect(find.text('删除「歌单歌曲1」的下载？'), findsOneWidget);
      await tester.tapAt(const Offset(16, 16));
      await tester.pumpAndSettle();
      expect(downloads.of('301'), isNotNull);

      await swipeRowLeft('歌单歌曲1');
      expect(find.text('删除「歌单歌曲1」的下载？'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(downloads.of('301'), isNull);
      expect(find.text('还没有下载的歌'), findsOneWidget);

      // 3. Recent plays page: left-swipe removes a single item and keeps others.
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('asasfans-recent-swipe-'),
      );
      addTearDown(() => dir!.delete(recursive: true));
      final recent = MusicRecent(
        MusicRecentStore(() async => File('${dir!.path}/music_recent.json')),
      );
      recent.add(song1);
      recent.add(song2);
      await tester.runAsync(recent.load);
      await tester.pumpWidget(
        _app(
          const MusicRecentPage(),
          textScale: 1,
          overrides: [musicRecentProvider.overrideWith((ref) => recent)],
        ),
      );
      await tester.pumpAndSettle();
      await swipeRowLeft('歌单歌曲1');
      expect(find.text('歌单歌曲1'), findsNothing);
      expect(find.text('歌单歌曲2'), findsOneWidget);
      expect(recent.plays.map((p) => p.track.id), ['302']);
      expect(find.text('清空'), findsOneWidget);
    },
  );

  testWidgets(
    'music covers, player surfaces, and expanded dock player use clean archival craft without glow or wash',
    (tester) async {
      await tester.pumpWidget(
        _app(
          Column(
            children: const [
              MusicCover(members: ['嘉然'], size: 40),
              MusicCover(members: ['嘉然', '乃琳'], size: 40),
              MusicCover(members: ['嘉然', '乃琳'], size: 180),
              MusicMiniPlayer(),
              MusicDockPlayer(expanded: true),
            ],
          ),
          textScale: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MusicDockPlayer)).width, 192.0);
      for (final element in find.byType(MusicPlayerSurface).evaluate()) {
        final glass = tester.widget<AppGlassSurface>(
          find.descendant(
            of: find.byWidget(element.widget),
            matching: find.byType(AppGlassSurface),
          ),
        );
        expect(glass.wash, isNull);
      }
    },
  );

  testWidgets('电台 action opens asfmWebPage through external link service', (
    tester,
  ) async {
    final links = _RecordingLinks();
    await tester.pumpWidget(
      _app(
        const MusicPage(),
        textScale: 1,
        overrides: [externalLinkServiceProvider.overrideWithValue(links)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('电台'));
    await tester.pumpAndSettle();
    expect(links.opened, [asfmWebPage]);
  });

  testWidgets('member choices and 更多成员 toggle build the expected query', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = _FakeAsfmApi();
    String? pushedMember;
    final router = GoRouter(
      initialLocation: '/music',
      routes: [
        GoRoute(path: '/music', builder: (_, _) => const MusicPage()),
        GoRoute(
          path: '/music/members/:name',
          builder: (_, state) {
            pushedMember = state.pathParameters['name'];
            return const Scaffold(body: Text('member-profile'));
          },
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          offlinePreferences(),
          asfmApiProvider.overrideWithValue(api),
          musicAudioHandlerProvider.overrideWith((ref) => _QueueFixture()),
          memberAvatarsProvider.overrideWithValue(const {}),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.songQueries.last.members, '');
    expect(api.songQueries.last.graduated, isFalse);

    // Choose 思诺 alone: 成员资料 appears and pushes musicMemberPath('思诺').
    await tester.tap(find.byTooltip('思诺'));
    await tester.pumpAndSettle();
    expect(api.songQueries.last.members, '思诺');
    expect(find.text('成员资料'), findsOneWidget);

    // Choose 嘉然 too: joined in asfmMembers order ('嘉然,思诺'), 成员资料 hides.
    await tester.tap(find.byTooltip('嘉然'));
    await tester.pumpAndSettle();
    expect(api.songQueries.last.members, '嘉然,思诺');
    expect(find.text('成员资料'), findsNothing);

    // Toggle 更多成员 on and off.
    await tester.tap(find.text('更多成员'));
    await tester.pumpAndSettle();
    if (find.text('我已了解，继续').evaluate().isNotEmpty) {
      await tester.tap(find.text('我已了解，继续'));
      await tester.pumpAndSettle();
    }
    expect(api.songQueries.last.graduated, isTrue);

    await tester.tap(find.text('更多成员'));
    await tester.pumpAndSettle();
    expect(api.songQueries.last.graduated, isFalse);

    // Leave only 思诺 chosen and tap 成员资料.
    await tester.tap(find.byTooltip('嘉然'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员资料'));
    await tester.pumpAndSettle();
    expect(musicMemberPath(pushedMember!), musicMemberPath('思诺'));
  });

  testWidgets('MusicCover falls back to generated art when image is absent or fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: Column(
            children: [
              // Placeholder NetEase URL resolves to null -> generated fallback.
              MusicCover(
                members: ['嘉然'],
                size: 40,
                cover: 'https://p1.music.126.net/x/109951165350051624.jpg',
              ),
              // Failing remote URL -> errorBuilder shows generated fallback.
              MusicCover(
                members: ['贝拉', '乃琳'],
                size: 40,
                cover: 'https://cover.invalid/missing.jpg',
              ),
              MusicCover(
                members: ['心宜'],
                size: 180,
                cover: 'https://cover.invalid/missing-large.jpg',
              ),
            ],
          ),
        ),
        textScale: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Both 40px covers fall back to the generated music note cover.
    expect(find.byIcon(AppIcons.music), findsNWidgets(2));
    // Large 180px cover falls back to the vinyl sleeve custom painter.
    expect(
      find.descendant(
        of: find.byType(MusicCover).last,
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });
}

class _FailingRecentReadStore extends MusicRecentStore {
  _FailingRecentReadStore()
    : super(() async => File('/nonexistent/recent.json'));
  @override
  Future<List<MusicPlay>> read() async => const [];
}
