import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/core/storage/local_database.dart';
import 'package:asasfans_next/core/storage/storage_failure.dart';
import 'package:asasfans_next/features/calendar/data/calendar_cache_store.dart';
import 'package:asasfans_next/features/preferences/data/sqlite_preferences_repository.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/sqlite_fixture.dart';

void main() {
  test('music settings persist by name and ignore unknown names', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    final repo = SqlitePreferencesRepository(db);
    await repo.setMusicPlayMode(MusicPlayMode.shuffle);
    await repo.setMusicListEnd(MusicListEnd.stop);
    await repo.setMusicSource(MusicSourcePreference.live);
    final stored = await repo.load();
    expect(stored.musicPlayMode, MusicPlayMode.shuffle);
    expect(stored.musicListEnd, MusicListEnd.stop);
    expect(stored.musicSource, MusicSourcePreference.live);
    db.database.execute(
      "UPDATE preferences SET value='future' WHERE key LIKE 'music.%'",
    );
    final defaults = await repo.load();
    expect(defaults.musicPlayMode, MusicPlayMode.list);
    expect(defaults.musicListEnd, MusicListEnd.loop);
    expect(defaults.musicSource, MusicSourcePreference.lyrics);
  });

  test(
    'defaults are not written during a read; per-key changes preserve others',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final repository = SqlitePreferencesRepository(db);
      final defaults = await repository.load();
      expect(defaults.appearance, AppAppearance.system);
      expect(defaults.musicVolume, .6);
      await repository.setMusicVolume(.35);
      expect((await repository.load()).musicVolume, .35);
      expect(defaults.hiddenHomeSections, isEmpty);
      expect(
        db.database.select('SELECT key FROM preferences').single['key'],
        'music.volume',
      );
      await repository.setAppearance(AppAppearance.dark);
      await repository.setHomeSection(HomeSection.fanart, false);
      final result = await repository.setHomeSection(HomeSection.clips, false);
      expect(result.appearance, AppAppearance.dark);
      expect(result.musicVolume, .35);
      expect(result.hiddenHomeSections, {
        HomeSection.fanart,
        HomeSection.clips,
      });
      expect(
        (await repository.setHomeSection(
          HomeSection.fanart,
          true,
        )).hiddenHomeSections,
        {HomeSection.clips},
      );
    },
  );

  test(
    'Today\'s order saves, passes over newer names and fills gaps',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final repository = SqlitePreferencesRepository(db);
      expect(
        (await repository.load()).homeOrder,
        AppPreferences.defaultHomeOrder,
      );
      const order = [
        HomeSection.fanart,
        HomeSection.music,
        HomeSection.history,
        HomeSection.clips,
      ];
      expect((await repository.setHomeOrder(order)).homeOrder, order);
      expect((await repository.load()).homeOrder, order);
      expect(
        () => repository.setHomeOrder(const [HomeSection.music]),
        throwsA(isA<StorageFailure>()),
      );
      Future<void> store(String value) => db.batch([
        SqlStatement('UPDATE preferences SET value = ? WHERE key = ?', [
          value,
          'home.order',
        ]),
      ], write: true);
      await store('clips,later,music');
      expect((await repository.load()).homeOrder, [
        HomeSection.clips,
        HomeSection.music,
        HomeSection.history,
        HomeSection.fanart,
      ]);
      await store('music,music');
      await expectLater(repository.load(), throwsA(isA<StorageFailure>()));
    },
  );

  test(
    'reading size and spacing save as steps and read back in range',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final repository = SqlitePreferencesRepository(db);
      final defaults = await repository.load();
      expect((defaults.novelTextSize, defaults.novelLineHeight), (17, 1.85));
      await repository.setNovelTextSize(21);
      final saved = await repository.setNovelLineHeight(2.1);
      expect((saved.novelTextSize, saved.novelLineHeight), (21, 2.1));
      expect(
        () => repository.setNovelTextSize(18),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repository.setNovelPaper(true)).novelPaper, isTrue);
      // A newer build's step still reads; a damaged value does not.
      await db.batch(const [
        SqlStatement('UPDATE preferences SET value = ? WHERE key = ?', [
          '23',
          'novel.textSize',
        ]),
      ], write: true);
      expect((await repository.load()).novelTextSize, 23);
      await db.batch(const [
        SqlStatement('UPDATE preferences SET value = ? WHERE key = ?', [
          'huge',
          'novel.textSize',
        ]),
      ], write: true);
      await expectLater(repository.load(), throwsA(isA<StorageFailure>()));
    },
  );

  test(
    'invalid known settings surface an error rather than silently resetting them',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      await db.batch(const [
        SqlStatement('INSERT INTO preferences VALUES (?, ?)', [
          'appearance',
          'unexpected',
        ]),
      ], write: true);
      await expectLater(
        SqlitePreferencesRepository(db).load(),
        throwsA(isA<StorageFailure>()),
      );
      expect(
        db.database.select('SELECT value FROM preferences').single['value'],
        'unexpected',
      );
    },
  );

  test(
    'cache removal does not delete preferences and validators remain per source',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final prefs = SqlitePreferencesRepository(db);
      await prefs.setAppearance(AppAppearance.light);
      final cache = SqliteCalendarCacheStore(db);
      final first = Uri.parse('https://first.example/calendar.ics');
      final second = Uri.parse('https://second.example/calendar.ics');
      final time = DateTime.utc(2026, 9, 21);
      await cache.write(
        first,
        CalendarCacheEntry(body: 'one', fetchedAt: time, etag: 'first'),
      );
      await cache.write(
        second,
        CalendarCacheEntry(
          body: 'two',
          fetchedAt: time,
          etag: 'second',
          stale: true,
        ),
      );
      expect((await cache.read(first))!.etag, 'first');
      await cache.remove(first);
      expect(await cache.read(first), isNull);
      expect((await cache.read(second))!.stale, isTrue);
      expect((await prefs.load()).appearance, AppAppearance.light);
    },
  );

  test(
    'cache count and size are bounded; malformed header values are never replayed',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final cache = SqliteCalendarCacheStore(db);
      for (var index = 0; index < 10; index++) {
        await cache.write(
          Uri.parse('https://example.com/$index.ics'),
          CalendarCacheEntry(
            body: 'calendar',
            fetchedAt: DateTime.utc(2026, 9, 1 + index),
            etag: 'bad\r\nheader',
          ),
        );
      }
      expect(
        db.database.select('SELECT * FROM calendar_cache'),
        hasLength(SqliteCalendarCacheStore.maxSources),
      );
      expect(await cache.read(Uri.parse('https://example.com/0.ics')), isNull);
      expect(
        (await cache.read(Uri.parse('https://example.com/9.ics')))!.etag,
        isNull,
      );
      await expectLater(
        cache.write(
          Uri.parse('https://example.com/large.ics'),
          CalendarCacheEntry(
            body: 'x' * (SqliteCalendarCacheStore.maxBodyCharacters + 1),
            fetchedAt: DateTime.utc(2026),
          ),
        ),
        throwsA(isA<StorageFailure>()),
      );
    },
  );
}
