import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_downloads.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_download_store.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// AudioService initializes its transitive artwork-cache plugin in this test.
// ignore: depend_on_referenced_packages
import 'package:sqflite/sqflite.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.responses);
  final List<ResponseBody> responses;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return responses.removeAt(0);
  }

  @override
  void close({bool force = false}) {}
}

class _StreamsFixture extends MusicStreamRepository {
  _StreamsFixture() : super(Dio());
  List<String> prefetched = [];

  @override
  Future<void> prefetch(Iterable<String> ids) async {
    prefetched = ids.toList();
  }

  final resolved = <String>[];
  List<MusicSource>? choices;
  final lookedUp = <String>[];
  @override
  Future<List<MusicSource>> sources(String id) async {
    lookedUp.add(id);
    return choices ?? [MusicSource(MusicSourceKind.netease, neteaseId: id)];
  }

  /// Holds each request until completed; [reached] says one is waiting.
  Completer<void>? gate;
  Completer<void>? reached;

  @override
  Future<MusicStream?> resolveSource(MusicSource source) async {
    final id = source.neteaseId ?? source.kind.name;
    resolved.add(id);
    reached?.complete();
    reached = null;
    if (gate case final gate?) await gate.future;
    return MusicStream(
      Uri.parse('https://example.com/$id.mp3'),
      0,
      DateTime(2100),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('playback modes, queue edits, completion and source recovery', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void mock(String name, Future<Object?> Function(MethodCall) callback) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, callback);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    var events = '';
    var failNext = false;
    final loads = <Map<Object?, Object?>>[];
    final cache = await Directory.systemTemp.createTemp('asasfans-queue-');
    addTearDown(() => cache.delete(recursive: true));
    mock('plugins.flutter.io/path_provider', (_) async => cache.path);
    databaseFactory = databaseFactorySqflitePlugin;
    mock(
      'com.tekartik.sqflite',
      (call) async => switch (call.method) {
        'getDatabasesPath' => cache.path,
        'openDatabase' => {'id': 1},
        'query' =>
          (call.arguments as Map<Object?, Object?>)['sql'] ==
                  'PRAGMA user_version'
              ? [
                  {'user_version': 3},
                ]
              : <Map<String, Object?>>[],
        _ => null,
      },
    );
    Future<void> emit(int state) async {
      await messenger.handlePlatformMessage(
        events,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'processingState': state,
          'updatePosition': 0,
          'updateTime': DateTime.now().millisecondsSinceEpoch,
          'bufferedPosition': 0,
          'duration': 180000000,
          'currentIndex': 0,
        }),
        (_) {},
      );
    }

