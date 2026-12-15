import 'dart:io';

import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the last queue comes back paused where it stopped', () async {
    final dir = await Directory.systemTemp.createTemp('asasfans-queue-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/music_queue.json');
    final store = MusicQueueStore(() async => file);
    expect(await store.read(), isNull);

    await store.write([_song('1'), _song('2')], 1, const Duration(seconds: 42));
    expect((await store.read())!.played, isEmpty);
    expect((await store.read())!.fromReplay, isFalse);
    await store.write(
      [_song('1'), _song('2')],
      1,
      const Duration(seconds: 42),
      played: ['2', 'missing', '1'],
      fromReplay: true,
    );
    final saved = (await store.read())!;
    expect(saved.played, ['2', '1']);
    expect(saved.fromReplay, isTrue);
    expect(saved.tracks.map((t) => t.title), ['歌1', '歌2']);
    expect(saved.index, 1);
    expect(saved.at, const Duration(seconds: 42));

    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    handler.restore(
      saved.tracks,
      index: saved.index,
      at: saved.at,
      played: saved.played,
      fromReplay: saved.fromReplay,
    );
    expect(handler.played.map((t) => t.id), ['1']);
    expect(handler.fromReplay, isTrue);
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

  test('adding and moving songs keeps the selection paused', () async {
    final handler = MusicAudioHandler(MusicStreamRepository(Dio()));
    addTearDown(handler.dispose);
    await handler.playNext(_song('1'));
    expect(handler.current?.id, '1');
    expect(handler.playing, isFalse);
    await handler.addToQueue(_song('2'));
    await handler.addToQueue(_song('2'));
    await handler.playNext(_song('3'));
    expect(handler.tracks.map((s) => s.id), ['1', '3', '2']);
    await handler.playNext(_song('2'));
    expect(handler.tracks.map((s) => s.id), ['1', '2', '3']);
    await handler.clear();
    await handler.addToQueue(_song('4'));
    expect(handler.current?.id, '4');
    expect(handler.playing, isFalse);
  });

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
      List<String> ids() => [for (final song in handler.tracks) song.id];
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

      handler.setPlayMode(MusicPlayMode.shuffle);
      final shuffled = ids();
      handler.moveInQueue(0, 4);
      expect(ids(), [...shuffled.skip(1), shuffled.first]);
      expect(handler.current?.id, '3');
      handler.setPlayMode(MusicPlayMode.list);
      expect(ids(), ['1', '2', '4', '3', '5']);
    },
  );

  testWidgets('接下来 moves a song by its handle', (tester) async {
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
    expect(handler.tracks.map((t) => t.id), ['1', '3', '2']);
    expect(handler.current?.id, '1');
  });

  testWidgets('a long queue opens on the song playing, then what is next', (
    tester,
  ) async {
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
    final next = tester.getRect(find.text('歌91'));
    expect(view.contains(playing.center), isTrue);
    expect(tester.getRect(find.text('正在播放')).top, lessThan(playing.top));
    expect(tester.getRect(find.text('接下来')).top, lessThan(next.top));
    expect(playing.top, lessThan(next.top));
    // Songs before it that were never played are not listed.
    expect(find.text('歌89'), findsNothing);
  });
}
