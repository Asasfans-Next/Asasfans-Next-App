import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/page_heading.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';

final _reviewYear = StateProvider<int?>((ref) => null);

class MusicReviewView extends ConsumerStatefulWidget {
  const MusicReviewView({super.key, required this.header});
  final Widget header;

  @override
  ConsumerState<MusicReviewView> createState() => _MusicReviewViewState();
}

class _MusicReviewViewState extends ConsumerState<MusicReviewView> {
  late int? _requested = ref.read(_reviewYear);

  Future<void> _refresh(int? year) async {
    setState(() => _requested = year);
    // The watched provider displays the error as well as retained data.
    await ref
        .refresh(musicStatsProvider(year).future)
        .then<void>((_) {}, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final year = ref.watch(_reviewYear);
    final current = ref.watch(musicStatsProvider(year));
    final target = _requested;
    final request = ref.watch(musicStatsProvider(target));
    if (year != target) {
      ref.listen(musicStatsProvider(target), (_, next) {
        if (next is AsyncData<FmStats> && _requested == target) {
          ref.read(_reviewYear.notifier).state = target;
        }
      });
    }
    final selected = request.hasError && !request.isLoading ? year : target;
    final stats = current.valueOrNull;
    // The radio reviews only the years with counted performances and turns
    // any other year away; every answer lists the years. The bar waits for
    // them, so it never shows a shorter list first.
    final byYear = (stats ?? request.valueOrNull)?.byYear;
    final years = [
      '全部',
      for (final row
          in (byYear ?? const []).where((row) => row.performances > 0).toList()
            ..sort((a, b) => b.year.compareTo(a.year)))
        '${row.year}',
    ];
    return MusicSectionScroll(
      section: MusicSection.review,
      header: widget.header,
      onRefresh: () => _refresh(selected),
      slivers: (context, gutter) => [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                if (byYear != null)
                  AppSegments<String>(
                    values: years,
                    labelOf: (v) => v,
                    selected: selected?.toString() ?? '全部',
                    onChanged: (v) {
                      final next = int.tryParse(v);
                      if (next == target && request.hasError) {
                        _refresh(next);
                      } else {
                        setState(() => _requested = next);
                      }
                    },
                  ),
                if (request.isLoading)
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [AppLoading.inline(), Text('正在加载回顾')],
                  )
                else if (request.hasError)
                  AppError(
                    message: '回顾加载失败',
                    compact: stats != null,
                    retryLabel: '重新加载',
                    onRetry: () => _refresh(target),
                  ),
                if (stats != null)
                  _Dashboard(
                    key: const ValueKey('review'),
                    stats: stats,
                    year: year,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _number(int n) => n.toString().replaceAllMapped(
  RegExp(r'\d(?=(\d{3})+$)'),
  (m) => '${m[0]},',
);

Widget _columns(int count, List<Widget> children) => LayoutBuilder(
  builder: (context, bounds) => Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      for (final child in children)
        SizedBox(
          width: (bounds.maxWidth - 12 * (count - 1)) / count,
          child: child,
        ),
    ],
  ),
);

Widget _panel(String title, List<Widget> children) => AppCard(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      SectionHeading(title: title),
      ...children,
    ],
  ),
);

Widget _key(Color color, String label) => Row(
  mainAxisSize: MainAxisSize.min,
  spacing: 6,
  children: [
    DecoratedBox(
      decoration: ShapeDecoration(shape: AppShape.circle, color: color),
      child: const SizedBox.square(dimension: 10),
    ),
    Text(label),
  ],
);

Widget _meter(List<(int, Color)> parts, {int remainder = 0}) {
  final total = parts.fold<int>(0, (sum, p) => sum + p.$1);
  if (total == 0) return const SizedBox(height: 10);
  return SizedBox(
    height: 10,
    child: Row(
      children: [
        Expanded(
          flex: total,
          child: AppShape.clip(
            AppTokens.smallRadius,
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (value, color) in parts)
                  if (value > 0)
                    Expanded(
                      flex: value,
                      child: ColoredBox(color: color),
                    ),
              ],
            ),
          ),
        ),
        if (remainder > 0) Spacer(flex: remainder),
      ],
    ),
  );
}

class _Dashboard extends ConsumerWidget {
  const _Dashboard({super.key, required this.stats, required this.year});
  final FmStats stats;
  final int? year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void songs({
      String? language,
      List<String>? pair,
      bool playable = false,
      bool lyrics = false,
    }) {
      const q = musicSongQuery;
      openMusicSection(
        context,
        ref,
        MusicSection.songs,
        songs: (
          q: q.q,
          scope: q.scope,
          sort: q.sort,
          graduated: q.graduated,
          mood: q.mood,
          singing: q.singing,
          source: q.source,
          versionType: q.versionType,
          genre: q.genre,
          biliOnly: q.biliOnly,
          studioOnly: q.studioOnly,
          sungOnly: q.sungOnly,
          year: year?.toString(),
          language: language,
          playableOnly: playable,
          lyricsOnly: lyrics,
          members: pair == null
              ? q.members
              : [
                  ...asfmMembers.where(pair.contains),
                  ...pair.where((name) => !asfmMembers.contains(name)),
                ].join(','),
          allMembers: pair != null,
        ),
      );
    }