    mock('com.ryanheise.audio_session', (_) async => null);
    mock('com.ryanheise.audio_service.client.methods', (_) async => null);
    mock('com.ryanheise.audio_service.handler.methods', (_) async => null);
    mock('com.ryanheise.just_audio.methods', (call) async {
      if (call.method == 'init') {
        final id = (call.arguments as Map<Object?, Object?>)['id'];
        events = 'com.ryanheise.just_audio.events.$id';
        mock(events, (_) async => null);
        mock('com.ryanheise.just_audio.data.$id', (_) async => null);
        mock('com.ryanheise.just_audio.methods.$id', (call) async {
          if (call.method == 'seek' &&
              (call.arguments as Map)['position'] == 0) {
            await emit(3);
          }
          if (call.method == 'load') {
            loads.add(call.arguments as Map<Object?, Object?>);
            if (failNext) {
              failNext = false;
              throw PlatformException(code: '1', message: 'unavailable');
            }
            await emit(3); // ready
            return {'duration': 180000000};
          }
          return <String, Object?>{};
        });
      }
      return <String, Object?>{};
    });
    final streams = _StreamsFixture();
    final saved = <String, MusicDownload>{};
    late final MusicAudioHandler handler;
    handler = MusicAudioHandler(
      streams,
      offline: (id) => saved[id],
      onPlayModeRequest: (mode) async => handler.setPlayMode(mode),
    );
    final songs = List.generate(
      8,
      (i) => MusicTrack(
        id: '$i',
        title: 'song $i',
        members: const ['嘉然'],
        date: DateTime(2026, 10, 15),
        duration: const Duration(minutes: 3),
        status: '完整',
      ),
    );
    await handler.playTracks(
      [songs[0], songs[1], songs[0], songs[2]],
      start: 2,
      fromReplay: true,
    );
    expect(handler.tracks, songs.take(3));
    expect(handler.index, 0);
    expect(handler.fromReplay, isTrue);
    await handler.skipToPrevious();
    expect(handler.index, 2);
    expect(handler.played, [songs[0]]);
    await handler.skipToNext();
    expect(handler.played, [songs[2]]);
    await handler.playPerformance(songs[3]);
    expect(handler.tracks, [songs[0], songs[3], songs[1], songs[2]]);
    expect(handler.current, songs[3]);
    await handler.playPerformance(songs[1]);
    expect(handler.index, 2);
    await handler.playNext(songs[0]);
    expect(handler.current, songs[1]);
    expect(handler.tracks, [songs[3], songs[1], songs[0], songs[2]]);
    expect(handler.played, [songs[3], songs[0], songs[2]]);
    await handler.removeTrack(0);
    expect(handler.played, [songs[0], songs[2]]);
    await handler.pause();
    await handler.removeTrack(handler.index);
    expect(handler.current, songs[0]);
    expect(handler.playing, isFalse);
    expect(handler.message, isNull);

    // A song removed while it loads, paused meanwhile, hands its play on.
    final gate = streams.gate = Completer<void>();
    final reached = streams.reached = Completer<void>();
    final skipping = handler.skipToQueueItem(handler.index == 0 ? 1 : 0);
    await reached.future;
    expect(handler.playing, isFalse);
    final removing = handler.removeTrack(handler.index);
    streams.gate = null;
    gate.complete();
    await skipping;
    await removing;
    expect(handler.playing, isTrue);

    await handler.playTracks([...songs, ...songs], shuffle: true);
    expect(handler.tracks.toSet(), songs.toSet());
    expect(handler.index, 0);
    expect(handler.playMode, MusicPlayMode.list);
    expect(handler.fromReplay, isFalse);
    expect(handler.played, isEmpty);

    Future<void> finish() async {
      await emit(4);
      await Future<void>.delayed(Duration.zero);
    }

    await finish();
    expect(handler.index, 1);
    await handler.skipToQueueItem(7);
    await finish();
    expect(handler.index, 0);
    handler.setListEnd(MusicListEnd.stop);
    await handler.skipToPrevious();
    await finish();
    expect(handler.index, 7);
    expect(handler.position, Duration.zero);
    expect(handler.playing, isFalse);
    await handler.skipToNext();
    expect(handler.index, 0);
    await handler.setRepeatMode(AudioServiceRepeatMode.one);
    expect(handler.playbackState.value.repeatMode, AudioServiceRepeatMode.one);
    await finish();
    expect(handler.index, 0);
    expect(handler.playing, isTrue);
    await handler.skipToNext();
    expect(handler.index, 1);
    await handler.setShuffleMode(AudioServiceShuffleMode.all);
    expect(
      handler.playbackState.value.shuffleMode,
      AudioServiceShuffleMode.all,
    );
    expect(handler.playbackState.value.repeatMode, AudioServiceRepeatMode.none);
    final visited = {handler.index};
    await finish();
    expect(visited.add(handler.index), isTrue);
    while (visited.length < songs.length) {
      await handler.skipToNext();
      expect(visited.add(handler.index), isTrue);
    }
    final last = handler.index;
    await handler.skipToNext();
    expect(handler.index, isNot(last));
    final previous = (handler.index - 1) % songs.length;
    await handler.skipToPrevious();
    expect(handler.index, previous);
    await handler.setShuffleMode(AudioServiceShuffleMode.none);
    expect(handler.playMode, MusicPlayMode.list);
    await handler.playTracks([songs.first]);
    await finish();
    expect(handler.playing, isTrue);
    expect(handler.hasNext, isFalse);
    expect(handler.hasPrevious, isFalse);
    final large = List.generate(
      250,
      (i) => MusicTrack(
        id: 'large$i',
        title: 'song',
        members: const [],
        date: null,
        duration: Duration.zero,
        status: '完整',
      ),
    );
    await handler.playTracks(large, shuffle: true);
    expect(handler.tracks, hasLength(200));
    await handler.addToQueue(songs.first);
    expect(handler.tracks, hasLength(200));
    expect(handler.message, '队列已满（最多 200 首）');

