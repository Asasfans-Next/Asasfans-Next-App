import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_page.dart';
import 'package:asasfans_next/features/music/presentation/music_playlist_pages.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/library_fixture.dart';
import '../helpers/preferences_fixture.dart';

MusicTrack _song(int n) => MusicTrack(
  id: '$n',
  date: DateTime(2026, 10, 15),
  title: '第$n首很长歌名的合唱歌回',
  members: const ['嘉然', '乃琳'],
  duration: const Duration(minutes: 5),
  status: 'Live',
  workId: 'w_$n',
  sessionId: '2026-10-15:BV1test123456',
  versionType: 'live_clip',
);

FmPerformance _perf(MusicTrack t) => FmPerformance(
  id: t.id,
  workId: t.workId ?? 'w_${t.id}',
  sessionId: t.sessionId,
  title: t.title,
  canonicalTitle: t.title,
  chineseTitle: null,
  originalArtist: null,
  language: '国语',
  genre: '流行',
  isOriginal: false,
  date: t.date,
  members: t.members,
  graduated: t.hasMoreMembers,
  duration: t.duration,
  status: t.status,
  versionType: t.versionType ?? 'live_clip',
  studio: false,
  neteaseId: t.id,
  studioNeteaseId: null,
  biliBvid: null,
  biliPage: 1,
  biliStart: Duration.zero,
  biliEnd: null,
  videoBvid: null,
  neteaseStart: Duration.zero,
  neteaseEnd: null,
  replayBvid: null,
  replayTitle: null,
  cover: t.cover,
  frame: t.frame,
  hasAudio: true,
  hasLyrics: false,
  audioHealth: 1,
  trackOrder: 1,
  versions: 1,
  anchors: const [],
);

class _FakeAsfmApi extends AsfmApi {
  _FakeAsfmApi(this.items) : super(Dio());
  final List<FmPerformance> items;

  @override
  Future<FmPage<FmPerformance>> songs(
    MusicSongQuery query, {
    String? cursor,
    int limit = 40,
  }) async => FmPage(items, items.length, null);

  @override
  Future<FmFacets> facets({required bool graduated}) async =>
      FmFacets(items.length, const [(year: 2026, count: 3)], const {});

  @override
  Future<FmPage<FmSession>> sessions(
    MusicSessionQuery query, {
    String? cursor,
    int limit = 30,
  }) async => FmPage([_session], 1, null);

  @override
  Future<FmSession> session(String idOrDate) async => _session;

  @override
  Future<FmLookup> lookup(Iterable<String> ids) async => FmLookup({
    for (final item in items)
      if (ids.contains(item.id)) item.id: item,
  }, const {});

  FmSession get _session => FmSession(
    id: '2026-10-15:BV1test123456',
    date: DateTime(2026, 10, 15),
    title: '合唱歌回',
    host: '嘉然',
    members: const ['嘉然', '乃琳'],
    replayUrl: null,
    replayCover: null,
    frame: null,
    replayDuration: null,
    eventTag: '普通直播',
    songCount: items.length,
    performances: items,
  );
}

/// Records what was asked to play; never opens a player.
class _Handler extends MusicAudioHandler {
  _Handler() : super(MusicStreamRepository(Dio()));
  List<String> requested = [];
  @override
  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool shuffle = false,
    bool fromReplay = false,
  }) async => requested = [for (final song in values.skip(start)) song.id];
}

Widget _app({double textScale = 2}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    ...offlineLibrary(),
    offlinePreferences(),
    asfmApiProvider.overrideWithValue(
      _FakeAsfmApi([_perf(_song(1)), _perf(_song(2)), _perf(_song(3))]),
    ),
    musicAudioHandlerProvider.overrideWith((ref) => _Handler()),
    memberAvatarsProvider.overrideWithValue(const {}),
  ],
  child: MaterialApp.router(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    routerConfig: GoRouter(
      initialLocation: '/music',
      routes: [
        GoRoute(
          path: '/music',
          builder: (_, _) => const MusicPage(),
          routes: [
            GoRoute(
              path: 'playlists',
              builder: (_, _) => const MusicPlaylistsPage(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      MusicPlaylistPage(id: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ),
);

void main() {
  for (final size in const [Size(360, 800), Size(1280, 800)]) {
    testWidgets('a playlist is made from a song, arranged, renamed and '
        'deleted at ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(textScale: size.width < 600 ? 2 : 1));
      await tester.pumpAndSettle();
      final library = ProviderScope.containerOf(
        tester.element(find.byType(MusicPage)),
      ).read(libraryRepositoryProvider);

      // From a song's menu into a playlist made on the spot.
      await tester.scrollUntilVisible(
        find.text(_song(1).title),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.text(_song(1).title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入歌单'));
      await tester.pumpAndSettle();
      expect(find.text('还没有歌单'), findsOneWidget);
      await tester.tap(find.text('新建歌单'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '夜里听');
      await tester.pump();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('已加入歌单 夜里听'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final id = (await library.musicPlaylists()).single.id;

      // The second song goes into it; the first is said to be there.
      await library.addToMusicPlaylist(id, [_song(2)]);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tester.longPress(find.text(_song(1).title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入歌单'));
      await tester.pumpAndSettle();
      expect(find.text('已在歌单中'), findsOneWidget);
      expect(find.text('2 首'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(
        tester.element(find.text('已在歌单中')),
        rootNavigator: true,
      ).pop();
      await tester.pumpAndSettle();

      // The entry card counts it and leads to it.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('1 个'), findsOneWidget);
      await tester.tap(find.text('1 个'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('夜里听'));
      await tester.pumpAndSettle();
      expect(find.text(_song(2).title), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('播放全部'));
      await tester.pump();
      final handler =
          ProviderScope.containerOf(
                tester.element(find.byType(MusicPlaylistPage)),
              ).read(musicAudioHandlerProvider)
              as _Handler;
      expect(handler.requested, ['1', '2']);

      // 整理: the first song leaves, the page keeps up at once.
      await tester.tap(find.text('整理'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('移出歌单').first);
      await tester.pumpAndSettle();
      expect(find.text(_song(1).title), findsNothing);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect((await library.musicPlaylistTracks(id)).single.id, '2');

      await tester.tap(find.byTooltip('歌单操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重命名'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '白天听');
      await tester.pump();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('白天听'), findsOneWidget);

      await tester.tap(find.byTooltip('歌单操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除歌单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('还没有歌单'), findsOneWidget);
      expect(await library.musicPlaylists(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
