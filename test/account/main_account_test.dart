import 'dart:async';
import 'package:asasfans_next/features/account/application/main_account_controller.dart';
import 'package:asasfans_next/features/account/application/collection_sync_controller.dart';
import 'package:asasfans_next/features/account/data/main_account_api.dart';
import 'package:asasfans_next/features/account/domain/main_account.dart';
import 'package:asasfans_next/features/library/data/cloud_collections.dart';
import 'package:asasfans_next/features/library/data/cloud_music.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/core/domain/content_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asasfans_next/features/account/application/main_account_providers.dart';
import 'package:asasfans_next/features/account/presentation/main_account_page.dart';
import '../helpers/library_fixture.dart';
import '../helpers/account_fixture.dart';
import '../helpers/sqlite_fixture.dart';

const session = MainSession(
  'token',
  MainUser('a', 'alice', email: 'alice@example.com'),
);
const unbound = MainSession('token', MainUser('a', 'alice'));
const item = ContentSnapshot(
  identity: ContentIdentity(
    source: ContentSource.bilibiliDynamic,
    value: '123',
  ),
  title: '作品',
  body: '',
  authorName: '作者',
);

class FakeMainApi implements MainAccountApi {
  @override
  AccountPlaylists get playlists => throw UnimplementedError();
  bool expired = false;
  int revoked = 0;
  String? sentTo;
  MainSession issued = session;
  Completer<List<CloudFavorite>>? pull;
  @override
  Future<MainSession> login(String account, String password) async => issued;
  String? signupTo;
  @override
  Future<void> sendRegistrationCode(String email) async => signupTo = email;
  @override
  Future<MainSession> register(
    String username,
    String email,
    String code,
    String password,
  ) async {
    if (email != signupTo || code != '123456') {
      throw const MainAccountFailure('邮箱验证码不正确或已过期');
    }
    return MainSession('token', MainUser('a', username, email: email));
  }

  @override
  Future<void> sendEmailCode(
    String token,
    String email, {
    String? currentPassword,
  }) async => sentTo = email;
  @override
  Future<String> verifyEmail(String token, String code) async {
    if (code != '123456') throw const MainAccountFailure('验证码不正确或已过期');
    return sentTo!;
  }

  @override
  Future<void> requestPasswordReset(String account) async {}
  @override
  Future<void> confirmPasswordReset(
    String account,
    String code,
    String newPassword,
  ) async {}
  @override
  Future<MainUser> me(String token) async {
    if (expired) throw const MainAccountFailure('过期', expired: true);
    return issued.user;
  }

  @override
  Future<void> revoke(String token) async {
    revoked++;
    if (expired) throw const MainAccountFailure('过期', expired: true);
  }

  @override
  Future<Set<String>> push(
    String token,
    List<Map<String, Object?>> ops,
  ) async => {};
  @override
  Future<List<CloudFavorite>> favorites(String token) async =>
      pull == null ? [] : await pull!.future;

  final cloudSongs = <String, int>{};
  final songOps = <List<FmOp>>[];
  int _addedAt = 0;

  /// How many songs the account keeps before it refuses more.
  int songLimit = 10000;

  /// Runs before a batch is taken, as a listener acting meanwhile would.
  Future<void> Function(List<FmOp> ops)? beforeSongOps;

  @override
  Future<void> fmSyncFavorites(String token, List<FmOp> ops) async {
    await beforeSongOps?.call(ops);
    final adds = ops.where((op) => op.op == 'add').length;
    if (cloudSongs.length + adds > songLimit) {
      throw const MainAccountFailure('收藏的歌已达上限');
    }
    songOps.add(ops);
    for (final op in ops) {
      if (op.op == 'remove') {
        cloudSongs.remove(op.id);
      } else {
        cloudSongs[op.id] = ++_addedAt;
      }
    }
  }

  @override
  Future<List<FmEntry>> fmFavorites(String token) async =>
      [for (final entry in cloudSongs.entries) (id: entry.key, at: entry.value)]
        ..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<({List<FmEntry> items, bool historyEnabled})> fmRecent(
    String token,
  ) async => (items: <FmEntry>[], historyEnabled: true);
  @override
  Future<bool> fmRecord(String token, String id) async => true;
  @override
  Future<void> fmForget(String token, String id) async {}
  @override
  Future<void> fmForgetAll(String token) async {}
  @override
  Future<bool> fmKeepHistory(String token, bool enabled) async => enabled;
}

