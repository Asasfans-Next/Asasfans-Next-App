import 'dart:async';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/presentation/music_review_view.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Api extends AsfmApi {
  _Api() : super(Dio());
  Completer<void>? pending;
  @override
  Future<FmStats> stats({int? year}) async {
    await pending?.future;
    return FmStats(
      generatedAt: null,
      totals: (
        performances: year == null ? 39 : 12,
        works: 7,
        sessions: 4,
        playableAudio: 10,
        lyricsCount: 8,
      ),
      byYear: const [
        (year: 2020, performances: 12, works: 5, sessions: 2),
        (year: 2021, performances: 27, works: 6, sessions: 2),
      ],
      byMember: const [
        (member: '嘉然', total: 20, solo: 3, chorus: 17),
        (member: '贝拉', total: 19, solo: 15, chorus: 4),
      ],
      byLanguage: const [(name: '国语', count: 39)],
      topCollaborations: const [
        (pair: '嘉然 × 贝拉', members: ['嘉然', '贝拉'], count: 2),
      ],
      topWorks: const [],
    );
  }
}

Future<ProviderContainer> _show(WidgetTester tester, _Api api) async {
  await tester.binding.setSurfaceSize(const Size(1200, 1300));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            const Scaffold(body: MusicReviewView(header: SizedBox.shrink())),
      ),
      GoRoute(path: '/music', builder: (_, _) => const SizedBox.shrink()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [asfmApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(MusicReviewView)),
    listen: false,
  );
}

Finder get _years => find.byType(AppSegments<String>).first;

void main() {
  testWidgets('切年保留数据，失败回退，重新加载请求原目标年份', (tester) async {
    final api = _Api();
    await _show(tester, api);
    final pending = api.pending = Completer<void>();
    await tester.tap(find.descendant(of: _years, matching: find.text('2020')));
    await tester.pump();
    expect(find.text('正在加载回顾'), findsOneWidget);
    expect(find.text('39'), findsOneWidget);
    pending.completeError(StateError('failed'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegments<String>>(_years).selected, '全部');
    expect(find.text('回顾加载失败'), findsOneWidget);
    api.pending = null;
    await tester.tap(find.text('重新加载'));
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('2021 年'), findsNothing);
    expect(tester.widget<AppSegments<String>>(_years).selected, '2020');
  });

  testWidgets('年度趋势选柱，成员按独唱重排并切换次数', (tester) async {
    await _show(tester, _Api());
    expect(find.text('2021 年'), findsOneWidget);
    await tester.tap(find.text('2020').last);
    await tester.pumpAndSettle();
    expect(find.text('演唱数 12'), findsOneWidget);
    expect(find.text('20 次'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AppSegments<String>).last,
        matching: find.text('独唱'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('15 次'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('贝拉')).dy,
      lessThan(tester.getTopLeft(find.text('嘉然')).dy),
    );
  });

  testWidgets('搭档榜带上年份和两位成员，替换原曲库筛选', (tester) async {
    final container = await _show(tester, _Api());
    container.read(musicSongQueryProvider.notifier).state = (
      q: '旧',
      members: '乃琳',
      year: null,
      sort: 'hot',
      scope: 'all',
      allMembers: false,
      graduated: false,
      mood: null,
      singing: null,
      source: null,
      playableOnly: true,
      biliOnly: false,
      versionType: null,
      language: null,
      genre: null,
      lyricsOnly: false,
      studioOnly: false,
      sungOnly: false,
    );
    await tester.tap(find.descendant(of: _years, matching: find.text('2020')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('嘉然 × 贝拉'));
    await tester.pumpAndSettle();
    final query = container.read(musicSongQueryProvider);
    expect(query.year, '2020');
    expect(query.members, '嘉然,贝拉');
    expect(query.allMembers, isTrue);
    expect(query.q, isEmpty);
    expect(query.playableOnly, isFalse);
    expect(query.sort, musicSongQuery.sort);
  });
}
