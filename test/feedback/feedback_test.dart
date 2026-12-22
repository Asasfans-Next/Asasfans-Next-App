import 'package:asasfans_next/core/config/app_version.dart';
import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/features/feedback/domain/feedback_report.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feedback_fixture.dart';

void main() {
  test('takes the first video id out of whatever was pasted', () {
    expect(pastedBvid('BV175PPzPEkj'), 'BV175PPzPEkj');
    expect(
      pastedBvid(
        '【思诺】夜的第七章 https://www.bilibili.com/video/BV175PPzPEkj/'
        '?share_source=copy_web BV1cb6oBwEb1',
      ),
      'BV175PPzPEkj',
    );
    expect(pastedBvid('https://b23.tv/BV175PPzPEkj'), 'BV175PPzPEkj');
    expect(pastedBvid('【夜的第七章-哔哩哔哩】 https://b23.tv/aB3dE5f'), isNull);
    expect(pastedBvid('bv175PPzPEkj BV175PP'), isNull);
  });

  test('a song report names the performance and keeps the words apart '
      'from what the app adds', () async {
    final server = FeedbackServer();
    await server.repository.submit(
      FeedbackReport.song(
        id: 'bili:BV175PPzPEkj',
        issue: MusicIssue.clip,
        detail: ' 开头少了一句 ',
        context: const {'title': '夜的第七章', 'positionSec': 12.3},
      ),
    );
    expect(server.requests.single.method, 'POST');
    expect(server.requests.single.uri.path, '/dynamics/api/feedback');
    expect({...server.sent}..remove('context'), {
      'targetType': 'fm',
      'targetId': 'bili:BV175PPzPEkj',
      'reason': 'content_issue',
      'kind': 'clip',
      'detail': '开头少了一句',
    });
    expect(
      server.context,
      allOf(
        containsPair('client', 'app'),
        containsPair('version', appVersion),
        containsPair('platform', isNotEmpty),
        containsPair('title', '夜的第七章'),
        containsPair('positionSec', 12.3),
      ),
    );
    expect(MusicIssue.values.map((issue) => issue.name), [
      'playback',
      'audio',
      'clip',
      'info',
      'lyrics',
      'other',
    ]);
  });

  test('a missing version sends the video id, else the short link, else the '
      'pasted words', () async {
    final server = FeedbackServer();
    Future<void> send(String video, String note) => server.repository.submit(
      FeedbackReport.missing(
        video: video,
        note: note,
        context: const {'workId': 'w_1'},
      ),
    );

    await send('https://www.bilibili.com/video/BV175PPzPEkj?t=3', '思诺唱的');
    expect(server.sent['targetType'], 'fm');
    expect(server.sent['targetId'], 'fm-missing');
    expect(server.sent['reason'], 'content_issue');
    expect(server.sent['kind'], 'missing');
    expect(server.sent['bvid'], 'BV175PPzPEkj');
    expect(server.sent['detail'], '思诺唱的');
    expect(server.context['workId'], 'w_1');
    expect(server.context, isNot(contains('link')));

    await send('【夜的第七章-哔哩哔哩】 https://b23.tv/aB3dE5f', '');
    expect(server.sent, isNot(contains('bvid')));
    expect(server.sent['detail'], '');
    expect(server.context['link'], 'https://b23.tv/aB3dE5f');

    await send(' 新春会的那版 ', '思诺唱的');
    expect(server.sent, isNot(contains('bvid')));
    expect(server.context, isNot(contains('link')));
    expect(server.sent['detail'], '新春会的那版\n思诺唱的');

    await send('', '只写了说明');
    expect(server.sent['detail'], '只写了说明');
  });

  test('the radio at large and the app have fixed targets', () async {
    final server = FeedbackServer();
    await server.repository.submit(
      FeedbackReport.radio('歌单顺序乱了', context: const {}),
    );
    expect({...server.sent}..remove('context'), {
      'targetType': 'fm',
      'targetId': 'fm-general',
      'reason': 'other',
      'kind': 'other',
      'detail': '歌单顺序乱了',
    });

    await server.repository.submit(FeedbackReport.app('日历打不开'));
    expect({...server.sent}..remove('context'), {
      'targetType': 'dynamic',
      'targetId': 'app-feedback',
      'reason': 'other',
      'detail': '日历打不开',
    });
    expect(server.context.keys, {'client', 'version', 'platform'});
  });

  test('refusals and bodies that are not an answer are failures', () async {
    final server = FeedbackServer();
    Future<void> expectKind(ApiFailureKind kind) => expectLater(
      server.repository.submit(FeedbackReport.app('问题')),
      throwsA(isA<ApiFailure>().having((f) => f.kind, 'kind', kind)),
    );
    server.status = 429;
    await expectKind(ApiFailureKind.rateLimited);
    server.status = 500;
    await expectKind(ApiFailureKind.unavailable);
    server
      ..status = 200
      ..body = '{}';
    await expectKind(ApiFailureKind.invalidResponse);
  });
}
