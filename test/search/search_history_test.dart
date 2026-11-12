import 'package:asasfans_next/features/search/application/search_providers.dart';
import 'package:asasfans_next/features/search/data/search_history_store.dart';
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
}
