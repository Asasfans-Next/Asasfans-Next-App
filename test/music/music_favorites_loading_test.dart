import 'dart:async';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/core/storage/storage_providers.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/library/domain/library_page.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_favorites_page.dart';
import 'package:asasfans_next/features/music/presentation/music_playlist_pages.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/library_fixture.dart';

class _PendingMusicRepository extends SqliteLibraryRepository {
  _PendingMusicRepository(
    super.db, {
    required this.pendingFavorites,
    required this.pendingPlaylists,
    required this.pendingPlaylistTracks,
  }) : super(backgroundDecoding: false);

  final Completer<LibraryPage<MusicFavorite>> pendingFavorites;
  final Completer<List<MusicPlaylist>> pendingPlaylists;
  final Completer<List<MusicTrack>> pendingPlaylistTracks;

  @override
  Future<LibraryPage<MusicFavorite>> musicFavoritePage({
    LibraryCursor? cursor,
    int limit = 40,
  }) => pendingFavorites.future;

  @override
  Future<List<MusicPlaylist>> musicPlaylists() => pendingPlaylists.future;

  @override
  Future<List<MusicTrack>> musicPlaylistTracks(String id) =>
      pendingPlaylistTracks.future;
}

class _EmptyAsfmApi extends AsfmApi {
  _EmptyAsfmApi() : super(Dio());
  @override
  Future<FmLookup> lookup(Iterable<String> ids) async =>
      const FmLookup({}, {});
}

void main() {
  testWidgets(
    'MusicFavoritesPage, MusicPlaylistsPage, and MusicPlaylistPage show AppLoading.list() on initial load',
    (tester) async {
      final pendingFavorites = Completer<LibraryPage<MusicFavorite>>();
      final pendingPlaylists = Completer<List<MusicPlaylist>>();
      final pendingPlaylistTracks = Completer<List<MusicTrack>>();

      Widget wrap(Widget home) => ProviderScope(
        overrides: [
          ...offlineLibrary(),
          asfmApiProvider.overrideWithValue(_EmptyAsfmApi()),
          libraryRepositoryProvider.overrideWith((ref) {
            final repo = _PendingMusicRepository(
              ref.watch(localDatabaseProvider),
              pendingFavorites: pendingFavorites,
              pendingPlaylists: pendingPlaylists,
              pendingPlaylistTracks: pendingPlaylistTracks,
            );
            ref.onDispose(() => unawaited(repo.close()));
            return repo;
          }),
        ],
        child: MaterialApp(theme: AppTheme.light, home: home),
      );

      await tester.pumpWidget(wrap(const MusicFavoritesPage()));
      await tester.pump();
      expect(find.byType(AppLoading), findsOneWidget);
      expect(
        tester.widget<AppLoading>(find.byType(AppLoading)).variant,
        AppLoadingVariant.list,
      );
      pendingFavorites.complete(LibraryPage(items: const []));
      await tester.pumpAndSettle();
      expect(find.byType(AppLoading), findsNothing);
      expect(find.text('还没有收藏的歌'), findsOneWidget);

      await tester.pumpWidget(wrap(const MusicPlaylistsPage()));
      await tester.pump();
      expect(find.byType(AppLoading), findsOneWidget);
      expect(
        tester.widget<AppLoading>(find.byType(AppLoading)).variant,
        AppLoadingVariant.list,
      );
      pendingPlaylists.complete(const []);
      await tester.pumpAndSettle();
      expect(find.byType(AppLoading), findsNothing);

      await tester.pumpWidget(
        wrap(const MusicPlaylistPage(id: 'pending-playlist')),
      );
      await tester.pump();
      expect(find.byType(AppLoading), findsOneWidget);
      expect(
        tester.widget<AppLoading>(find.byType(AppLoading)).variant,
        AppLoadingVariant.list,
      );
      pendingPlaylistTracks.complete(const []);
      await tester.pumpAndSettle();
      expect(find.byType(AppLoading), findsNothing);
    },
  );
}
