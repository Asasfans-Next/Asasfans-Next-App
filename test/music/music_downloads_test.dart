import 'dart:async';

import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

MusicTrack _song(String id) => MusicTrack(
  id: id,
  date: DateTime(2026, 10, 15),
  title: '歌$id',
  members: const ['嘉然'],
  duration: const Duration(minutes: 3),
  status: '完整',
);

/// Saves in memory; a song in [failing] fails as a dropped connection does
/// and will not be deleted, and [gate] holds each save until it completes.
class _Store extends MusicDownloadStore {
  _Store({this.failing = const {}}) : super(Dio(), () => throw StateError(''));
  Set<String> failing;
  final saved = <String>[];
  Completer<void>? gate;

  @override
  Future<List<MusicDownload>> list() async => const [];

  @override
  Future<void> delete(MusicDownload download) async {
    if (failing.contains(download.track.id)) throw StateError('in use');
    saved.remove(download.track.id);
  }

  @override
  Future<MusicDownload> save(
    MusicTrack track,
    MusicStream stream, {
    CancelToken? cancel,
    void Function(int received, int total)? onProgress,
  }) async {
    if (gate case final gate?) {
      await Future.any([gate.future, cancel!.whenCancel]);
    }
    // As Dio does, a request cancelled before or while it runs fails.
    if (cancel?.isCancelled ?? false) {
      throw DioException.requestCancelled(
        requestOptions: RequestOptions(),
        reason: null,
      );
    }
    if (failing.contains(track.id)) {
      throw DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'offline',
      );
    }
    saved.add(track.id);
    return MusicDownload(
      track: track,
      path: '/${track.id}.mp3',
      gain: 0,
      bytes: 4,
      savedAt: DateTime(2026, 11, 11),
    );
  }
}

/// The service serves every song but those in [missing]; [gate] holds
/// each answer, and once it opens the request fails if [offline].
class _Streams extends MusicStreamRepository {
  _Streams({this.missing = const {}}) : super(Dio());
  final Set<String> missing;
  Completer<void>? gate;
  var offline = false;
  final asked = <String>[];
  @override
  Future<MusicStream?> resolve(String id) async {
    asked.add(id);
    await gate?.future;
    if (offline) {
      throw DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'offline',
      );
    }
    return missing.contains(id)
        ? null
        : MusicStream(
            Uri.parse('https://example.com/$id.mp3'),
            0,
            DateTime(2100),
          );
  }

  @override
  void invalidate(String id) {}
}

void main() {
  test('download all saves the rest one by one and passes over missing '
      'songs', () async {
    final store = _Store();
    final downloads = MusicDownloads(store, _Streams(missing: {'2'}));
    addTearDown(downloads.dispose);
    await downloads.download(_song('1'));
    final problem = await downloads.downloadAll([
      for (final id in ['1', '2', '3', '4']) _song(id),
    ]);
    expect(store.saved, ['1', '3', '4']);
    expect(problem, '1 首暂时无法下载，已跳过');
    expect(downloads.batch, isNull);
  });

  test('a failed request stops the rest', () async {
    final store = _Store(failing: {'2'});
    final downloads = MusicDownloads(store, _Streams());
    addTearDown(downloads.dispose);
    final problem = await downloads.downloadAll([
      for (final id in ['1', '2', '3']) _song(id),
    ]);
    expect(store.saved, ['1']);
    expect(problem, '「歌2」下载失败，请检查网络');
  });

  test('cancelling stops the song under way and the rest', () async {
    final store = _Store()..gate = Completer<void>();
    final downloads = MusicDownloads(store, _Streams());
    addTearDown(downloads.dispose);
    final run = downloads.downloadAll([_song('1'), _song('2')]);
    await pumpEventQueue();
    expect(downloads.batch, (done: 0, total: 2));
    downloads.cancelAll();
    expect(await run, isNull);
    expect(store.saved, isEmpty);
    expect(downloads.batch, isNull);
    expect(downloads.of('1'), isNull);
  });

  test('a second tap while one runs does nothing', () async {
    final store = _Store()..gate = Completer<void>();
    final downloads = MusicDownloads(store, _Streams());
    addTearDown(downloads.dispose);
    final first = downloads.downloadAll([_song('1'), _song('2')]);
    expect(await downloads.downloadAll([_song('3')]), isNull);
    store.gate!.complete();
    expect(await first, isNull);
    expect(store.saved, ['1', '2']);
  });

  test('a request failing after cancel says nothing, and another run can '
      'start at once', () async {
    final store = _Store();
    final streams = _Streams()
      ..gate = Completer<void>()
      ..offline = true;
    final downloads = MusicDownloads(store, streams);
    addTearDown(downloads.dispose);
    final run = downloads.downloadAll([_song('1'), _song('2')]);
    await pumpEventQueue();
    downloads.cancelAll();
    final next = downloads.downloadAll([_song('3')]);
    streams
      ..offline = true
      ..gate!.complete();
    expect(await run, isNull);
    expect(await next, '「歌3」下载失败，请检查网络');
    expect(downloads.batch, isNull);
  });

  test('delete all removes every saved song it can', () async {
    final store = _Store();
    final downloads = MusicDownloads(store, _Streams());
    addTearDown(downloads.dispose);
    await downloads.downloadAll([_song('1'), _song('2'), _song('3')]);
    expect(downloads.items, hasLength(3));
    store.failing = {'2'};
    expect(await downloads.deleteAll(), '1 首删除失败');
    expect(downloads.items.map((item) => item.track.id), ['2']);
    expect(store.saved, ['2']);
  });

  test(
    'a run started again at once still saves the song it cancelled',
    () async {
      final store = _Store();
      final streams = _Streams()..gate = Completer<void>();
      final downloads = MusicDownloads(store, streams);
      addTearDown(downloads.dispose);
      final run = downloads.downloadAll([_song('1'), _song('2')]);
      await pumpEventQueue();
      downloads.cancelAll();
      final again = downloads.downloadAll([_song('1'), _song('2')]);
      streams.gate!.complete();
      expect(await run, isNull);
      expect(await again, isNull);
      expect(store.saved, ['1', '2']);
    },
  );

  test('cancelled while waiting for the song before it, a run asks for '
      'nothing more', () async {
    final store = _Store();
    final streams = _Streams()..gate = Completer<void>();
    final downloads = MusicDownloads(store, streams);
    addTearDown(downloads.dispose);
    final first = downloads.downloadAll([_song('1')]);
    await pumpEventQueue();
    downloads.cancelAll();
    final second = downloads.downloadAll([_song('1')]);
    await pumpEventQueue();
    downloads.cancelAll();
    streams.gate!.complete();
    expect(await first, isNull);
    expect(await second, isNull);
    expect(streams.asked, ['1']);
    expect(store.saved, isEmpty);
  });

  test('a second tap on one song waits, and a cancel stops both', () async {
    final store = _Store();
    final streams = _Streams()..gate = Completer<void>();
    final downloads = MusicDownloads(store, streams);
    addTearDown(downloads.dispose);
    final first = downloads.download(_song('1'));
    await pumpEventQueue();
    final second = downloads.download(_song('1'));
    downloads.cancel('1');
    streams.gate!.complete();
    expect(await first, isNull);
    expect(await second, isNull);
    expect(streams.asked, ['1']);
    expect(store.saved, isEmpty);
    // Asked again after that, it downloads.
    expect(await downloads.download(_song('1')), isNull);
    expect(store.saved, ['1']);
  });
}
