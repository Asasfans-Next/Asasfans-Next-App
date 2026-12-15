import 'dart:convert';
import 'dart:typed_data';

import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/features/library/data/library_codec.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final (int, Object?) Function(Uri uri) respond;
  final requests = <Uri>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final (status, body) = respond(options.uri);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _performance(String id, {Map<String, Object?>? more}) => {
  'id': id,
  'workId': 'w_1',
  'sessionId': '2026-11-28:BV1na1gzcEj4',
  'title': '沦陷讯号',
  'canonicalTitle': '沦陷讯号',
  'chineseTitle': null,
  'originalArtist': '心宜Fiona',
  'language': '国语',
  'genre': '官方原创',
  'isOriginal': true,
  'date': '2026-11-28',
  'members': ['心宜'],
  'hasGraduatedMember': false,
  'durationMs': 174450,
  'status': '完整',
  'versionType': 'live_replay',
  'isStudioMastered': false,
  'neteaseSongId': null,
  'studioNeteaseSongId': null,
  'biliBvid': null,
  'biliPage': 1,
  'biliStartSec': 0,
  'biliEndSec': null,
  'videoBvid': null,
  'neteaseStartSec': 0,
  'neteaseEndSec': null,
  'replayBvid': 'BV1na1gzcEj4',
  'replayTitle': '录播',
  'coverUrl': 'http://i1.hdslb.com/bfs/archive/a.jpg',
  'frame': null,
  'hasAudio': true,
  'hasLyrics': true,
  'audioHealthMask': 8,
  'sessionTrackOrder': 7,
  'workPerformanceCount': 2,
  'replayAnchors': [
    {
      'targetKind': 'fan_archive_replay',
      'targetBvid': 'BV1na1gzcEj4',
      'targetPage': 1,
      'seq': 0,
      'sourceKind': null,
      'sourceStartMs': 0,
      'sourceEndMs': 174450,
      'targetStartMs': 8160900,
      'targetEndMs': 8335350,
    },
  ],
  ...?more,
};

