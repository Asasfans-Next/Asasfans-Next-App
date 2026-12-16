import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/presentation/music_radio_view.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Radio extends Fake implements AsfmApi {
  final requests = <String?>[];
  bool failPicks = false;
  int todayCalls = 0;

  @override
  Future<FmPicks> picks({
    String? mood,
    String? genre,
    int batch = 0,
    int limit = 12,
  }) async {
    requests.add(genre);
    if (failPicks) throw StateError('picks');
    return FmPicks(
      date: DateTime(2026, 12, 15),
      batch: batch,
      items: const [],
      sessions: const {},
    );
  }

  @override
  Future<FmFacets> facets(MusicSongQuery query) async =>
      const FmFacets(0, [], {}, byGenre: {'摇滚': 4, '其他': 8});

  @override
  Future<FmOnThisDay> onThisDay(String monthDay, {int limit = 12}) async {
    todayCalls++;
    return FmOnThisDay(monthDay, 0, const []);
  }

  @override
  Future<FmPage<FmSession>> sessions(
    MusicSessionQuery query, {
    String? cursor,
    int limit = 30,
  }) async => const FmPage([], 0, null);

  @override
  Future<FmPage<FmWork>> works(
    MusicWorkQuery query, {
    String? cursor,
    int limit = 40,
  }) async => const FmPage([], 0, null);

  @override
  Future<List<FmMember>> members() async => const [];

  @override
  Future<List<FmCatalogPlaylist>> playlists() async => const [];
}

Future<void> _show(WidgetTester tester, _Radio api) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [asfmApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: MusicRadioView(header: SizedBox.shrink())),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('曲风按数量排序，重复点选回到精选，切回时复用这一批', (tester) async {
    final api = _Radio();
    await _show(tester, api);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text(i == 1 ? '曲风 · 摇滚' : '曲风'));
      await tester.pumpAndSettle();
      final rock = find.text('摇滚  4');
      expect(
        tester.getCenter(rock).dy,
        lessThan(tester.getCenter(find.text('流行  0')).dy),
      );
      expect(
        tester.getCenter(find.text('其他  8')).dy,
        greaterThan(tester.getCenter(find.text('流行  0')).dy),
      );
      await tester.tap(rock);
      await tester.pumpAndSettle();
    }
    expect(api.requests, [null, '摇滚']);
    expect(
      tester.widget<AppButton>(find.widgetWithText(AppButton, '换一批')).onPressed,
      isNull,
    );
  });

  testWidgets('精选失败就地重试，其他区块保留', (tester) async {
    final api = _Radio()..failPicks = true;
    await _show(tester, api);
    expect(find.text('这组歌没加载出来'), findsOneWidget);
    api.failPicks = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('这一类暂时没有能播放的歌'), findsOneWidget);
    expect(api.todayCalls, 1);
    expect(api.requests, [null, null]);
  });
}
