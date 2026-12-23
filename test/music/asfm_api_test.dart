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
  test(
    'word timing follows the sorted line and keeps the original text',
    () async {
      final api = AsfmApi(
        Dio()
          ..httpClientAdapter = _Adapter(
            (_) => (
              200,
              {
                'lrcText': '[00:02]晚安\n[00:01]你好',
                'hasLiveTimeline': true,
                'audioSourceKind': 'netease',
                'wordTimings': {
                  '0': {
                    'method': 'mms',
                    'words': [
                      ['你', 0, 120],
                      ['好', 190, 430],
                    ],
                  },
                  '1': {
                    'method': 'krc',
                    'words': [
                      ['不同', 0, 120],
                    ],
                  },
                },
              },
            ),
          ),
      );
      final data = await api.lyrics('1', source: 'netease');
      final parsed = parseLyrics(
        data.text!,
        shift: const Duration(milliseconds: 150),
        wordTimings: data.wordTimings,
      );
      expect(parsed.lines.first.at, const Duration(milliseconds: 1150));
      expect(parsed.lines.first.words.last.startMs, 190);
      expect(parsed.lines.last.words, isEmpty);
    },
  );

  MusicSongQuery filters({
    String q = ' 歌 ',
    String singing = 'chorus',
    bool allMembers = true,
    String scope = 'stream',
  }) => (
    q: q,
    scope: scope,
    members: '嘉然,贝拉',
    allMembers: allMembers,
    year: '2023,2024',
    sort: 'hot',
    graduated: false,
    versionType: 'live_clip',
    language: '国语',
    genre: '流行',
    mood: '元气甜美,治愈温暖',
    singing: singing,
    source: 'bili_clip',
    lyricsOnly: true,
    studioOnly: true,
    playableOnly: true,
    biliOnly: true,
    sungOnly: true,
  );

  test(
    'songs and facets share every filter without pagination in facets',
    () async {
      final adapter = _Adapter(
        (uri) => (
          200,
          {
            'items': <Object>[],
            'ids': ['a', 'b'],
            'total': 6720,
            'playableTotal': 6627,
            'studioTotal': 452,
            'biliLinkedTotal': 6438,
            'lyricsTotal': 6553,
            'worksTotal': 2268,
            'sessionsTotal': 2258,
            'byYear': [
              {'year': 2020, 'count': 7},
            ],
            'byMember': {'嘉然': 1646},
            'byLanguage': {'国语': 5701},
            'byGenre': {'流行': 1985},
            'byMood': {'元气甜美': 1233},
            'byVersionType': {'live_clip': 5678},
            'bySource': {'bili_clip': 4044},
          },
        ),
      );
      final api = AsfmApi(Dio()..httpClientAdapter = adapter);
      const expected = {
        'q': '歌',
        'scope': 'stream',
        'members': '嘉然,贝拉',
        'memberMode': 'all',
        'year': '2023,2024',
        'includeGraduated': 'false',
        'versionType': 'live_clip',
        'language': '国语',
        'genre': '流行',
        'mood': '元气甜美,治愈温暖',
        'chorusOnly': 'true',
        'source': 'bili_clip',
        'hasLyricsOnly': 'true',
        'studioOnly': 'true',
        'playableOnly': 'true',
        'hasBiliOnly': 'true',
        'performancesOnly': 'true',
      };
      await api.songs(filters(), cursor: 'next', limit: 50);
      expect(adapter.requests.last.queryParameters, {
        ...expected,
        'sort': 'hot',
        'cursor': 'next',
        'limit': '50',
      });
      expect(await api.songQueue(filters()), ['a', 'b']);
      expect(adapter.requests.last.path, endsWith('/songs/queue'));
      expect(adapter.requests.last.queryParameters, {
        ...expected,
        'sort': 'hot',
      });
      final f = await api.facets(filters());
      expect(adapter.requests.last.path, endsWith('/songs/facets'));
      expect(adapter.requests.last.queryParameters, expected);
      expect(
        [
          f.total,
          f.playableTotal,
          f.studioTotal,
          f.biliTotal,
          f.lyricsTotal,
          f.worksTotal,
          f.sessionsTotal,
        ],
        [6720, 6627, 452, 6438, 6553, 2268, 2258],
      );
      expect(f.byYear.single, (year: 2020, count: 7));
      expect(
        [
          f.byMember['嘉然'],
          f.byLanguage['国语'],
          f.byGenre['流行'],
          f.byMood['元气甜美'],
          f.byVersionType['live_clip'],
          f.bySource['bili_clip'],
        ],
        [1646, 5701, 1985, 1233, 5678, 4044],
      );
      await api.songs(
        filters(singing: 'solo', allMembers: false, scope: 'artist'),
      );
      final solo = adapter.requests.last.queryParameters;
      expect(solo['scope'], 'artist');
      expect(solo['soloOnly'], 'true');
      expect(solo.containsKey('chorusOnly'), isFalse);
      expect(solo.containsKey('memberMode'), isFalse);
      await api.songs(musicSongQuery);
      expect(adapter.requests.last.queryParameters, {
        'sort': 'newest',
        'limit': '40',
      });
    },
  );

  MusicWorkQuery workQuery(String q, bool filtered) => (
    q: q,
    members: filtered ? '心宜' : '',
    language: filtered ? '国语' : null,
    genre: filtered ? '流行' : null,
    originalOnly: filtered,
    studioOnly: filtered,
    sort: 'latest',
  );
  MusicSessionQuery sessionQuery(String q, bool filtered) => (
    q: q,
    members: filtered ? '心宜' : '',
    year: filtered ? '2024,2025' : null,
    songsOnly: filtered,
    sort: 'songs',
  );

  test('work and session filters omit inactive options', () async {
    final adapter = _Adapter((uri) => (200, {'items': <Object>[], 'total': 0}));
    final api = AsfmApi(Dio()..httpClientAdapter = adapter);
    await api.works(workQuery(' 讯号 ', true), limit: 36, cursor: 'w');
    expect(adapter.requests.last.queryParameters, {
      'q': '讯号',
      'members': '心宜',
      'language': '国语',
      'genre': '流行',
      'original': 'true',
      'studio': 'true',
      'sort': 'latest',
      'limit': '36',
      'cursor': 'w',
    });
    await api.works(workQuery('', false));
    expect(adapter.requests.last.queryParameters, {
      'sort': 'latest',
      'limit': '40',
    });
    await api.sessions(sessionQuery(' 生日会 ', true), limit: 18, cursor: 's');
    expect(adapter.requests.last.queryParameters, {
      'q': '生日会',
      'members': '心宜',
      'year': '2024,2025',
      'hasSongs': 'true',
      'sort': 'songs',
      'limit': '18',
      'cursor': 's',
    });
    await api.sessions(sessionQuery('', false));
    expect(adapter.requests.last.queryParameters, {
      'sort': 'songs',
      'limit': '30',
    });
  });

  test('invalid search terms stop before Dio', () async {
    final adapter = _Adapter((uri) => (200, {}));
    final api = AsfmApi(Dio()..httpClientAdapter = adapter);
    final limit = '𠮷' * 200;
    expect(musicSearchTerm('  $limit '), limit);
    expect(musicSearchTerm('𠮷' * 201), isNull);
    expect(musicSearchTerm('词\t' * 17), isNull);
    expect(musicSearchTerm('词\n' * 16), isNotNull);
    const bad = 'a\u0000b';
    expect(musicSearchTerm(bad), isNull);
    await expectLater(api.songs(filters(q: bad)), throwsArgumentError);
    await expectLater(api.facets(filters(q: bad)), throwsArgumentError);
    await expectLater(api.works(workQuery(bad, false)), throwsArgumentError);
    await expectLater(
      api.sessions(sessionQuery(bad, false)),
      throwsArgumentError,
    );
    expect(adapter.requests, isEmpty);
  });

  test(
    'daily picks include session summaries and allow one category',
    () async {
      final adapter = _Adapter(
        (uri) => (
          200,
          {
            'date': '2026-12-15',
            'batch': 2,
            'items': [
              _performance(
                'p',
                more: {
                  'sources': ['bili_clip'],
                  'verificationState': 'verified',
                  'artistConfidence': 'verified',
                },
              ),
            ],
            'sessions': {
              's': {
                'id': 's',
                'date': '2021-04-08',
                'title': '乃琳 歌回',
                'songCount': 1,
              },
            },
          },
        ),
      );
      final api = AsfmApi(Dio()..httpClientAdapter = adapter);
      final picks = await api.picks(mood: '元气甜美', batch: 2);
      expect(adapter.requests.single.path, endsWith('/songs/picks'));
      expect(adapter.requests.single.queryParameters, {
        'mood': '元气甜美',
        'batch': '2',
        'limit': '12',
      });
      expect(picks.date, DateTime(2026, 12, 15));
      expect(picks.batch, 2);
      expect(picks.items.single.sources, ['bili_clip']);
      expect(picks.sessions['s']?.title, '乃琳 歌回');
      await api.picks(genre: '流行', limit: 5);
      expect(adapter.requests.last.queryParameters, {
        'genre': '流行',
        'batch': '0',
        'limit': '5',
      });
      await expectLater(
        api.picks(genre: '流行', mood: '元气甜美'),
        throwsArgumentError,
      );
      expect(adapter.requests, hasLength(2));
    },
  );

  test('stats decode unique works and named distributions', () async {
    final adapter = _Adapter(
      (uri) => (
        200,
        {
          'generatedAt': '2026-12-14T18:26:38.661Z',
          'totals': {
            'performances': 6676,
            'works': 2268,
            'sessions': 4101,
            'playableAudio': 6627,
            'lyricsCount': 6553,
          },
          'byYear': [
            {'year': 2020, 'performances': 6, 'sessions': 35, 'uniqueWorks': 5},
          ],
          'byLanguage': [
            {'language': '国语', 'count': 5701},
          ],
          'byMember': [
            {'member': '嘉然', 'total': 1621, 'solo': 752, 'chorus': 869},
          ],
          'topWorks': [
            {'id': 'w', 'canonicalTitle': '海芋恋', 'hasAudio': true},
          ],
          'topCollaborations': [
            {
              'pair': '贝拉 × 乃琳',
              'members': ['贝拉', '乃琳'],
              'count': 839,
            },
          ],
        },
      ),
    );
    final api = AsfmApi(Dio()..httpClientAdapter = adapter);
    final stats = await api.stats();
    expect(adapter.requests.single.queryParameters, isEmpty);
    expect(stats.generatedAt, DateTime.utc(2026, 12, 14, 18, 26, 38, 661));
    expect(stats.totals, (
      performances: 6676,
      works: 2268,
      sessions: 4101,
      playableAudio: 6627,
      lyricsCount: 6553,
    ));
    expect(stats.byYear.single, (
      year: 2020,
      performances: 6,
      sessions: 35,
      works: 5,
    ));
    expect(stats.byLanguage.single, (name: '国语', count: 5701));
    expect(stats.byMember.single, (
      member: '嘉然',
      total: 1621,
      solo: 752,
      chorus: 869,
    ));
    expect(stats.topWorks.single.hasAudio, isTrue);
    expect(stats.topCollaborations.single.members, ['贝拉', '乃琳']);
    await api.stats(year: 2024);
    expect(adapter.requests.last.queryParameters, {'year': '2024'});
  });

  test(
    'session titles separate tags and hour while preserving title years',
    () {
      final live = musicSessionTitle('【直播回放】【3D】蝴蝶来过 2026年11月26日20点场');
      expect(live.name, '蝴蝶来过');
      expect(live.tags, ['3D']);
      expect(live.hour, 20);
      final radio = musicSessionTitle('【思诺·2D】『唱歌儿～』录屏完整版');
      expect(radio.name, '唱歌儿～');
      expect(radio.tags, ['2D']);
      expect(radio.hour, isNull);
      expect(musicSessionTitle('【心宜】20250709『深夜电台』直播录屏完整版').name, '深夜电台');
      expect(
        musicSessionTitle('A-SOUL小剧场86期 23.8.19【B限】2023纳凉晚会 【直播录像】').name,
        'A-SOUL小剧场86期 2023纳凉晚会',
      );
      const empty = '【直播回放】【3D】 2026年11月26日20点场';
      expect(musicSessionTitle(empty).name, empty);
    },
  );

  test('signed LRC offsets apply before the playback shift', () {
    expect(
      parseLyrics(
        '[offset:+250]\n[00:01]歌',
        shift: const Duration(milliseconds: 50),
      ).lines.single.at,
      const Duration(milliseconds: 1300),
    );
    expect(
      parseLyrics('[OFFSET:-250]\n[00:01]歌').lines.single.at,
      const Duration(milliseconds: 750),
    );
    expect(
      parseLyrics('[offset:-250]\n[00:00]歌').lines.single.at,
      Duration.zero,
    );
  });

  test('reads a page of songs and keeps what it read', () async {
    final dio = Dio();
    final adapter = _Adapter(
      (uri) => (
        200,
        {
          'items': [_performance('sweep:BV1na1gzcEj4:p1:8160900')],
          'sessions': {
            's': {'id': 's', 'date': '2026-11-28', 'replayBvid': 'BV1'},
          },
          'total': 1,
          'nextCursor': null,
        },
      ),
    );
    dio.httpClientAdapter = adapter;
    final api = AsfmApi(dio, root: Uri.parse('https://fm.test/api/'));
    final page = await api.songs((
      scope: 'all',
      allMembers: true,
      mood: null,
      singing: null,
      source: null,
      playableOnly: false,
      biliOnly: false,
      q: ' 讯号 ',
      members: '心宜',
      year: '2026',
      sort: 'newest',
      graduated: false,
      versionType: null,
      language: null,
      genre: null,
      lyricsOnly: false,
      studioOnly: false,
      sungOnly: false,
    ));
    final asked = adapter.requests.single;
    expect(asked.path, '/api/songs');
    expect(asked.queryParameters, {
      'q': '讯号',
      'members': '心宜',
      'year': '2026',
      'sort': 'newest',
      'includeGraduated': 'false',
      'limit': '40',
    });
    expect(page.sessions['s']?.replayBvid, 'BV1');
    final song = page.items.single;
    expect(song.track.date, DateTime(2026, 11, 28));
    expect(song.track.versionLabel, '录播');
    expect(
      song.replayLink.toString(),
      'https://www.bilibili.com/video/BV1na1gzcEj4?t=8160',
    );
    expect(api.seen(song.id), same(song));
  });

  test('reads what the radio has of a video', () async {
    final adapter = _Adapter(
      (uri) => (
        200,
        {
          'performances': [_performance('bili:BV175PPzPEkj')],
          'sessions': [
            {
              'id': '2026-01-11:BV1cb6oBwEb1',
              'date': '2026-01-11',
              'title': '【直播回放】歌回',
              'songCount': 20,
            },
          ],
        },
      ),
    );
    final api = AsfmApi(
      Dio()..httpClientAdapter = adapter,
      root: Uri.parse('https://fm.test/api/'),
    );
    final found = await api.byBvid('BV175PPzPEkj');
    expect(adapter.requests.single.path, '/api/songs/by-bvid/BV175PPzPEkj');
    expect(found.performances.single.id, 'bili:BV175PPzPEkj');
    expect(found.sessions.single, (
      id: '2026-01-11:BV1cb6oBwEb1',
      date: DateTime(2026, 1, 11),
      title: '【直播回放】歌回',
    ));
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
      'https://dl.len5010.top/fm/frames/f-1-1280.webp',
    );
  });

  test('accepts the five performance id forms only', () {
    for (final id in [
      '1901371647',
      'bili:BV113eGeXEwT',
      'sweep:BV1na1gzcEj4:p1:8160900',
      'audio:BV1na1gzcEj4:p2:0',
      'vtb:A000123',
      'qq:637007400',
      'bili:BV1ME3j6sEDD:p1',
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
