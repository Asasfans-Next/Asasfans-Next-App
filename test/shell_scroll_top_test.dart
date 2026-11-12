import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual/visual_harness.dart';

void main() {
  setUpAll(Visual.setUp);

  testVisual('the current tab again takes its page back to the top', (
    tester,
  ) async {
    await pumpVisualApp(tester, view: VisualView.phone, location: '/today');
    ScrollPosition today() => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;

    // Another section scrolled, then left: its place is its own.
    await tester.tap(find.text('音乐').last);
    await settleVisual(tester);
    await tester.drag(find.text('小幸运').first, const Offset(0, -200));
    await settleVisual(tester);
    final music = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(music, greaterThan(0));

    await tester.tap(find.text('今日').last);
    await settleVisual(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await settleVisual(tester);
    expect(today().pixels, greaterThan(0));
    await tester.tap(find.text('今日').last);
    await settleVisual(tester);
    expect(today().pixels, 0);

    await tester.tap(find.text('音乐').last);
    await settleVisual(tester);
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels,
      music,
    );
  });
}