    void sessions() {
      const q = musicSessionQuery;
      openMusicSection(
        context,
        ref,
        MusicSection.sessions,
        sessions: (
          q: q.q,
          members: q.members,
          sort: q.sort,
          songsOnly: false,
          year: year?.toString(),
        ),
      );
    }

    final t = stats.totals;
    final metrics = <(String, int, VoidCallback)>[
      ('演唱数', t.performances, songs),
      (
        '作品数',
        t.works,
        () => openMusicSection(
          context,
          ref,
          MusicSection.works,
          works: musicWorkQuery,
        ),
      ),
      ('场次数', t.sessions, sessions),
      ('可播放数', t.playableAudio, () => songs(playable: true)),
      ('有歌词数', t.lyricsCount, () => songs(lyrics: true)),
    ];
    final theme = Theme.of(context);
    final pairs = stats.topCollaborations.take(5);
    final maxPair = pairs.fold(1, (n, p) => math.max(n, p.count));
    Color tone(String member) =>
        AppTheme.memberColors[member] ?? theme.colorScheme.primary;
    final wide = MediaQuery.sizeOf(context).width >= AppTokens.medium;
    return DefaultTextStyle.merge(
      style: const TextStyle(fontFeatures: AppTheme.tabular),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          _columns(wide ? 5 : 2, [
            for (final (label, count, tap) in metrics)
              AppPressable(
                onTap: tap,
                shape: AppShape.card,
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(label, style: theme.textTheme.bodyMedium),
                      Text(
                        _number(count),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ]),
          _columns(wide ? 2 : 1, [
            _Trend(stats: stats, year: year),
            _languages(theme.colorScheme, (name) => songs(language: name)),
            _Members(stats: stats),
            _panel('合唱搭档榜', [
              if (pairs.isEmpty) const Text('这一年暂无合唱记录'),
              for (final p in pairs)
                AppPressable(
                  onTap: () => songs(pair: p.members),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      spacing: 8,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(p.pair)),
                            Text('${_number(p.count)} 次'),
                          ],
                        ),
                        _meter([
                          for (final member in p.members)
                            (p.count, tone(member)),
                        ], remainder: (maxPair - p.count) * p.members.length),
                      ],
                    ),
                  ),
                ),
            ]),
          ]),
          _panel('唱得最多的作品', [
            if (stats.topWorks.isEmpty)
              const Text('这一年暂无演唱记录')
            else
              _columns(wide ? 3 : 1, [
                for (final work in stats.topWorks.take(12))
                  AppPressable(
                    onTap: () => context.push(musicWorkPath(work.id)),
                    child: Row(
                      spacing: 10,
                      children: [
                        musicArtwork(
                          context,
                          width: 52,
                          cover: work.cover,
                          frame: work.frame,
                          members: work.members,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                work.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              Text('唱过 ${_number(work.count)} 次'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
          ]),
        ],
      ),
    );
  }

  Widget _languages(ColorScheme c, ValueChanged<String> open) {
    final rows = stats.byLanguage;
    final total = rows.fold(0, (n, row) => n + row.count);
    final tones = {
      '国语': c.primary,
      '英语': c.secondary,
      '日语': c.inversePrimary,
      '粤语': c.onSurfaceVariant,
      '韩语': c.primaryContainer,
      '其他': c.outline,
      '多语': c.onPrimaryContainer,
      '未知': c.outlineVariant,
    };
    Color tone(String name) => tones[name] ?? c.onSurface;
    return _panel('语种分布', [
      if (total == 0)
        const Text('这一年暂无语种数据')
      else ...[
        _meter([for (final row in rows) (row.count, tone(row.name))]),
        for (final row in rows)
          AppPressable(
            onTap: () => open(row.name),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  _key(tone(row.name), row.name),
                  const Spacer(),
                  Text(
                    '${_number(row.count)} · ${(100 * row.count / total).toStringAsFixed(1)}%',
                  ),
                ],
              ),
            ),
          ),
      ],
    ]);
  }
}

class _Trend extends StatefulWidget {
  const _Trend({required this.stats, required this.year});
  final FmStats stats;
  final int? year;
  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  String _mode = '全部对比';
  int? _highlight;

