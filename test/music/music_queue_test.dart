import 'dart:io';

import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:audio_service/audio_service.dart';
import 'package:asasfans_next/features/music/application/music_recent.dart';
import 'package:asasfans_next/features/music/data/music_recent_store.dart';
import 'package:asasfans_next/features/music/data/music_queue_store.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
import 'package:asasfans_next/features/music/presentation/music_widgets.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MusicTrack _song(String id) => MusicTrack(
  id: id,
  date: DateTime(2026, 9, 22),
  title: '歌$id',
  members: const ['嘉然'],
  duration: const Duration(minutes: 4),
  status: '完整',
);

/// Reads nothing and cannot remove its file, as a folder without the right
/// to delete would.
class _FailingRecentStore extends MusicRecentStore {
  _FailingRecentStore() : super(() async => File('/nonexistent/recent.json'));
  @override
  Future<List<MusicPlay>> read() async => const [];
  @override
  Future<void> write(List<MusicPlay> plays) async {
    if (plays.isEmpty) throw const FileSystemException('cannot delete');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the last queue comes back paused where it stopped', () async {
    final dir = await Directory.systemTemp.createTemp('asasfans-queue-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/music_queue.json');
    final store = MusicQueueStore(() async => file);
    expect(await store.read(), isNull);

    await store.write([_song('1'), _song('2')], 1, const Duration(seconds: 42));
    final saved = (await store.read())!;
    expect(saved.tracks.map((t) => t.title), ['歌1', '歌2']);
    expect(saved.index, 1);
    expect(saved.at, const Duration(seconds: 42));

    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    handler.restore(saved.tracks, index: saved.index, at: saved.at);
    expect(handler.current?.id, '2');
    expect(handler.playing, isFalse);
    expect(handler.position, const Duration(seconds: 42));
    // Dragging before anything plays moves where play will start.
    await handler.seek(const Duration(seconds: 7));
    expect(handler.position, const Duration(seconds: 7));
    // A queue chosen in this run is never replaced by a late restore.
    handler.restore([_song('3')], index: 0);
    expect(handler.tracks.map((t) => t.id), ['1', '2']);

    await handler.clear();
    expect(handler.current, isNull);
    expect(handler.position, Duration.zero);
    await store.write(handler.tracks, handler.index, handler.position);
    expect(file.existsSync(), isFalse);

    // A file read late does not bring back a queue cleared meanwhile.
    final late = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(late.dispose);
    await late.clear();
    late.restore(saved.tracks, index: saved.index, at: saved.at);
    expect(late.current, isNull);
  });

  testWidgets('the sleep timer runs out once and can wait for the song', (
    tester,
  ) async {
    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    handler.restore([_song('1')], index: 0);
    handler.setSleepTimer(const Duration(minutes: 15));
    expect(handler.sleepAt, isNotNull);
    await tester.pump(const Duration(minutes: 14));
    expect(handler.sleepAt, isNotNull);
    await tester.pump(const Duration(minutes: 1));
    expect(handler.sleepAt, isNull);

    handler.setSleepTimer(null, afterSong: true);
    expect((handler.sleepAt, handler.sleepAfterSong), (null, true));
    handler.setSleepTimer(const Duration(minutes: 30));
    expect(handler.sleepAfterSong, isFalse);
    handler.setSleepTimer(null);
    expect((handler.sleepAt, handler.sleepAfterSong), (null, false));
  });

  test('recent plays keep each song once, newest first, across runs', () async {
    final dir = await Directory.systemTemp.createTemp('asasfans-recent-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/music_recent.json');
    final store = MusicRecentStore(() async => file);
    await store.write([
      (track: _song('9'), playedAt: DateTime.utc(2026, 9, 1)),
      (track: _song('1'), playedAt: DateTime.utc(2026, 8, 1)),
    ]);

    var tick = 0;
    final recent = MusicRecent(
      store,
      now: () => DateTime.utc(2026, 9, 2).add(Duration(minutes: tick++)),
    );
    addTearDown(recent.dispose);
    // A play before the file is read still lands on top of it.
    recent.add(_song('1'));
    await recent.load();
    recent.add(_song('2'));
    expect(recent.plays.map((p) => p.track.id), ['2', '1', '9']);
    for (var i = 0; i < MusicRecent.limit + 5; i++) {
      recent.add(_song('${100 + i}'));
    }
    expect(recent.plays, hasLength(MusicRecent.limit));
    expect(recent.plays.first.track.id, '${100 + MusicRecent.limit + 4}');

    // What was written is what the next run reads. The writes queue one
    // after another; under a loaded machine they take a while to land.
    final newest = recent.plays.first.track.id;
    for (var i = 0; i < 40; i++) {
      final saved = await store.read();
      if (saved.isNotEmpty && saved.first.track.id == newest) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final reread = MusicRecent(store);
    addTearDown(reread.dispose);
    await reread.load();
    expect(
      reread.plays.map((p) => p.track.id),
      recent.plays.map((p) => p.track.id),
    );
    await recent.clear();
    expect(file.existsSync(), isFalse);
    expect(recent.plays, isEmpty);
  });

  test(
    'a song that starts while the list is cleared is all that stays',
    () async {
      final dir = await Directory.systemTemp.createTemp('asasfans-recent-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/music_recent.json');
      final store = MusicRecentStore(() async => file);
      await store.write([
        (track: _song('9'), playedAt: DateTime.utc(2026, 9, 1)),
      ]);
      final recent = MusicRecent(store);
      addTearDown(recent.dispose);
      await recent.load();
      final clearing = recent.clear();
      recent.add(_song('2'));
      await clearing;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(recent.plays.map((p) => p.track.id), ['2']);
      final reread = MusicRecent(store);
      addTearDown(reread.dispose);
      await reread.load();
      expect(reread.plays.map((p) => p.track.id), ['2']);
    },
  );

  test('a list that cannot be removed stays as it was', () async {
    final recent = MusicRecent(_FailingRecentStore());
    addTearDown(recent.dispose);
    await recent.load();
    recent.add(_song('1'));
    await expectLater(recent.clear(), throwsA(isA<FileSystemException>()));
    expect(recent.plays.map((p) => p.track.id), ['1']);
  });

  test(
    'removing a single recent play persists and rolls back on failure',
    () async {
      final dir = await Directory.systemTemp.createTemp('asasfans-recent-one-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/music_recent.json');
      final store = MusicRecentStore(() async => file);
      final recent = MusicRecent(store);
      addTearDown(recent.dispose);
      await recent.load();
      recent.add(_song('1'));
      recent.add(_song('2'));
      recent.add(_song('3'));
      await recent.remove('2');
      expect(recent.plays.map((p) => p.track.id), ['3', '1']);

      final reread = MusicRecent(store);
      addTearDown(reread.dispose);
      await reread.load();
      expect(reread.plays.map((p) => p.track.id), ['3', '1']);

      // When removing the last entry fails to delete the file, it rolls back.
      final failing = MusicRecent(_FailingRecentStore());
      addTearDown(failing.dispose);
      await failing.load();
      failing.add(_song('1'));
      await expectLater(
        failing.remove('1'),
        throwsA(isA<FileSystemException>()),
      );
      expect(failing.plays.map((p) => p.track.id), ['1']);
    },
  );

  test('a damaged saved queue is ignored', () async {
    final dir = await Directory.systemTemp.createTemp('asasfans-queue-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/music_queue.json');
    final store = MusicQueueStore(() async => file);
    for (final text in [
      'not json',
      '{"v":1,"index":3,"positionMs":0,"tracks":[]}',
      '{"v":2,"index":0,"positionMs":0,"tracks":[]}',
      '{"v":1,"index":0,"positionMs":0,"tracks":[{"id":"x"}]}',
    ]) {
      file.writeAsStringSync(text);
      expect(await store.read(), isNull, reason: text);
    }
  });

  test(
    'a dragged song moves in the play order, the current one kept',
    () async {
      final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
      addTearDown(handler.dispose);
      handler.restore([
        for (final id in '12345'.split('')) _song(id),
      ], index: 2);
      List<String> ids() => [
        for (final i in handler.playOrder) handler.tracks[i].id,
      ];
      final revision = handler.queueRevision;
      handler.moveInQueue(4, 0);
      expect(ids(), ['5', '1', '2', '3', '4']);
      expect(handler.current?.id, '3');
      expect(handler.queueRevision, greaterThan(revision));
      handler.moveInQueue(3, 0);
      expect(ids(), ['3', '5', '1', '2', '4']);
      expect(handler.current?.id, '3');
      handler.moveInQueue(0, 4);
      expect(ids(), ['5', '1', '2', '4', '3']);
      expect(handler.index, 4);

      // Shuffled, only that order moves; the queue itself stays as it was.
      await handler.setShuffleMode(AudioServiceShuffleMode.all);
      final shuffled = ids();
      handler.moveInQueue(0, 4);
      expect(ids(), [...shuffled.skip(1), shuffled.first]);
      expect(handler.current?.id, '3');
      await handler.setShuffleMode(AudioServiceShuffleMode.none);
      expect(ids(), ['5', '1', '2', '4', '3']);
    },
  );

  testWidgets('the queue list moves a song by its handle', (tester) async {
    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    handler.restore([for (final id in '123'.split('')) _song(id)], index: 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: handler,
            builder: (context, _) => MusicQueue(handler: handler),
          ),
        ),
      ),
    );
    final handle = find.byIcon(AppIcons.dragHandle).first;
    final row = tester.getSize(
      find.ancestor(of: handle, matching: find.byType(Material)).first,
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    // Past the last row, in small steps as a finger moves.
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(Offset(0, row.height * 3 / 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(handler.tracks.map((t) => t.id), ['2', '3', '1']);
    expect(handler.current?.id, '1');
  });

  testWidgets('a long queue opens on the song playing', (tester) async {
    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    handler.restore([for (var i = 0; i < 120; i++) _song('$i')], index: 90);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: handler,
            builder: (context, _) => MusicQueue(handler: handler),
          ),
        ),
      ),
    );
    await tester.pump();
    final view = tester.getRect(find.byType(MusicQueue));
    final playing = tester.getRect(find.text('歌90'));
    final before = tester.getRect(find.text('歌89'));
    expect(view.contains(playing.center), isTrue);
    expect(view.contains(before.center), isTrue);
    expect(before.top, lessThan(view.top + playing.height * 2));
  });
}
