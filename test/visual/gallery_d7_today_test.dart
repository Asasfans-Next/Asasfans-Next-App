import 'dart:ui' as ui;

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/core/time/local_date_provider.dart';
import 'package:asasfans_next/features/calendar/domain/calendar_agenda.dart';
import 'package:asasfans_next/features/calendar/presentation/calendar_event_widgets.dart';
import 'package:asasfans_next/features/content/presentation/dynamic_card.dart';
import 'package:asasfans_next/features/content/presentation/fanart_card.dart';
import 'package:asasfans_next/features/content/presentation/video_card.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/music/presentation/music_widgets.dart';
import 'package:asasfans_next/features/updates/presentation/updates_bell_button.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:asasfans_next/shared/widgets/app_backdrop.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:asasfans_next/shared/widgets/app_page_bar.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_navigation.dart';
import 'package:asasfans_next/shared/widgets/glass/app_glass_scope.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_policy.dart';
import 'package:asasfans_next/shared/widgets/glass/glass_runtime.dart';
import 'package:asasfans_next/shared/widgets/page_heading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'visual_fixture.dart';
import 'visual_harness.dart';

Future<GlassRuntime> _prepareRuntime(WidgetTester tester) async {
  final runtime = GlassRuntime.device();
  if (ui.ImageFilter.isShaderFilterSupported) {
    await tester.runAsync(() async {
      await runtime.prepare(premium: true);
      await ProgressiveBlur.preload();
    });
  }
  return runtime;
}

/// D7 comparison prototype at 1280 wide: main content in the left column
/// (历史上的今天 / 最新切片 / 随机二创) paired with a 380 px right column
/// holding 接下来 and 最新歌回.
class _D7TodayTwoColumnPrototype extends ConsumerWidget {
  const _D7TodayTwoColumnPrototype();

  static const double _rightColumnWidth = 380.0;
  static const double _columnGap = 24.0;
  static const double _sectionGap = AppTokens.sectionGap - 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(localDateProvider);
    final now = ref.watch(currentTimeProvider)();
    final theme = Theme.of(context);
    final dateTitle =
        '${day.month}月${day.day}日 星期${'一二三四五六日'[day.weekday - 1]}';
    final todayEvents = CalendarAgenda.onDay(fixtureEvents, day);
    var upcomingEvents = todayEvents;
    var showDay = false;
    if (upcomingEvents.isEmpty) {
      for (var offset = 1; offset <= 7; offset++) {
        final nextDay = CalendarAgenda.onDay(
          fixtureEvents.where((event) => !event.isCancelled),
          day.add(Duration(days: offset)),
        );
        if (nextDay.isNotEmpty) {
          upcomingEvents = nextDay;
          showDay = true;
          break;
        }
      }
    }
    final hour = now.toLocal().hour;
    final greeting = switch (hour) {
      < 5 => '夜深了',
      < 11 => '早上好',
      < 13 => '中午好',
      < 18 => '下午好',
      < 23 => '晚上好',
      _ => '夜深了',
    };
    final sessions = musicSessions(fixtureSongs);
    final latestSession = sessions.first;
    final anniversaries = musicEarlierYears(sessions, day);
    final sessionDate = latestSession.date;
    final sessionDay =
        '${sessionDate.month}月${sessionDate.day}日 '
        '星期${'一二三四五六日'[sessionDate.weekday - 1]}';

