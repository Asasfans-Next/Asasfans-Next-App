import 'dart:async';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/core/storage/storage_providers.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_favorites_page.dart';
import 'package:asasfans_next/shared/widgets/app_states.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/library_fixture.dart';

class _PendingMusicRepository extends SqliteLibraryRepository {
  _PendingMusicRepository(super.db, {required this.pendingFavorites})
    : super(backgroundDecoding: false);

  final Completer<List<MusicTrack>> pendingFavorites;

  @override
  Future<List<MusicTrack>> musicFavorites({int limit = 200}) =>
      pendingFavorites.future;
}

class _EmptyAsfmApi extends AsfmApi {
  _EmptyAsfmApi() : super(Dio());
  @override
  Future<FmLookup> lookup(Iterable<String> ids) async => const FmLookup({}, {});
}

void main() {
  testWidgets('MusicFavoritesPage shows AppLoading.list() on initial load', (
    tester,
  ) async {
    final pendingFavorites = Completer<List<MusicTrack>>();

    Widget wrap(Widget home) => ProviderScope(
      overrides: [
        ...offlineLibrary(),
        asfmApiProvider.overrideWithValue(_EmptyAsfmApi()),
        libraryRepositoryProvider.overrideWith((ref) {
          final repo = _PendingMusicRepository(
            ref.watch(localDatabaseProvider),
            pendingFavorites: pendingFavorites,
          );
          ref.onDispose(() => unawaited(repo.close()));
          return repo;
        }),
      ],
      child: MaterialApp(theme: AppTheme.light, home: home),
    );

    await tester.pumpWidget(wrap(const MusicFavoritesPage()));
    await tester.pump();
    expect(find.text('正在读取收藏'), findsOneWidget);
    expect(find.byType(AppLoading), findsOneWidget);
    expect(
      tester.widget<AppLoading>(find.byType(AppLoading)).variant,
      AppLoadingVariant.list,
    );
    pendingFavorites.complete(const []);
    await tester.pumpAndSettle();
    expect(find.byType(AppLoading), findsNothing);
    expect(find.text('还没有收藏'), findsOneWidget);
  });
}