class _Performance extends Fake implements FmPerformance {
  _Performance(this.track);
  @override
  final MusicTrack track;
  @override
  String get id => track.id;
}

Future<FmLookup> emptyLookup(List<String> ids) async => const FmLookup({}, {});

void main() {
  testWidgets('a code sent to one address does not bind another typed '
      'after it', (tester) async {
    final api = FakeMainApi()..issued = unbound;
    final vault = MemoryMainAccountVault()..session = unbound;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          mainCredentialVaultProvider.overrideWith((ref) => vault),
          mainAccountApiProvider.overrideWithValue(api),
        ],
        child: const MaterialApp(home: MainAccountPage()),
      ),
    );
    await tester.pumpAndSettle();
    final email = find.widgetWithText(TextField, '邮箱');
    await tester.enterText(email, 'a@example.com');
    await tester.tap(find.text('发送验证码'));
    await tester.pumpAndSettle();
    expect(api.sentTo, 'a@example.com');
    expect(find.text('60 秒'), findsOneWidget);
    await tester.enterText(email, 'b@example.com');
    await tester.enterText(find.widgetWithText(TextField, '邮箱验证码'), '123456');
    await tester.tap(find.text('完成绑定'));
    await tester.pumpAndSettle();
    expect(find.text('邮箱已修改，请重新获取验证码'), findsOneWidget);
    expect(vault.session?.user.email, isNull);
  });

  test(
    'login imports visitor collections once and logout returns to visitor',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final local = SqliteLibraryRepository(db, backgroundDecoding: false);
      addTearDown(local.close);
      await local.setCollected(item, 'default', true);
      final api = FakeMainApi(), vault = MemoryMainAccountVault();
      final controller = MainAccountController(api, vault, db);
      addTearDown(controller.dispose);
      await controller.restore();
      var prompts = 0;
      Future<bool> choose(bool value) async {
        prompts++;
        return value;
      }

      expect(await controller.login('alice', 'pw', () => choose(true)), isTrue);
      expect(controller.session?.user.id, 'a');
      expect(vault.session?.token, 'token');
      expect((await CloudCollections(db, 'a').pending()).single['op'], 'add');
      expect(await controller.logout(), isTrue);
      expect(controller.session, isNull);
      expect(vault.session, isNull);
      expect(api.revoked, 1);
      await controller.login('alice', 'pw', () => choose(false));
      expect(prompts, 1);
    },
  );
  test('registration by email code switches collections at once', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    final api = FakeMainApi(), vault = MemoryMainAccountVault();
    final controller = MainAccountController(api, vault, db);
    addTearDown(controller.dispose);
    await controller.restore();
    expect(await controller.sendRegistrationCode('alice@example.com'), isTrue);
    expect(
      await controller.register(
        'alice',
        'alice@example.com',
        '000000',
        'pw',
        () async => false,
      ),
      isFalse,
    );
    expect(controller.error, contains('验证码'));
    expect(
      await controller.register(
        'alice',
        'alice@example.com',
        '123456',
        'pw',
        () async => false,
      ),
      isTrue,
    );
    expect(vault.session?.user.email, 'alice@example.com');
    expect(await CloudCollections(db, 'a').initialized(), isTrue);
  });
  test(
    'an account without email keeps the visitor library until it is verified',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      final api = FakeMainApi()..issued = unbound,
          vault = MemoryMainAccountVault();
      final controller = MainAccountController(api, vault, db);
      addTearDown(controller.dispose);
      await controller.restore();
      expect(await controller.login('alice', 'pw', () async => true), isTrue);
      expect(controller.session?.user.email, isNull);
      expect(await CloudCollections(db, 'a').initialized(), isFalse);
      expect(await controller.sendEmailCode('alice@example.com'), isTrue);
      expect(await controller.verifyEmail('000000', () async => true), isFalse);
      expect(controller.error, contains('验证码'));
      expect(await controller.verifyEmail('123456', () async => false), isTrue);
      expect(controller.session?.user.email, 'alice@example.com');
      expect(vault.session?.user.email, 'alice@example.com');
      expect(await CloudCollections(db, 'a').initialized(), isTrue);
    },
  );
  test('401 during sync removes credentials and selects visitor', () async {
    final db = MemoryLocalDatabase();
    addTearDown(db.close);
    await CloudCollections(db, 'a').initialize(importLocal: false);
    final api = FakeMainApi()..expired = true,
        vault = MemoryMainAccountVault()..session = session;
    final controller = MainAccountController(api, vault, db);
    addTearDown(controller.dispose);
    await controller.restore();
    final library = SqliteLibraryRepository(
      db,
      owner: 'a',
      backgroundDecoding: false,
    );
    addTearDown(library.close);
    final sync = CollectionSyncController(controller, db, library, emptyLookup);
    addTearDown(sync.dispose);
    await sync.sync();
    expect(controller.session, isNull);
    expect(vault.session, isNull);
    expect(controller.error, contains('重新登录'));
  });
  test(
    'a response from the previous account cannot modify collections after logout',
    () async {
      final db = MemoryLocalDatabase();
      addTearDown(db.close);
      await CloudCollections(db, 'a').initialize(importLocal: false);
      final api = FakeMainApi()..pull = Completer<List<CloudFavorite>>(),
          vault = MemoryMainAccountVault()..session = session;
      final controller = MainAccountController(api, vault, db);
      addTearDown(controller.dispose);
      await controller.restore();
      final library = SqliteLibraryRepository(
        db,
        owner: 'a',
        backgroundDecoding: false,
      );
      addTearDown(library.close);
      final sync = CollectionSyncController(
        controller,
        db,
        library,
        emptyLookup,
      );
      addTearDown(sync.dispose);
      final work = sync.sync();
      await Future<void>.delayed(Duration.zero);
      await controller.logout();
      api.pull!.complete([const CloudFavorite('bili:123', 1, item)]);
      await work;
      expect((await library.itemState(item.identity)).folderIds, isEmpty);
    },
  );

  group('kept songs', () {
    MusicTrack song(String id) => MusicTrack(
      id: id,
      date: DateTime(2026, 9, 17),
      title: '歌$id',
      members: const ['嘉然'],
      duration: const Duration(minutes: 4),
      status: 'Live',
    );

    const undated = MusicTrack(
      id: 'vtb:A000042',
      date: null,
      title: '发行版',
      members: ['嘉然'],
      duration: Duration.zero,
      status: '',
    );

    /// One device of account a, syncing through [api].
    Future<(SqliteLibraryRepository, CollectionSyncController)> device(
      FakeMainApi api, {
      Future<FmLookup> Function(List<String>) lookup = emptyLookup,
      bool importLocal = false,
      MemoryLocalDatabase? on,
    }) async {
      final db = on ?? MemoryLocalDatabase();
      addTearDown(db.close);
      await CloudCollections(db, 'a').initialize(importLocal: importLocal);
      final controller = MainAccountController(
        api,
        MemoryMainAccountVault()..session = session,
        db,
      );
      addTearDown(controller.dispose);
      await controller.restore();
      final library = SqliteLibraryRepository(
        db,
        owner: 'a',
        backgroundDecoding: false,
      );
      addTearDown(library.close);
      final sync = CollectionSyncController(controller, db, library, lookup);
      addTearDown(sync.dispose);
      return (library, sync);
    }

    test('another device gets the current radio snapshot', () async {
      final api = FakeMainApi();
      final (phone, phoneSync) = await device(api);
      final (desk, deskSync) = await device(
        api,
        lookup: (ids) async =>
            FmLookup({for (final id in ids) id: _Performance(song(id))}, {}),
      );
      await phone.setMusicFavorite(undated, true);
      await phoneSync.sync();
      expect(phoneSync.error, isNull);
      await deskSync.sync();
      expect(deskSync.error, isNull);
      final track = (await desk.musicFavorites()).single;
      expect((track.id, track.title), (undated.id, song(undated.id).title));
      await desk.setMusicFavorite(track, false);
      await deskSync.sync();
      await phoneSync.sync();
      expect(await phone.musicFavoriteIds(), isEmpty);
    });

    test('a new number replaces the old one on both sides', () async {
      final api = FakeMainApi();
      final (phone, sync) = await device(
        api,
        lookup: (ids) async =>
            FmLookup({ids.single: _Performance(song('2'))}, {}),
      );
      await phone.setMusicFavorite(song('1'), true);
      await sync.sync();
      expect(sync.error, isNull);
      expect(api.songOps.last, [(op: 'remove', id: '1'), (op: 'add', id: '2')]);
      expect(api.cloudSongs.keys, ['2']);
      expect((await phone.musicFavorites()).single.id, '2');
    });

    test('taking a song out while it is renumbered keeps it out', () async {
      final api = FakeMainApi();
      final (phone, sync) = await device(
        api,
        lookup: (ids) async =>
            FmLookup({for (final id in ids) id: _Performance(song('2'))}, {}),
      );
      await phone.setMusicFavorite(song('1'), true);
      api.beforeSongOps = (ops) async {
        if (ops.first.op == 'remove') {
          await phone.setMusicFavorite(song('1'), false);
        }
      };
      await sync.sync();
      expect(sync.error, isNull);
      expect(await phone.musicFavoriteIds(), isEmpty);
      await sync.sync();
      expect(api.cloudSongs, isEmpty);
    });

    test('removed songs keep a title; unknown ones stay online only', () async {
      final api = FakeMainApi()..cloudSongs.addAll({'1': 1, '2': 2});
      final (phone, sync) = await device(
        api,
        lookup: (_) async =>
            const FmLookup({}, {'1': FmRemoval('1', '旧歌', '下架')}),
      );
      await phone.setMusicFavorite(song('3'), true);
      await sync.sync();
      expect(sync.error, isNull);
      final track = (await phone.musicFavorites()).single;
      expect((track.id, track.title, track.date), ('1', '旧歌', null));
      expect(track.members, isEmpty);
      expect(track.duration, Duration.zero);
      expect(api.cloudSongs.keys, containsAll(['2', '3']));
    });

    test('a failed lookup leaves local favorites intact', () async {
      final api = FakeMainApi()..cloudSongs['1'] = 1;
      final (phone, sync) = await device(
        api,
        lookup: (ids) async {
          if (ids.contains('2')) throw StateError('offline');
          return FmLookup({'1': _Performance(song('1'))}, {});
        },
      );
      await sync.sync();
      expect(await phone.musicFavoriteIds(), {'1'});
      api.cloudSongs
        ..clear()
        ..['2'] = 2;
      await sync.sync();
      expect(sync.error, isNotNull);
      expect(await phone.musicFavoriteIds(), {'1'});
    });

    test(
      'guest songs move a batch at a time once the account takes them',
      () async {
        final db = MemoryLocalDatabase();
        final guest = SqliteLibraryRepository(db, backgroundDecoding: false);
        addTearDown(guest.close);
        await guest.setMusicFavorite(song('1'), true);
        await guest.setMusicFavorite(undated, true);
        final api = FakeMainApi();
        final (account, sync) = await device(
          api,
          importLocal: true,
          on: db,
          lookup: (ids) async => FmLookup({
            for (final id in ids)
              id: _Performance(id == undated.id ? undated : song(id)),
          }, {}),
        );
        expect(await account.musicFavoriteIds(), isEmpty);
        await sync.sync();
        expect(api.songOps, isEmpty);
        final songs = await account.guestMusicFavorites();
        expect(songs.map((track) => track.id), ['1', undated.id]);
        final adopted = [(songs.first.id, song('2')), (songs.last.id, undated)];
        api.songLimit = 1;
        final stopped = await sync.adoptGuestSongs(adopted);
        expect(stopped.moved, 0);
        expect(stopped.error, '合并中断：收藏的歌已达上限。已合并 0 首。');
        expect(await account.guestMusicFavorites(), hasLength(2));
        api.songLimit = 10000;
        expect(await sync.adoptGuestSongs(adopted), (moved: 2, error: null));
        expect(api.songOps.last, [
          (op: 'add', id: '2'),
          (op: 'add', id: undated.id),
        ]);
        expect(await guest.musicFavoriteIds(), isEmpty);
        expect(await account.musicFavoriteIds(), {'2', undated.id});
      },
    );
  });
}
