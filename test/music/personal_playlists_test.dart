import 'dart:io';

import 'package:asasfans_next/features/account/data/main_account_api.dart';
import 'package:asasfans_next/features/music/application/personal_playlists.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/playlist_cache.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/domain/personal_playlist.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const track = MusicTrack(
  id: '123',
  title: '演唱',
  members: ['贝拉'],
  date: null,
  duration: Duration(seconds: 20),
  status: 'live',
);

class _Performance extends Fake implements FmPerformance {
  @override
  MusicTrack get track => const MusicTrack(
    id: '123',
    title: '演唱',
    members: ['贝拉'],
    date: null,
    duration: Duration(seconds: 20),
    status: 'live',
  );
  @override
  int get trackOrder => 7;
}

PlaylistSong _sung(String id, String? date, {String? session, int? order}) {
  final day = date == null ? null : DateTime.parse(date);
  return (
    id: id,
    title: id,
    track: MusicTrack(
      id: id,
      title: id,
      members: const ['贝拉'],
      date: day,
      duration: Duration.zero,
      status: 'live',
      sessionId: session,
    ),
    date: day,
    order: order,
  );
}

class _Fm extends Fake implements AsfmApi {
  final chunks = <List<String>>[];
  @override
  Future<FmLookup> lookup(Iterable<String> ids) async {
    chunks.add(ids.toList());
    return FmLookup(
      {'123': _Performance(), 'legacy': _Performance()},
      {'999': FmRemoval('999', '下架演唱', '', date: DateTime(2025, 5, 2))},
    );
  }
}

void main() {
  final key = 'a' * 64;
  test('分享链接只接受主站，目录链接仍按目录打开', () {
    expect(parsePlaylistLink('https://len5010.top/fm/share#$key'), (
      id: key,
      shared: true,
    ));
    expect(parsePlaylistLink('https://len5010.top/fm/playlists/abc-1'), (
      id: 'abc-1',
      shared: false,
    ));
    expect(parsePlaylistLink('https://len5010.top.evil/fm/share#$key'), isNull);
    expect(
      parsePlaylistLink('https://len5010.top/fm/share?token=$key'),
      isNull,
    );
    expect(validPlaylistName('🌙' * 40), isTrue);
    expect(validPlaylistName('歌' * 41), isFalse);
    expect(
      newPlaylistId(),
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
  });
  test('演唱改号合并，未知和下架编号保序，长编号分批', () async {
    final fm = _Fm();
    final rows = await playlistSongs(fm, [
      'legacy',
      '999',
      '123',
      for (var i = 0; i < 497; i++) 'a${":" * 60}$i',
    ]);
    expect(rows.length, 499);
    expect(rows.first.id, '123');
    expect(rows[1].title, '下架演唱');
    // What sorting by date needs comes with them.
    expect(rows.first.order, 7);
    expect(rows[1].date, DateTime(2025, 5, 2));
    expect(fm.chunks.length, greaterThan(1));
    for (final chunk in fm.chunks) {
      expect(
        chunk.fold<int>(0, (n, id) => n + Uri.encodeComponent(id).length + 5),
        lessThanOrEqualTo(7200),
      );
    }
  });
  test('按演唱日期排：同日按场次归拢，场内按演唱次序，方向只反转日期', () {
    final songs = [
      _sung('无日期', null),
      _sung('晚场无序', '2026-03-04', session: '2026-03-04:B'),
      _sung('晚场2', '2026-03-04', session: '2026-03-04:B', order: 2),
      _sung('早场1', '2026-03-04', session: '2026-03-04:A', order: 1),
      _sung('晚场1', '2026-03-04', session: '2026-03-04:B', order: 1),
      _sung('晚场无序二', '2026-03-04', session: '2026-03-04:B'),
      _sung('次日', '2026-03-05', session: '2026-03-05:C', order: 9),
      (id: '不可用', title: '不可用', track: null, date: null, order: null),
      (id: '下架', title: '下架', track: null, date: DateTime(2025), order: null),
    ];
    final before = songs.toList();
    const day = ['早场1', '晚场1', '晚场2', '晚场无序', '晚场无序二'];
    expect(playlistByDate(songs, newest: false).map((song) => song.id), [
      '下架',
      ...day,
      '次日',
      '无日期',
      '不可用',
    ]);
    expect(playlistByDate(songs, newest: true).map((song) => song.id), [
      '次日',
      ...day,
      '下架',
      '无日期',
      '不可用',
    ]);
    expect(songs, before);
  });
  test('个人列表缓存按账号隔离，离线可恢复曲序并清除', () async {
    final root = await Directory.systemTemp.createTemp();
    addTearDown(() => root.delete(recursive: true));
    final cache = PlaylistCache(() async => '${root.path}/db', 'alice');
    final other = PlaylistCache(() async => '${root.path}/db', 'bob');
    final list = PersonalPlaylist(newPlaylistId(), '周末', 2, true, [
      '123',
      'unknown',
    ]);
    await cache.save((
      list: list,
      songs: [
        (id: '123', title: '演唱', track: track, date: track.date, order: 3),
        (id: 'unknown', title: '未知', track: null, date: null, order: null),
      ],
      offline: false,
    ));
    final restored = await cache.get(list.id);
    expect(restored?.offline, true);
    expect(restored?.songs.first.track?.title, '演唱');
    expect(restored?.songs.last.id, 'unknown');
    expect(restored?.songs.first.order, isNull);
    expect(await other.get(list.id), isNull);
    await cache.forget(list.id);
    expect(await cache.get(list.id), isNull);
  });
  test('访客解析只提交分享令牌，另存提交所见版本和主站会话', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/'));
    addTearDown(dio.close);
    final id = newPlaylistId();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'name': '周末',
                'performanceIds': ['123'],
                'revision': 3,
                if (options.path.endsWith('copy')) 'id': id,
              },
            ),
          );
        },
      ),
    );
    final api = HttpMainAccountApi(
      dio,
      Uri.parse(dio.options.baseUrl),
    ).playlists;
    final preview = await api.resolve(key);
    expect(requests.single.path, 'fm/shares/resolve');
    expect(requests.single.data, {'token': key});
    expect(requests.single.headers.containsKey('Authorization'), isFalse);
    expect((await api.copy('session', key, preview, id)).id, id);
    expect(requests.last.data, {
      'id': id,
      'token': key,
      'revision': 3,
      'name': '周末',
    });
    expect(requests.last.headers['Authorization'], 'Bearer session');
  });
}