    return AppBackdrop(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: AppSidebar.width + 24,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: AppSidebar(
                selected: 0,
                onSelect: (_) {},
                onTools: () {},
              ),
            ),
          ),
          Expanded(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              extendBodyBehindAppBar: true,
              appBar: AppPageBar.root(
                title: Text(dateTitle),
                floatingGlass: true,
                actions: [
                  AppButton.icon(
                    tooltip: '搜索',
                    onPressed: () {},
                    icon: const Icon(AppIcons.search),
                  ),
                  const UpdatesBellButton(),
                  AppButton.icon(
                    tooltip: '刷新今日',
                    onPressed: () {},
                    icon: const Icon(AppIcons.refresh),
                  ),
                ],
              ),
              body: Builder(
                builder: (context) {
                  final insets = pageInsets(context, horizontal: 24);
                  return SingleChildScrollView(
                    padding: insets,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        RootHeading(
                          title: dateTitle,
                          subtitle: Text.rich(
                            TextSpan(
                              text: '$greeting，',
                              children: [
                                if (todayEvents.isEmpty)
                                  const TextSpan(text: '今天没有安排')
                                else ...[
                                  const TextSpan(text: '今天有 '),
                                  TextSpan(
                                    text: '${todayEvents.length}',
                                    style: TextStyle(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: AppTheme.tabular,
                                    ),
                                  ),
                                  const TextSpan(text: ' 项安排'),
                                ],
                              ],
                            ),
                          ),
                          fadeOutOnScroll: true,
                        ),
                        const SizedBox(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                key: const ValueKey('d7-left-column'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SectionHeading(title: '历史上的今天'),
                                  const SizedBox(height: 6),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: DynamicCard(
                                            post: fixtureDynamics.first,
                                            historyPreview: true,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: DynamicCard(
                                            post: fixtureDynamics.last,
                                            historyPreview: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: _sectionGap),
                                  SectionHeading(
                                    title: '最新切片',
                                    action: '查看切片',
                                    onAction: () {},
                                  ),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final columns =
                                          constraints.maxWidth >= 660 ? 2 : 1;
                                      final tileWidth = columns == 2
                                          ? (constraints.maxWidth - 20) / 2
                                          : constraints.maxWidth;
                                      return Wrap(
                                        spacing: 20,
                                        children: [
                                          for (final video
                                              in fixtureVideos.take(4))
                                            SizedBox(
                                              width: tileWidth,
                                              child: VideoRow(video: video),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                  const SizedBox(height: _sectionGap),
                                  SectionHeading(
                                    title: '随机二创',
                                    trailing: [
                                      AppButton.icon(
                                        tooltip: '换一批',
                                        onPressed: () {},
                                        icon: const Icon(
                                          AppIcons.refresh,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      AppButton(
                                        primary: true,
                                        onPressed: () {},
                                        child: const Text('一直刷'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      const columns = 3;
                                      const gap = AppTokens.itemGap;
                                      final tile =
                                          (constraints.maxWidth -
                                              gap * (columns - 1)) /
                                          columns;
                                      return Wrap(
                                        spacing: gap,
                                        runSpacing: gap + 4,
                                        children: [
                                          for (final item
                                              in fixtureFanart.take(6))
                                            SizedBox(
                                              width: tile,
                                              child: FanartCard(
                                                item: item,
                                                uniform: true,
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: _columnGap),
                            SizedBox(
                              key: const ValueKey('d7-right-column'),
                              width: _rightColumnWidth,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SectionHeading(
                                    title: '接下来',
                                    action: '日历',
                                    onAction: () {},
                                  ),
                                  const SizedBox(height: 4),
                                  AppCard(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      12,
                                      8,
                                      8,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        CalendarWeekStrip(
                                          selected: day,
                                          today: day,
                                          events: fixtureEvents,
                                          onSelect: (_) {},
                                        ),
                                        const Padding(
                                          padding: EdgeInsets.fromLTRB(
                                            8,
                                            10,
                                            8,
                                            6,
                                          ),
                                          child: Divider(height: 1),
                                        ),
                                        for (final (index, event)
                                            in upcomingEvents.take(2).indexed)
                                          CalendarAgendaRow(
                                            event: event,
                                            showDay: showDay,
                                            today: day,
                                            now: now,
                                            highlight: index == 0,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: _sectionGap),
                                  SectionHeading(
                                    title: '最新歌回',
                                    action: '音乐',
                                    onAction: () {},
                                  ),
                                  AppCard(
                                    padding: EdgeInsets.zero,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            16,
                                            16,
                                            16,
                                            8,
                                          ),
                                          child: Row(
                                            children: [
                                              MusicCover(
                                                members: latestSession.members,
                                                size: 48,
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      sessionDay,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontFeatures:
                                                                AppTheme
                                                                    .tabular,
                                                          ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${latestSession.members.join('、')} · ${latestSession.tracks.length} 首',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                            fontFeatures:
                                                                AppTheme
                                                                    .tabular,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              AppButton.withIcon(
                                                primary: true,
                                                onPressed: () {},
                                                icon: const Icon(AppIcons.play),
                                                label: const Text('播放这天'),
                                              ),
                                            ],
                                          ),
                                        ),
                                        for (final track
                                            in latestSession.tracks.take(3))
                                          MusicSongTile(
                                            track: track,
                                            selected: false,
                                            onPlay: () {},
                                          ),
                                        if (anniversaries.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              16,
                                              4,
                                              16,
                                              14,
                                            ),
                                            child: Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  '往年今天',
                                                  style: theme
                                                      .textTheme
                                                      .labelLarge
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                                for (final item
                                                    in anniversaries)
                                                  AppChoice(
                                                    label: Text(
                                                      '${item.date.year} · ${item.tracks.length} 首',
                                                      style: const TextStyle(
                                                        fontFeatures:
                                                            AppTheme.tabular,
                                                      ),
                                                    ),
                                                    avatar: const Icon(
                                                      AppIcons.play,
                                                      size: 18,
                                                    ),
                                                    selected: false,
                                                    onSelected: (_) {},
                                                  ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _pumpPrototype(
  WidgetTester tester,
  VisualView view,
) async {
  view.apply(tester);
  final runtime = await _prepareRuntime(tester);
  await tester.pumpWidget(
    visualRoot(
      ProviderScope(
        overrides: visualOverrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.resolve(view.brightness),
          home: AppGlassScope(
            runtime: runtime,
            mode: GlassMaterialMode.liquid,
            detail: GlassDetail.full,
            transparencyOverride: SystemTransparency.allowed,
            child: const _D7TodayTwoColumnPrototype(),
          ),
        ),
      ),
    ),
  );
  await settleVisual(tester);
}

void main() {
  setUpAll(Visual.setUp);

  for (final view in [VisualView.wide, VisualView.wide.dark]) {
    testVisual('D7 wide two-column today prototype ${view.name}', (
      tester,
    ) async {
      await _pumpPrototype(tester, view);
      expect(tester.takeException(), isNull);

      final left = tester.getRect(find.byKey(const ValueKey('d7-left-column')));
      final right = tester.getRect(
        find.byKey(const ValueKey('d7-right-column')),
      );
      expect(right.left, greaterThan(left.right));
      expect(
        tester.getRect(find.text('接下来')).left,
        greaterThanOrEqualTo(right.left),
      );
      expect(
        tester.getRect(find.text('最新歌回')).left,
        greaterThanOrEqualTo(right.left),
      );
      expect(
        tester.getRect(find.text('历史上的今天')).right,
        lessThanOrEqualTo(left.right + 1),
      );

      await shoot(
        tester,
        'd7-today-two-column',
        view,
        notes: 'D7 prototype: left main content + right 接下来 & 最新歌回 at 1280px',
      );
    });
  }
}
