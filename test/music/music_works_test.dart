import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/music/presentation/music_song_tile.dart';
import 'package:asasfans_next/features/music/presentation/music_work_page.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/today_fixture.dart';

Future<void> _open(WidgetTester tester, {bool dated = true}) async {
  tester.view
    ..physicalSize = const Size(1120, 1000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'id': 'w_1',
                'canonicalTitle': '海芋恋',
                'performanceCount': 2,
                'performances': [
                  for (final (id, member, type) in [
                    ('1', '嘉然', 'live_clip'),
                    ('2', '贝拉', 'studio_remix'),
                  ])
                    {
                      'id': id,
                      'workId': 'w_1',
                      'title': '海芋恋',
                      'members': [member],
                      'versionType': type,
                      'date': dated ? '2025-01-0$id' : null,
                      'hasAudio': true,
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
        musicAudioHandlerProvider.overrideWith(
          (_) => MusicAudioHandler(MusicStreamRepository(dio)),
        ),
      ],
      child: const MaterialApp(home: MusicWorkPage(id: 'w_1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Original works show the recording type only in the versions list', () {
    expect(musicTrackTag('original_recording', original: true), '原创');
    expect(
      musicTrackTag('original_recording', original: true, versionOnly: true),
      '录音室',
    );
    expect(
      musicTrackTag('live_clip', original: true, versionOnly: true),
      isEmpty,
    );
    expect(musicTrackTag('official_cover', original: false), '官方翻唱');
    expect(musicTrackTag('official_mv', original: false), 'MV');
  });
  testWidgets('member selection clears an incompatible version type', (
    tester,
  ) async {
    await _open(tester);
    final segments = find.byType(AppSegments<String>);
    await tester.tap(
      find.descendant(of: segments, matching: find.text('直播切片')).first,
    );
    await tester.pumpAndSettle();
    final tiles = find.byType(MusicSongTile);
    expect(tester.widget<MusicSongTile>(tiles).track.id, '1');
    await tester.tap(find.widgetWithText(AppChoice, '贝拉'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegments<String>>(segments).selected, '');
    expect(tester.widget<MusicSongTile>(tiles).track.id, '2');
    await tester.tap(find.text('显示全体成员'));
    await tester.pumpAndSettle();
    expect(tiles, findsNWidgets(2));
  });
  testWidgets('undated versions appear only in the list', (tester) async {
    await _open(tester, dated: false);
    expect(find.text('版本谱系'), findsNothing);
    expect(find.byType(MusicSongTile), findsNWidgets(2));
  });
}
