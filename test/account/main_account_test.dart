import 'dart:async';
import 'package:asasfans_next/features/account/application/main_account_controller.dart';
import 'package:asasfans_next/features/account/application/collection_sync_controller.dart';
import 'package:asasfans_next/features/account/data/main_account_api.dart';
import 'package:asasfans_next/features/account/domain/main_account.dart';
import 'package:asasfans_next/features/library/data/cloud_collections.dart';
import 'package:asasfans_next/features/library/data/cloud_music.dart';
import 'package:asasfans_next/features/library/data/sqlite_library_repository.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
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

  /// The account's kept songs, changed as a client asks.
  final cloudSongs = <String, CloudSong>{};
  final songOps = <Map<String, Object?>>[];
  @override
  Future<void> pushSongs(String token, List<Map<String, Object?>> ops) async {
    songOps.addAll(ops);
    for (final op in ops) {
      if (op['op'] == 'remove') {
        cloudSongs.remove(op['id']);
      } else {
        final track = cloudTrack(op['song']);
        cloudSongs[track.id] = CloudSong(
          track,
          DateTime.parse(op['addedAt']! as String).millisecondsSinceEpoch,
        );
      }
    }
  }

  @override
  Future<List<CloudSong>> songs(String token) async => [...cloudSongs.values];
}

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
    final sync = CollectionSyncController(controller, db, library);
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
      final sync = CollectionSyncController(controller, db, library);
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
      id: '42',
      date: null,
      title: '发行版',
      members: ['嘉然'],
      duration: Duration.zero,
      status: '',
    );

    /// One device of account a, syncing through [api].
    Future<(SqliteLibraryRepository, CollectionSyncController)> device(
      FakeMainApi api, {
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
      final sync = CollectionSyncController(controller, db, library);
      addTearDown(sync.dispose);
      return (library, sync);
    }

    test('travel between two devices of one account', () async {
      final api = FakeMainApi();
      final (phone, phoneSync) = await device(api);
      final (desk, deskSync) = await device(api);
      await phone.setMusicFavorite(song('1'), true);
      await phoneSync.sync();
      expect(phoneSync.error, isNull);
      expect(api.cloudSongs.keys, ['1']);

      await deskSync.sync();
      expect(await desk.musicFavoriteIds(), {'1'});
      await desk.setMusicFavorite(song('1'), false);
      await deskSync.sync();
      await phoneSync.sync();
      expect(await phone.musicFavoriteIds(), isEmpty);
    });

    test(
      'six-field replies preserve radio snapshots for the same id',
      () async {
        final api = FakeMainApi();
        final (phone, sync) = await device(api);
        final rich = MusicTrack(
          id: '7',
          date: DateTime(2026, 9, 17),
          title: '现场',
          members: const ['嘉然'],
          duration: Duration.zero,
          status: '',
          workId: 'w_7',
          frame: 'f-7',
        );
        await phone.setMusicFavorite(rich, true);
        await sync.sync();
        expect(sync.error, isNull);
        final track = (await phone.musicFavorites()).single;
        expect((track.id, track.workId, track.frame), ('7', 'w_7', 'f-7'));
      },
    );

    test('a guest brings songs into the account once', () async {
      final db = MemoryLocalDatabase();
      final guest = SqliteLibraryRepository(db, backgroundDecoding: false);
      addTearDown(guest.close);
      await guest.setMusicFavorite(song('1'), true);
      await guest.setMusicFavorite(undated, true);
      final api = FakeMainApi();
      final (account, sync) = await device(api, importLocal: true, on: db);
      await sync.sync();
      expect(sync.error, isNull);
      expect(await account.musicFavoriteIds(), {'1', undated.id});
      expect(api.cloudSongs.keys, ['1']);
      // The guest's own copy stays for when nobody is signed in.
      await account.setMusicFavorite(song('1'), false);
      expect(await guest.musicFavoriteIds(), {'1', undated.id});
    });

    test('a song that cannot be synced stays on the device', () async {
      final api = FakeMainApi();
      final db = MemoryLocalDatabase();
      final (phone, sync) = await device(api, on: db);
      await phone.setMusicFavorite(song('0123'), true);
      await phone.setMusicFavorite(undated, true);
      await phone.setMusicFavorite(
        MusicTrack(
          id: '7',
          date: DateTime(2026, 9, 17),
          title: '长' * 300,
          members: const ['嘉然'],
          duration: const Duration(minutes: 4),
          status: '',
        ),
        true,
      );
      await sync.sync();
      expect(sync.error, isNull);
      expect(await phone.musicFavoriteIds(), {'0123', undated.id, '7'});
      expect(api.cloudSongs.keys, ['7']);
      expect(api.cloudSongs['7']!.track.title, hasLength(200));
      await phone.setMusicFavorite(undated, false);
      expect(await CloudMusic(db, 'a').pending('song'), isEmpty);
    });
  });
}
