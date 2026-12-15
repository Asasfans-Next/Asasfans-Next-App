import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_favorites_page.dart';
import 'package:asasfans_next/features/music/presentation/music_playlists_view.dart';
import 'package:asasfans_next/features/music/presentation/music_song_tile.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/library_fixture.dart';

class _RemovedApi extends AsfmApi {
  _RemovedApi() : super(Dio());

  @override
  Future<FmLookup> lookup(Iterable<String> ids) async =>
      FmLookup({}, {for (final id in ids) id: FmRemoval(id, '旧曲', '音源下架')});
}

void main() {
  testWidgets('removed favorites show the reason and can only be removed', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        ...offlineLibrary(),
        asfmApiProvider.overrideWithValue(_RemovedApi()),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(libraryRepositoryProvider)
        .setMusicFavorite(
          const MusicTrack(
            id: '123',
            date: null,
            title: '旧曲',
            members: ['嘉然'],
            duration: Duration(minutes: 3),
            status: 'Live',
          ),
          true,
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const MusicFavoritesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已删除 · 音源下架'), findsOneWidget);
    expect(find.byType(MusicSongTile), findsNothing);
    for (final label in ['播放全部', '随机播放']) {
      expect(
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, label))
            .onPressed,
        isNull,
      );
    }
    await tester.tap(find.text('移出收藏'));
    await tester.pumpAndSettle();
    expect(find.text('还没有收藏'), findsOneWidget);
  });

  testWidgets('library entries survive a catalog error and local search', (
    tester,
  ) async {
    var requests = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          musicCatalogPlaylistsProvider.overrideWith((ref) async {
            if (++requests == 1) throw StateError('offline');
            return const [
              FmCatalogPlaylist(
                id: 'one',
                title: '春日',
                description: 'Acoustic',
                category: '典藏专题',
                cover: null,
                songCount: 3,
                duration: Duration(minutes: 10),
              ),
            ];
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: MusicPlaylistsView(header: SizedBox.shrink()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('歌单加载失败'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '没有匹配');
    await tester.pump(AppTokens.emphasisMotion);
    await tester.pumpAndSettle();
    expect(find.text('没有找到歌单'), findsOneWidget);
    expect(find.text('登录后记录'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'acoustic');
    await tester.pump(AppTokens.emphasisMotion);
    await tester.pumpAndSettle();
    expect(find.text('春日'), findsOneWidget);
    expect(requests, 2);
  });
}
