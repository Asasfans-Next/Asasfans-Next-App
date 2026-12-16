import 'package:asasfans_next/features/music/application/music_lyric_versions.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'matches repeated lines in order across punctuation, width and case',
    () {
      final lines = parseLyrics('Hi，世界！\nＨＩ 世界\n…').lines;
      final other = parseLyrics('[00:02]hi 世界\n[00:06]Hi世界').lines;
      expect(
        findMatchingLyricLine(lines, 1, other)?.at,
        const Duration(seconds: 6),
      );
      expect(findMatchingLyricLine(lines, 1, other.take(1).toList()), isNull);
      expect(findMatchingLyricLine(lines, 2, lines), isNull);
    },
  );

  test('applies source offsets, replay anchors and exclusive clip ends', () {
    const data = FmLyrics(
      text: null,
      audioSource: 'netease',
      live: true,
      offsets: {'bilibili': .5},
    );
    const start = Duration(seconds: 10);
    const end = Duration(seconds: 15);
    const clip = MusicSource(MusicSourceKind.bilibili, start: start, end: end);
    const replay = MusicSource(
      MusicSourceKind.replay,
      start: start,
      end: end,
      anchor: FmReplayAnchor(
        kind: 'official_replay',
        bvid: 'BV',
        page: 1,
        seq: 0,
        sourceKind: 'netease',
        sourceStart: end,
        sourceEnd: Duration(seconds: 20),
        start: start,
        end: end,
        alternate: false,
      ),
    );
    expect(
      lyricPlaybackTime(start, [clip], data),
      const Duration(microseconds: 500000),
    );
    expect(lyricPlaybackTime(end, [clip], data), isNull);
    expect(
      lyricPlaybackTime(end, [clip, replay], data),
      const Duration(seconds: 5),
    );
    expect(
      lyricPlaybackTime(start, [
        const MusicSource(MusicSourceKind.studio),
      ], data),
      isNull,
    );
  });
}
