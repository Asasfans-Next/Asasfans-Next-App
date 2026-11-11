import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../visual/visual_harness.dart';

void main() {
  setUpAll(Visual.setUp);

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
}
