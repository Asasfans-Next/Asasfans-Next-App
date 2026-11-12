import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual/visual_harness.dart';

void main() {
  setUpAll(Visual.setUp);

  testVisual('the current tab again takes its page back to the top', (
    tester,
  ) async {
    await pumpVisualApp(tester, view: VisualView.phone, location: '/today');
    ScrollPosition today() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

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

  testVisual('a channel still leaving keeps its place', (tester) async {
    await pumpVisualApp(tester, view: VisualView.phone, location: '/content');
    ScrollPosition list() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await settleVisual(tester);
    final fanart = list().pixels;
    expect(fanart, greaterThan(0));

    visualRouter(tester).go('/content/videos');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('内容').last);
    await settleVisual(tester);
    visualRouter(tester).go('/content/fanart');
    await settleVisual(tester);
    expect(list().pixels, fanart);
  });

  testVisual('a keyboard picks sections and opens search', (tester) async {
    // Reset in the body: the binding checks it before tear-downs run.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await pumpVisualApp(tester, view: VisualView.wide, location: '/today');
    Future<void> chord(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settleVisual(tester);
    }

    await chord(LogicalKeyboardKey.digit3);
    expect(find.text('搜索歌名'), findsOneWidget);
    await chord(LogicalKeyboardKey.keyF);
    expect(find.text('搜索二创、动态、小说、歌回和日程'), findsOneWidget);
    // Esc leaves from the field it opened on.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleVisual(tester);
    expect(find.text('搜索二创、动态、小说、歌回和日程'), findsNothing);
    expect(find.text('搜索歌名'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