    streams.choices = const [];
    await handler.playTracks(songs, start: 1);
    expect(handler.failure, '这首歌暂无可播音源');
    expect(handler.index, 1);
    expect(handler.playing, isFalse);
    streams.choices = const [MusicSource(MusicSourceKind.bilibili)];
    failNext = true;
    await handler.retry();
    expect(handler.failure, '音频加载失败，请重试或切换下一首');
    expect(handler.index, 1);
    await handler.play();
    expect(handler.failure, isNull);
    expect(handler.playing, isTrue);
    expect(handler.current, songs[1]);

    // AudioService is initialized once per process.
    streams.choices = const [
      MusicSource(MusicSourceKind.studio, neteaseId: '11'),
      MusicSource(
        MusicSourceKind.netease,
        neteaseId: '12',
        start: Duration(seconds: 7),
        end: Duration(seconds: 47),
      ),
    ];
    failNext = true;
    loads.clear();
    await handler.playTracks(songs);
    expect(handler.index, 0);
    expect(loads, hasLength(2));
    expect(handler.source, MusicSourceKind.netease);
    expect(handler.lyricsTiming, (
      source: 'netease',
      start: const Duration(seconds: 7),
    ));
    expect(handler.duration, const Duration(seconds: 40));
    expect(loads.last['audioSource'].toString(), contains('clipping'));
    await handler.pause();
    await handler.seek(const Duration(seconds: 9));
    await handler.useSource(MusicSourceKind.studio);
    expect(handler.source, MusicSourceKind.studio);
    expect(handler.playing, isFalse);
    expect(loads.last['initialPosition'], 9000000);
    for (final song in songs) {
      saved[song.id] = MusicDownload(
        track: song,
        path: '/audio/${song.id}.m4a',
        gain: 0,
        bytes: 4,
        savedAt: DateTime(2026),
        source: const MusicSource(
          MusicSourceKind.bilibili,
          start: Duration(seconds: 5),
          end: Duration(seconds: 25),
        ),
      );
    }
    streams.lookedUp.clear();
    await handler.playTracks(songs);
    expect(streams.lookedUp, isEmpty);
    expect(handler.source, MusicSourceKind.bilibili);
    expect(handler.duration, const Duration(seconds: 20));
    expect(loads.last['audioSource'].toString(), contains('file:'));
    await handler.stop();
    handler.dispose();
    streams.dio.close();
    await DefaultCacheManager().getFileFromCache('unused');
    await DefaultCacheManager().dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test('removing the song of a queue put back from the last run opens '
      'nothing', () async {
    final streams = _StreamsFixture();
    final handler = MusicAudioHandler(streams);
    final songs = List.generate(
      3,
      (i) => MusicTrack(
        id: '$i',
        title: 'song $i',
        members: const ['嘉然'],
        date: DateTime(2026, 10, 15),
        duration: const Duration(minutes: 3),
        status: '完整',
      ),
    );
    handler.restore(songs, index: 1, at: const Duration(seconds: 30));
    await handler.removeTrack(1);
    expect(handler.current, songs[2]);
    expect(handler.position, Duration.zero);
    expect(handler.playing, isFalse);
    expect(handler.mediaItem.value?.id, '2');
    // No player and no stream until 播放 is pressed.
    expect(streams.resolved, isEmpty);
    expect(handler.message, isNull);
    handler.dispose();
    streams.dio.close();
  });

