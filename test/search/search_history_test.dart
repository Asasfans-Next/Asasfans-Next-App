import 'package:asasfans_next/core/domain/content_identity.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/search/application/search_providers.dart';
import 'package:asasfans_next/features/search/data/search_history_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/sqlite_fixture.dart';

void main() {
  test('recent searches stay on the device, newest first, once each', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    final store = SearchHistoryStore(db);
    final first = RecentSearches(store);
    await first.add('晴天');
    await first.add('嘉然');
    await first.add('晴天');
    for (var i = 0; i < RecentSearches.limit; i++) {
      await first.add('词 $i');
    }
    expect(first.state, hasLength(RecentSearches.limit));
    expect(first.state.first, '词 ${RecentSearches.limit - 1}');
    first.dispose();

    // The next run reads them back.
    final next = RecentSearches(store);
    await pumpEventQueue();
    expect(next.state, await store.read());
    expect(next.state.first, '词 ${RecentSearches.limit - 1}');
    await next.clear();
    expect(next.state, isEmpty);
    expect(await store.read(), isEmpty);
    next.dispose();
  });

  test('a search made before the history is read keeps it', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    final store = SearchHistoryStore(db);
    await store.write(['旧的']);
    final recent = RecentSearches(store);
    await recent.add('新的');
    expect(recent.state, ['新的', '旧的']);
    recent.dispose();
  });

  test('searches made in quick succession are all kept', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    final store = SearchHistoryStore(db);
    final recent = RecentSearches(store);
    await Future.wait([recent.add('一'), recent.add('二'), recent.add('三')]);
    expect(recent.state, ['三', '二', '一']);
    expect(await store.read(), ['三', '二', '一']);
    recent.dispose();
  });

  test(
    'a work kept in two folders is found once, under the latest keeping',
    () async {
      final db = MemoryLocalDatabase();
      var now = DateTime.utc(2026, 11, 1);
      final library = SqliteLibraryRepository(
        db,
        clock: () => now,
        backgroundDecoding: false,
      );
      addTearDown(() async {
        await library.close();
        await db.close();
      });
      const work = ContentSnapshot(
        identity: ContentIdentity(
          source: ContentSource.bilibiliDynamic,
          value: '777',
        ),
        title: '收好的晴天手书',
        body: '',
        authorName: '画师',
        authorId: '1',
      );
      await library.setCollected(work, 'default', true);
      final later = await library.createFolder('后来收的');
      now = DateTime.utc(2026, 11, 2);
      await library.setCollected(work, later, true);
      final container = ProviderContainer(
        overrides: [libraryRepositoryProvider.overrideWithValue(library)],
      );
      addTearDown(container.dispose);
      final found = await container.read(searchCollectedProvider('晴天').future);
      expect((await library.folders()).first.id, 'default');
      expect(found.map((hit) => hit.folder), ['后来收的']);
      expect(found.single.record.at, DateTime.utc(2026, 11, 2));
    },
  );
}
