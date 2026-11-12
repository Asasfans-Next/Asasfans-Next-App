import 'package:asasfans_next/app/providers.dart';
import 'package:asasfans_next/core/network/api_failure.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/content/domain/fanart_repository.dart';
import 'package:asasfans_next/features/calendar/application/calendar_follow_selection.dart';
import 'package:asasfans_next/core/domain/content_identity.dart';
import 'package:asasfans_next/features/library/application/library_providers.dart';
import 'package:asasfans_next/features/library/domain/library_models.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../visual/visual_fixture.dart';
import '../visual/visual_harness.dart';

class _Flaky extends FixtureFanart {
  bool failing = true;
  @override
  Future<FanartPage> page({
    FanartQuery query = const FanartQuery(),
    String? cursor,
    RequestCancellation? cancellation,
  }) async {
    if (failing) throw const ApiFailure(ApiFailureKind.offline);
    return super.page(query: query, cursor: cursor, cancellation: cancellation);
  }
}

void main() {
  setUpAll(Visual.setUp);

  testVisual('the same words again retry a group that failed', (tester) async {
    final fanart = _Flaky();
    var songsFail = true;
    final container = await pumpVisualApp(
      tester,
      view: VisualView.phone,
      location: '/search',
      overrides: visualOverrides(
        extra: [
          fanartRepositoryProvider.overrideWithValue(fanart),
          musicCatalogProvider.overrideWith((ref) async {
            if (songsFail) throw const ApiFailure(ApiFailureKind.offline);
            return MusicCatalog(fixtureSongs);
          }),
        ],
      ),
    );
    await tester.enterText(find.byType(TextField), '晴天');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    expect(find.text('重试'), findsOneWidget);
    expect(container.read(musicCatalogProvider).hasError, isTrue);
    fanart.failing = false;
    songsFail = false;
    await tester.showKeyboard(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    expect(find.text('重试'), findsNothing);
    expect(find.textContaining(RegExp('^二创')), findsOneWidget);
    // The song list is read again rather than kept as it failed.
    expect(
      await container.read(musicCatalogProvider.future),
      isA<MusicCatalog>(),
    );
  });

  testVisual('one search covers every source and leads on to music', (
    tester,
  ) async {
    await pumpVisualApp(tester, view: VisualView.phone, location: '/today');
    await tester.tap(find.byTooltip('搜索'));
    await settleVisual(tester);
    await tester.enterText(find.byType(TextField), ' 晴天 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    // Each source in turn down the page, the list built as it scrolls; a
    // heading reads its count after its name.
    for (final heading in ['二创', '动态', '小说', '歌回']) {
      await tester.scrollUntilVisible(
        find.textContaining(RegExp('^$heading')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await settleVisual(tester);
    }
    expect(find.text('晴天'), findsWidgets);

    // The last 查看全部 is the songs'; the music page opens on the title.
    await tester.tap(find.text('查看全部').last);
    await settleVisual(tester);
    expect(find.widgetWithText(TextField, '晴天'), findsOneWidget);
    expect(find.text('小幸运'), findsNothing);
  });

  testVisual('search lists matching calendar events from the device', (
    tester,
  ) async {
    final container = await pumpVisualApp(
      tester,
      view: VisualView.phone,
      location: '/search',
    );
    await tester.runAsync(
      () => container
          .read(calendarEventStoreProvider)
          .writeSnapshot(
            container.read(appEnvironmentProvider).calendarUrl,
            fixtureEvents,
            DateTime.utc(2026, 9, 1),
          ),
    );
    await tester.enterText(find.byType(TextField), '嘉然');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    await tester.scrollUntilVisible(
      find.text('嘉然 · 周六晚间杂谈'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await settleVisual(tester);
    expect(find.textContaining(RegExp('^日程')), findsOneWidget);
    expect(find.text('贝拉 · 舞蹈直播（改期）'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testVisual('kept works that match come first, with their folder', (
    tester,
  ) async {
    final container = await pumpVisualApp(
      tester,
      view: VisualView.phone,
      location: '/search',
    );
    await tester.runAsync(
      () => container
          .read(libraryRepositoryProvider)
          .setCollected(
            const ContentSnapshot(
              identity: ContentIdentity(
                source: ContentSource.bilibiliDynamic,
                value: '777',
              ),
              title: '收好的晴天手书',
              body: '',
              authorName: '画师',
              authorId: '1',
            ),
            'default',
            true,
          ),
    );
    await tester.enterText(find.byType(TextField), '晴天');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    expect(find.textContaining(RegExp('^我的收藏')), findsOneWidget);
    expect(find.text('收好的晴天手书'), findsOneWidget);
    expect(find.textContaining('默认收藏夹'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('收好的晴天手书')).dy,
      lessThan(tester.getTopLeft(find.textContaining(RegExp('^二创'))).dy),
    );

    // Nothing kept matches: no heading for it at all.
    await tester.enterText(find.byType(TextField), '小幸运');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleVisual(tester);
    expect(find.textContaining(RegExp('^我的收藏')), findsNothing);
  });
}