  @override
  Widget build(BuildContext context) {
    final rows =
        widget.stats.byYear
            .where((r) => widget.year == null || r.year == widget.year)
            .toList()
          ..sort((a, b) => a.year.compareTo(b.year));
    final modes = AppSegments<String>(
      values: const ['全部对比', '作品数', '场次数'],
      labelOf: (v) => v,
      selected: _mode,
      onChanged: (value) => setState(() => _mode = value),
    );
    if (rows.isEmpty) return _panel('年度趋势', [modes, const Text('这一年暂无演唱数据')]);
    final active =
        rows.where((r) => r.year == _highlight).firstOrNull ??
        rows.reduce((a, b) => a.performances >= b.performances ? a : b);
    final c = Theme.of(context).colorScheme;
    final activeIndex = rows.indexOf(active);
    final series = [
      if (_mode == '全部对比')
        ('演唱数', c.primary, [for (final r in rows) r.performances]),
      if (_mode != '场次数') ('作品数', c.secondary, [for (final r in rows) r.works]),
      if (_mode != '作品数')
        ('场次数', c.outline, [for (final r in rows) r.sessions]),
    ];
    final peak = series.expand((s) => s.$3).fold(1, math.max);
    final step = math.max(
      1,
      math.pow(10, peak.toString().length - 1).toInt() ~/ 2,
    );
    final upper = (peak / step).ceil() * step;
    final label = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: c.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final width = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(label.fontSize!) * 4,
    );
    const height = 144.0;
    return _panel('年度趋势', [
      modes,
      Wrap(
        spacing: 10,
        runSpacing: 6,
        children: [
          Text('${active.year} 年'),
          for (final (name, color, values) in series)
            _key(color, '$name ${_number(values[activeIndex])}'),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_number(upper), style: label),
                Text(
                  upper.isEven ? _number(upper ~/ 2) : '${upper / 2}',
                  style: label,
                ),
                Text('0', style: label),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                SizedBox(
                  height: height,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Divider(height: 1),
                      Divider(height: 1),
                      Divider(height: 1),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, bounds) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, row) in rows.indexed)
                          AppPressable(
                            selected: row == active,
                            semanticLabel: [
                              '${row.year} 年',
                              for (final s in series) '${s.$1} ${s.$3[i]}',
                            ].join('，'),
                            onTap: () => setState(() => _highlight = row.year),
                            child: SizedBox(
                              width: math.max(
                                width,
                                bounds.maxWidth / rows.length,
                              ),
                              child: Column(
                                spacing: 6,
                                children: [
                                  SizedBox(
                                    height: height,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      spacing: 2,
                                      children: [
                                        for (final (_, color, values) in series)
                                          SizedBox(
                                            width: series.length == 1 ? 24 : 10,
                                            height: values[i] == 0
                                                ? 0
                                                : math.max(
                                                    2,
                                                    height * values[i] / upper,
                                                  ),
                                            child: DecoratedBox(
                                              decoration: ShapeDecoration(
                                                color: color,
                                                shape: AppShape.verticalTop(
                                                  AppTokens.smallRadius,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${row.year}',
                                    style: label.copyWith(
                                      color: row == active
                                          ? c.primary
                                          : c.onSurfaceVariant,
                                      fontWeight: row == active
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      fontFeatures: AppTheme.tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ]);
  }
}

class _Members extends StatefulWidget {
  const _Members({required this.stats});
  final FmStats stats;
  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends State<_Members> {
  String _sort = '总演唱';

  @override
  Widget build(BuildContext context) {
    final members =
        widget.stats.byMember
            .map(
              (r) => (
                row: r,
                count: switch (_sort) {
                  '独唱' => r.solo,
                  '合唱' => r.chorus,
                  _ => r.total,
                },
              ),
            )
            .toList()
          ..sort(
            (a, b) => a.count == b.count
                ? b.row.total.compareTo(a.row.total)
                : b.count.compareTo(a.count),
          );
    final maxTotal = members.fold(1, (n, item) => math.max(n, item.row.total));
    final c = Theme.of(context).colorScheme;
    Color tone(String name) => AppTheme.memberColors[name] ?? c.primary;
    Color solo(Color color) => color.withValues(alpha: .35);
    return _panel('成员演唱', [
      AppSegments<String>(
        values: const ['总演唱', '独唱', '合唱'],
        labelOf: (v) => v,
        selected: _sort,
        onChanged: (value) => setState(() => _sort = value),
      ),
      Wrap(
        spacing: 16,
        children: [
          _key(c.onSurfaceVariant, '合唱'),
          _key(solo(c.onSurfaceVariant), '独唱'),
        ],
      ),
      for (final (:row, :count) in members)
        AppPressable(
          onTap: () => context.push(musicMemberPath(row.member)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              spacing: 6,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        children: [
                          Text(
                            row.member,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '独唱 ${_number(row.solo)} · 合唱 ${_number(row.chorus)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontFeatures: AppTheme.tabular),
                          ),
                        ],
                      ),
                    ),
                    Text('${_number(count)} 次'),
                  ],
                ),
                _meter([
                  (row.chorus, tone(row.member)),
                  (row.solo, solo(tone(row.member))),
                ], remainder: maxTotal - row.total),
              ],
            ),
          ),
        ),
    ]);
  }
}
