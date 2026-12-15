import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:asasfans_next/features/music/application/music_audio_handler.dart';
import 'package:asasfans_next/features/music/application/music_providers.dart';
import 'package:asasfans_next/features/music/data/music_stream_repository.dart';
import 'package:asasfans_next/features/search/presentation/global_search_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visual/visual_fixture.dart';
import 'visual/visual_harness.dart';

/// A queue that only notes which way it was skipped.
class _Skips extends MusicAudioHandler {
  _Skips() : super(MusicStreamRepository(Dio())) {
    restore(fixtureSongs, index: 1);
  }
  final skips = <String>[];
  @override
  Future<void> skipToNext() async => skips.add('next');
  @override
  Future<void> skipToPrevious() async => skips.add('previous');
}

void main() {
  setUpAll(Visual.setUp);

  testVisual('the current tab again takes its page back to the top', (
    tester,
  ) async {
    await pumpVisualApp(tester, view: VisualView.phone, location: '/today');
    ScrollPosition today() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

    // Another section scrolled, then left: its place is its own.
    await tester.tap(find.text('电台').last);
    await settleVisual(tester);
    await tester.tap(find.text('曲库'));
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

    await tester.tap(find.text('电台').last);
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
    expect(find.text('搜索曲库'), findsOneWidget);
    await chord(LogicalKeyboardKey.keyF);
    expect(find.text('搜索二创、动态、小说、曲库和日程'), findsOneWidget);
    // An input method still composing keeps Esc for itself.
    final field = tester.widget<EditableText>(find.byType(EditableText));
    field.controller.value = const TextEditingValue(
      text: 'jiaran',
      composing: TextRange(start: 0, end: 6),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleVisual(tester);
    expect(find.byType(GlobalSearchPage), findsOneWidget);
    field.controller.value = const TextEditingValue(text: '嘉然');
    await tester.pump();
    // Esc leaves from the field it opened on.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleVisual(tester);
    expect(find.byType(GlobalSearchPage), findsNothing);
    expect(find.text('搜索曲库'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testVisual('a keyboard changes song, as desktop players do', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final skips = _Skips();
    await pumpVisualApp(
      tester,
      view: VisualView.wide,
      location: '/today',
      overrides: [
        ...visualOverrides(),
        musicAudioHandlerProvider.overrideWith((ref) => skips),
      ],
    );
    Future<void> chord(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settleVisual(tester);
    }

    await chord(LogicalKeyboardKey.arrowRight);
    await chord(LogicalKeyboardKey.arrowLeft);
    expect(skips.skips, ['next', 'previous']);

    // In a text field the arrows still move by word.
    await chord(LogicalKeyboardKey.digit3);
    await tester.enterText(find.byType(TextField).first, '小幸运 晴天');
    await tester.pump();
    final field = tester.widget<EditableText>(find.byType(EditableText).first);
    field.controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();
    await chord(LogicalKeyboardKey.arrowRight);
    expect(skips.skips, ['next', 'previous']);
    expect(field.controller.selection.baseOffset, greaterThan(0));
    debugDefaultTargetPlatformOverride = null;
  });
}
