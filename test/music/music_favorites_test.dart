import 'dart:convert';

import 'package:asasfans_next/features/backup/data/backup_codec.dart';
import 'package:asasfans_next/features/backup/data/sqlite_backup_repository.dart';
import 'package:asasfans_next/features/backup/domain/personal_backup.dart';
import 'package:asasfans_next/core/storage/local_database.dart';
import 'package:asasfans_next/core/storage/storage_failure.dart';
import 'package:asasfans_next/features/library/data/library_codec.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/backup_fixture.dart';
import '../helpers/sqlite_fixture.dart';

final _song = MusicTrack(
  id: '1999999999',
  date: DateTime(2026, 9, 17),
  title: '太聪明',
  members: const ['嘉然', '贝拉'],
  duration: const Duration(minutes: 4, seconds: 21),
  status: 'Live',
);

void main() {
  SqliteLibraryRepository library(MemoryLocalDatabase db) =>
      SqliteLibraryRepository(
        db,
        clock: () => DateTime.utc(2026, 10, 16),
        backgroundDecoding: false,
      );

  test('a kept song reads back whole and leaves on unkeep', () async {
    final db = MemoryLocalDatabase();
    final store = library(db);
    await store.setMusicFavorite(_song, true);
    await store.setMusicFavorite(_song, true);
    expect(await store.musicFavoriteIds(), {_song.id});
    final page = await store.musicFavoritePage();
    final kept = page.items.single.track;
    expect(
      [
        kept.id,
        kept.title,
        kept.members,
        kept.date,
        kept.duration,
        kept.isLive,
      ],
      [_song.id, _song.title, _song.members, _song.date, _song.duration, true],
    );
    await store.setMusicFavorite(_song, false);
    expect(await store.musicFavoriteIds(), isEmpty);
    expect((await store.musicFavorites()), isEmpty);
  });

  test('kept songs go through a backup and older files still read', () async {
    final source = MemoryLocalDatabase();
    await library(source).setMusicFavorite(_song, true);
    final bytes = await SqliteBackupRepository(
      source,
      onCommitted: () {},
    ).export();
    final root = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    expect(root['version'], BackupCodec.formatVersion);
    expect((root['data'] as Map)['music_favorites'], hasLength(1));

    final target = MemoryLocalDatabase();
    final backup = SqliteBackupRepository(target, onCommitted: () {});
    await backup.merge(await backup.inspect(bytes));
    expect(await library(target).musicFavoriteIds(), {_song.id});

    // A version 7 file has no kept songs, and reads as none.
    expect(
      BackupCodec.decode(downgradeBackup(bytes, 7)).tables['music_favorites'],
      isEmpty,
    );

    // A song id that is not the service's number is refused.
    final rows = (root['data'] as Map)['music_favorites'] as List;
    (rows.single as Map)['song_id'] = 'x';
    ((rows.single as Map)['snapshot'] as Map)['id'] = 'x';
    expect(
      () => BackupCodec.decode(utf8.encode(jsonEncode(root))),
      throwsA(isA<BackupFailure>()),
    );
  });

  test('a v12 store keeps its songs, and gives a signed-in account '
      'its copy', () async {
    final old = MemoryLocalDatabase.at(12);
    addTearDown(old.close);
    old.database
      ..execute('INSERT INTO music_favorites VALUES(?,?,?)', [
        _song.id,
        LibraryCodec.encodeSong(_song),
        5,
      ])
      ..execute(
        "INSERT INTO preferences VALUES('account.collections.initialized.a','true')",
      );
    SqliteExecutor.initialize(old.database);
    expect(old.database.userVersion, SqliteExecutor.schemaVersion);
    for (final owner in ['local', 'a']) {
      final store = SqliteLibraryRepository(
        old,
        owner: owner,
        backgroundDecoding: false,
      );
      expect((await store.musicFavoritePage()).items.single.track.id, _song.id);
      await store.close();
    }
    expect(
      old.database.select('SELECT owner,key,op FROM cloud_outbox').single,
      {'owner': 'a', 'key': 'song:${_song.id}', 'op': 'add'},
    );
  });

  test('a playlist holds each song once, in the order given', () async {
    final db = MemoryLocalDatabase();
    final store = library(db);
    MusicTrack song(int n) => MusicTrack(
      id: '$n',
      date: DateTime(2026, 9, 17),
      title: '歌$n',
      members: const ['乃琳'],
      duration: const Duration(minutes: 3),
      status: '',
    );
    final id = await store.createMusicPlaylist(' 夜里听 ', [song(1), song(1)]);
    expect(await store.addToMusicPlaylist(id, [song(1), song(2), song(3)]), 2);
    expect(await store.musicPlaylistsWith('2'), {id});
    await store.orderMusicPlaylist(id, ['3', '1']);
    await store.removeFromMusicPlaylist(id, '1');
    expect((await store.musicPlaylistTracks(id)).map((t) => t.id), ['3', '2']);
    final listed = (await store.musicPlaylists()).single;
    expect((listed.name, listed.count, listed.first?.id), ('夜里听', 2, '3'));

    // A playlist's bounds.
    await expectLater(
      store.addToMusicPlaylist(id, [
        for (var n = 10; n < 10 + MusicPlaylist.songLimit; n++) song(n),
      ]),
      throwsA(isA<StorageFailure>()),
    );
    await expectLater(
      store.createMusicPlaylist('名' * (MusicPlaylist.nameLimit + 1)),
      throwsA(isA<StorageFailure>()),
    );
    // Another owner sees none of it, and a guest queues nothing.
    final other = SqliteLibraryRepository(
      db,
      owner: 'a',
      backgroundDecoding: false,
    );
    expect(await other.musicPlaylists(), isEmpty);
    expect(db.database.select('SELECT 1 FROM cloud_outbox'), isEmpty);

    // Through a backup: a playlist new to the device arrives whole, one
    // already there keeps its own songs.
    final bytes = await SqliteBackupRepository(db, onCommitted: () {}).export();
    final target = MemoryLocalDatabase();
    final backup = SqliteBackupRepository(target, onCommitted: () {});
    await backup.merge(await backup.inspect(bytes));
    expect((await library(target).musicPlaylistTracks(id)).map((t) => t.id), [
      '3',
      '2',
    ]);
    await library(target).removeFromMusicPlaylist(id, '3');
    await backup.merge(await backup.inspect(bytes));
    expect((await library(target).musicPlaylistTracks(id)).single.id, '2');
    expect(
      BackupCodec.decode(downgradeBackup(bytes, 8)).tables['music_playlists'],
      isEmpty,
    );

    await store.deleteMusicPlaylist(id);
    expect(await store.musicPlaylists(), isEmpty);
    expect(await store.musicPlaylistTracks(id), isEmpty);
  });
}
