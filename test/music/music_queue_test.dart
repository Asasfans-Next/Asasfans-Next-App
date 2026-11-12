import 'dart:io';

import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_recent.dart';
import 'package:asasfans_next/features/music/data/music_recent_store.dart';
import 'package:asasfans_next/features/music/data/music_queue_store.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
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

    // What was written is what the next run reads.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final reread = MusicRecent(store);
    addTearDown(reread.dispose);
    await reread.load();
    expect(
      reread.plays.map((p) => p.track.id),
      recent.plays.map((p) => p.track.id),
    );
    recent.clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(file.existsSync(), isFalse);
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
}