void main() {
  test('reads a page of songs and keeps what it read', () async {
    final dio = Dio();
    final adapter = _Adapter(
      (uri) => (
        200,
        {
          'items': [_performance('sweep:BV1na1gzcEj4:p1:8160900')],
          'total': 1,
          'nextCursor': null,
        },
      ),
    );
    dio.httpClientAdapter = adapter;
    final api = AsfmApi(dio, root: Uri.parse('https://fm.test/api/'));
    final page = await api.songs((
      q: ' 讯号 ',
      members: '心宜',
      year: 2026,
      sort: 'newest',
      graduated: false,
      versionType: null,
      language: null,
      genre: null,
      lyricsOnly: false,
      studioOnly: false,
    ));
    final asked = adapter.requests.single;
    expect(asked.path, '/api/songs');
    expect(asked.queryParameters, {
      'q': '讯号',
      'members': '心宜',
      'memberMode': 'all',
      'year': '2026',
      'sort': 'newest',
      'includeGraduated': 'false',
      'limit': '40',
    });
    final song = page.items.single;
    expect(song.track.date, DateTime(2026, 11, 28));
    expect(song.track.versionLabel, '录播');
    expect(
      song.replayLink.toString(),
      'https://www.bilibili.com/video/BV1na1gzcEj4?t=8160',
    );
    expect(api.seen(song.id), same(song));
  });

  test('maps a removed performance and a bad body to failures', () async {
    final dio = Dio()
      ..httpClientAdapter = _Adapter(
        (uri) => uri.path.endsWith('gone') ? (410, {'id': 'gone'}) : (200, []),
      );
    final api = AsfmApi(dio, root: Uri.parse('https://fm.test/api/'));
    await expectLater(
      api.song('gone'),
      throwsA(
        isA<ApiFailure>()
            .having((f) => f.kind, 'kind', ApiFailureKind.notFound)
            .having((f) => f.code, 'code', 'removed'),
      ),
    );
    await expectLater(
      api.work('w_1'),
      throwsA(
        isA<ApiFailure>().having(
          (f) => f.kind,
          'kind',
          ApiFailureKind.invalidResponse,
        ),
      ),
    );
  });

  test('sizes covers on their CDN and prefers a replay still', () {
    expect(
      musicImageUrl(
        cover: 'http://i1.hdslb.com/bfs/archive/a.jpg@1e',
        pixels: 120,
      ),
      'https://i1.hdslb.com/bfs/archive/a.jpg@160w.webp',
    );
    expect(
      musicImageUrl(cover: 'https://p1.music.126.net/x/1.jpg', pixels: 300),
      'https://p1.music.126.net/x/1.jpg?param=400y400',
    );
    expect(
      musicImageUrl(
        cover: 'https://p1.music.126.net/x/109951165350051624.jpg',
        pixels: 300,
      ),
      isNull,
    );
    expect(
      musicImageUrl(cover: 'https://a/b.jpg', frame: 'f-1', pixels: 900),
      asfmApiRoot.resolve('frames/f-1-1280.webp').toString(),
    );
  });

  test('accepts the five performance id forms only', () {
    for (final id in [
      '1901371647',
      'bili:BV113eGeXEwT',
      'sweep:BV1na1gzcEj4:p1:8160900',
      'audio:BV1na1gzcEj4:p2:0',
      'vtb:A000123',
    ]) {
      expect(isMusicId(id), isTrue, reason: id);
    }
    for (final id in ['0123', 'bili:BV1', 'sweep:BV1na1gzcEj4:p0:1', 'x']) {
      expect(isMusicId(id), isFalse, reason: id);
    }
  });

  test('saves radio fields and still reads version 1 snapshots', () {
    final track = MusicTrack(
      id: 'sweep:BV1na1gzcEj4:p1:8160900',
      date: null,
      title: '沦陷讯号',
      members: const [],
      duration: Duration.zero,
      status: '',
      workId: 'w_1',
      sessionId: 's',
      versionType: 'live_replay',
      cover: 'https://i1.hdslb.com/bfs/archive/a.jpg',
      frame: 'f-1',
    );
    final snapshot = jsonDecode(LibraryCodec.encodeSong(track)) as Map;
    snapshot['graduated'] = 'ignored';
    final back = LibraryCodec.decodeSong(jsonEncode(snapshot));
    expect(back.id, track.id);
    expect(back.date, isNull);
    expect(back.frame, 'f-1');
    final old = LibraryCodec.decodeSong(
      jsonEncode({
        'v': 1,
        'id': '123',
        'title': '歌',
        'members': ['嘉然'],
        'date': '2026-10-15',
        'durationMs': 1000,
        'status': 'Live',
      }),
    );
    expect(old.date, DateTime(2026, 10, 15));
    expect(old.workId, isNull);
  });

  test('reads LRC into timed lines and plain text into untimed ones', () {
    final lyrics = parseLyrics(
      '[ti:x]\n[00:23.76]眼神交汇\n[00:20.00][01:00.5]副歌\n\n',
      shift: const Duration(seconds: 1),
    );
    expect([for (final line in lyrics.lines) line.text], ['副歌', '眼神交汇', '副歌']);
    expect(lyrics.lines.first.at, const Duration(seconds: 21));
    expect(lyrics.indexAt(const Duration(seconds: 25)), 1);
    expect(lyrics.indexAt(Duration.zero), -1);
    expect(parseLyrics('只有文字\n第二行').timed, isFalse);
  });

  test('looks saved songs up in one request per frame', () async {
    final adapter = _Adapter(
      (uri) => (
        200,
        {
          'performances': {'1': _performance('1')},
          'removed': {
            'bili:BV113eGeXEwT': {'id': 'bili:BV113eGeXEwT', 'reason': '删除'},
          },
        },
      ),
    );
    final lookup = MusicLookup(
      AsfmApi(
        Dio()..httpClientAdapter = adapter,
        root: Uri.parse('https://fm.test/api/'),
      ),
    );
    final found = await Future.wait([
      lookup.current('1'),
      lookup.current('bili:BV113eGeXEwT'),
    ]);
    expect(found.first?.id, '1');
    expect(found.last, isNull);
    expect(adapter.requests.single.queryParametersAll['ids'], [
      '1',
      'bili:BV113eGeXEwT',
    ]);
    expect(await lookup.current('1'), same(found.first));
    expect(adapter.requests, hasLength(1));
  });
}