  test(
    'source order follows preference, timed lyrics and replay priority',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      final api = AsfmApi(dio, root: Uri.parse('https://fm.test/'));
      final repo = MusicStreamRepository(dio, api: api);
      final requests = <String>[];
      final pending = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            final id = options.uri.pathSegments.last;
            final source = options.uri.queryParameters['source'];
            if (source != null) {
              requests.add(source);
              if (id == 'slow') await pending.future;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                data: source == null
                    ? {
                        'id': id,
                        'workId': 'w',
                        'title': '歌',
                        'versionType': 'live_replay',
                        'hasLyrics': true,
                      }
                    : {
                        'lrcText': '[00:01.00]歌',
                        'hasLiveTimeline': true,
                        'audioSourceKind': 'bilibili',
                      },
              ),
            );
          },
        ),
      );
      final choices = MusicSourceKind.values
          .map((k) => MusicSource(k))
          .toList();
      Future<List<String>> order(
        String id,
        MusicSourcePreference pref, {
        bool replay = false,
      }) async => (await repo.playbackSources(
        id,
        choices,
        pref,
        fromReplay: replay,
      )).map((s) => s.kind.name).toList();
      await api.song('fast');
      const studio = ['studio', 'netease', 'bilibili', 'replay'];
      expect(await order('fast', MusicSourcePreference.studio), studio);
      expect(await order('fast', MusicSourcePreference.live), [
        'netease',
        'bilibili',
        'replay',
        'studio',
      ]);
      expect(await order('fast', MusicSourcePreference.lyrics), [
        'bilibili',
        'replay',
        'studio',
        'netease',
      ]);
      expect(await order('fast', MusicSourcePreference.lyrics, replay: true), [
        'replay',
        'bilibili',
        'studio',
        'netease',
      ]);
      expect(requests, ['netease_studio', 'netease', 'bilibili']);
      await api.song('slow');
      expect(await order('slow', MusicSourcePreference.lyrics), studio);
      expect(requests, hasLength(6));
      pending.complete();
      expect(await order('slow', MusicSourcePreference.lyrics), studio);
    },
  );

  test(
    'radio sources use healthy audio and single-range replay groups',
    () async {
      Map<String, Object?> anchor(
        String kind,
        String bv, {
        int start = 3,
        int page = 1,
      }) => {
        'targetKind': kind,
        'targetBvid': bv,
        'targetPage': page,
        'sourceStartMs': start * 1000,
        'sourceEndMs': (start + 60) * 1000,
        'targetStartMs': 100000,
        'targetEndMs': 160000,
        'alternateSourceRange': page == 1,
        'sourceKind': 'netease',
      };
      final adapter = _Adapter([
        for (final mask in [15, 8])
          ResponseBody.fromString(
            jsonEncode({
              'id': 'current$mask',
              'workId': 'w',
              'title': '歌',
              'versionType': 'live_replay',
              'audioHealthMask': mask,
              'studioNeteaseSongId': '11',
              'neteaseSongId': '12',
              'biliBvid': 'clip',
              'biliPage': 3,
              'replayAnchors': [
                anchor('fan_archive_replay', 'fan'),
                anchor('official_replay', 'split'),
                anchor('official_replay', 'split', start: 63),
                anchor('erchuang_replay', 'single'),
                anchor('erchuang_replay', 'single', page: 2),
              ],
            }),
            200,
            headers: {
              'content-type': ['application/json'],
            },
          ),
      ]);
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final api = AsfmApi(dio, root: Uri.parse('https://fm.test/'));
      final streams = MusicStreamRepository(
        dio,
        api: api,
        lookup: (id) => api.song(id),
      );
      final choices = await streams.sources('123');
      expect(choices.map((s) => s.kind), [
        ...MusicSourceKind.values,
        MusicSourceKind.replay,
      ]);
      expect(choices[2].uri, api.biliAudio('clip', 3));
      expect(choices[3].uri, api.biliAudio('single', 2));
      expect(choices[3].lyricsTiming, (
        source: 'netease',
        start: const Duration(seconds: 3),
      ));
      final downloads = MusicDownloads(
        MusicDownloadStore(dio, () => throw StateError('unused')),
        streams,
      );
      addTearDown(downloads.dispose);
      expect(await downloads.canDownload(api.seen('current15')!.track), isTrue);
      final replay = await api.song('replay');
      expect(await downloads.canDownload(replay.track), isFalse);
      expect(await streams.resolve(replay.id), isNull);
    },
  );

  test(
    'stream requests batch ids, read the text/plain JSON and keep HTTPS URLs',
    () async {
      final adapter = _Adapter([
        ResponseBody.fromString(
          jsonEncode({
            'data': [
              {
                'id': 123,
                'code': 200,
                'url': 'http://music.example/audio.mp3',
                'gain': -6.0,
              },
              {'id': 124, 'code': 404, 'url': null},
            ],
          }),
          200,
          // As the service really sends it.
          headers: {
            'content-type': ['text/plain;charset=UTF-8'],
          },
        ),
      ]);
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final repository = MusicStreamRepository(dio);
      await repository.prefetch(['123', '124']);
      final stream = await repository.resolveSource(
        const MusicSource(MusicSourceKind.netease, neteaseId: '123'),
      );
      expect(stream!.uri.scheme, 'https');
      expect(stream.gain, -6);
      expect(
        adapter.requests.single.headers['Cookie'],
        'os=pc; appver=2.10.13',
      );
      expect(adapter.requests.single.queryParameters['ids'], '[123,124]');
      expect(musicVolume(-6), closeTo(.5012, .001));
    },
  );

  test('60% is the reference and positive loudness gain stays effective', () {
    expect(musicVolume(0), 1);
    expect(musicVolume(0, volume: .3), .5);
    expect(musicVolume(0, volume: 1), closeTo(1 / .6, .0001));
    expect(musicVolume(6), closeTo(1.9953, .001));
    expect(musicVolume(6, volume: 0), 0);
    // Equally loud sources after their respective corrections.
    expect(.1 * musicVolume(6), closeTo(.4 * musicVolume(-6), .001));
  });

  test('a catalogue day lands on the local day of its Beijing evening', () {
    final day = DateTime(2026, 9, 5);
    DateTime at(int hours) =>
        musicLocalDay(day, offset: Duration(hours: hours));
    expect(at(8), DateTime.utc(2026, 9, 5));
    expect(at(-8), DateTime.utc(2026, 9, 5));
    expect(at(14), DateTime.utc(2026, 9, 6));
    expect(at(-12), DateTime.utc(2026, 9, 5));
  });

  test('studio search rules use new group names and Beijing date bounds', () {
    MusicTrack song(List<String> members) => MusicTrack(
      id: '1',
      date: DateTime(2026, 6, 20),
      title: '歌名',
      members: members,
      duration: const Duration(minutes: 3),
      status: '完整',
    );
    expect(musicSearchMembers(song(['嘉然', '贝拉', '乃琳'])), 'A-SOUL');
    expect(musicSearchMembers(song(['嘉然', '贝拉', '乃琳', '心宜', '思诺'])), '枝江');
    final mobile = musicSearchLink(song(['嘉然']), replay: false, mobile: true);
    expect(mobile.queryParameters['keyword'], '歌名 嘉然 2026.6');
    final desktop = musicSearchLink(
      song(['嘉然']),
      replay: true,
      mobile: false,
      now: DateTime.utc(2026, 6, 22),
    );
    expect(desktop.queryParameters['duration'], '4');
    expect(
      desktop.queryParameters['pubtime_begin_s'],
      '${DateTime.utc(2026, 6, 19, 16).millisecondsSinceEpoch ~/ 1000}',
    );
    expect(
      desktop.queryParameters['pubtime_end_s'],
      '${DateTime.utc(2026, 6, 22).millisecondsSinceEpoch ~/ 1000}',
    );
  });
}
