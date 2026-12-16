import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_session_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/today_fixture.dart';

class _Queue extends MusicAudioHandler {
  _Queue() : super(MusicStreamRepository(Dio()));
  List<MusicTrack> requested = [];
  int? replayStart;
  @override
  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool shuffle = false,
    bool fromReplay = false,
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async {
    requested = values;
    if (fromReplay) replayStart = start;
  }
}

void main() {
  testWidgets(
    'selecting a block previews it before starting the session queue',
    (tester) async {
      final queue = _Queue();
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'id': '2026-11-28',
                    'date': '2026-11-28',
                    'title': '生日会',
                    'songCount': 2,
                    'replayDurationSec': 3600,
                    'replayBvid': 'BV1na1gzcEj4',
                    'replaySources': [
                      {
                        'bvid': 'BV1na1gzcEj5',
                        'page': 2,
                        'uploaderName': '搬运组',
                        'alignedOffsetMs': 10000,
                      },
                      {
                        'bvid': 'BV1na1gzcEj4',
                        'isPrimary': true,
                        'uploaderName': '心宜',
                        'tier': 'official',
                      },
                    ],
                    'performances': [
                      for (final i in [1, 2])
                        {
                          'id': '$i',
                          'workId': 'w$i',
                          'title': '曲目 $i',
                          'hasAudio': true,
                          'versionType': 'live_replay',
                          'members': ['心宜'],
                          'replayAnchors': [
                            {
                              'targetKind': 'official_replay',
                              'targetBvid': 'BV1na1gzcEj4',
                              'targetPage': 1,
                              'targetStartMs': 60000 * i,
                              'targetEndMs': 60000 * i + 180000,
                            },
                          ],
                        },
                    ],
                  },
                ),
              );
            },
          ),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...offlineTodayOverrides(),
            asfmApiProvider.overrideWithValue(
              AsfmApi(dio, root: Uri.parse('https://fixture.invalid/')),
            ),
            musicAudioHandlerProvider.overrideWith((_) => queue),
          ],
          child: const MaterialApp(home: MusicSessionPage(id: '2026-11-28')),
        ),
      );
      await tester.pumpAndSettle();
      final second = find.text('曲目 2').first;
      expect(
        tester.getTopLeft(second).dy,
        greaterThan(tester.getTopLeft(find.text('曲目 1').first).dy),
      );
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(queue.requested, isEmpty);
      expect(find.textContaining('0:02:00 至 0:05:00'), findsOneWidget);
      await tester.tap(find.text('播放'));
      await tester.pumpAndSettle();
      expect(queue.requested.map((track) => track.id), ['1', '2']);
      expect(queue.replayStart, 1);
      Uri? replay() => MusicSessionPage.replayLinkOf(
        tester.element(find.text('回放时间轴')),
        '2',
      );
      expect(replay()?.queryParameters['t'], '120');
      await tester.tap(find.text('录播来源'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('搬运组 P2'));
      await tester.pumpAndSettle();
      expect(replay()?.queryParameters, {'p': '2', 't': '110'});
    },
  );
}
