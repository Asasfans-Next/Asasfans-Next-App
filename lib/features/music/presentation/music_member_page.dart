import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import 'music_browse_views.dart';
import 'music_catalog_pages.dart';

class MusicMemberPage extends ConsumerWidget {
  const MusicMemberPage({super.key, required this.name});
  final String name;

  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => musicDetailPage(ref, '成员', musicMemberProvider(name), (member) {
    final theme = Theme.of(context);
    final tone = MemberTone.of(member.name, theme.brightness);
    final maximum = member.byYear.fold(1, (n, item) => math.max(n, item.count));
    final number = theme.textTheme.titleLarge?.copyWith(
      fontFeatures: AppTheme.tabular,
    );
    const digits = TextStyle(fontFeatures: AppTheme.tabular);
    const gap = EdgeInsets.only(top: 20);
    return [
      SliverToBoxAdapter(
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              musicHeading(
                context,
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: tone.color, width: 2),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: ContentAvatar(
                      name: member.name,
                      size: 60,
                      image: member.avatar == null
                          ? null
                          : Uri.tryParse(member.avatar!),
                    ),
                  ),
                ),
                member.name,
                [if (member.englishName.isNotEmpty) member.englishName],
              ),
              Row(
                children: [
                  for (final (label, count) in [
                    ('演唱', member.performances),
                    ('作品', member.works),
                    ('场次', member.sessions),
                    ('独唱', member.solos),
                  ])
                    Expanded(
                      child: Column(
                        children: [
                          Text('$count', style: number),
                          Text(label, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                ],
              ),
              if (member.firstDate != null || member.lastDate != null)
                musicDateRange(context, member.firstDate, member.lastDate),
            ],
          ),
        ),
      ),
      if (member.byYear.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '各年演唱',
            margin: gap,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  columnWidths: const {
                    0: IntrinsicColumnWidth(),
                    2: IntrinsicColumnWidth(),
                  },
                  children: [
                    for (final item in member.byYear)
                      TableRow(
                        children: [
                          Text(
                            '${item.year}',
                            style: digits,
                            semanticsLabel: '${item.year} 年',
                          ),
                          ExcludeSemantics(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              child: LinearProgressIndicator(
                                value: item.count / maximum,
                                color: tone.color,
                                backgroundColor: tone.wash,
                                minHeight: 8,
                              ),
                            ),
                          ),
                          Text(
                            '${item.count}',
                            style: digits,
                            textAlign: TextAlign.end,
                            semanticsLabel: '演唱 ${item.count} 次',
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (member.topWorks.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '唱得最多',
            margin: gap,
            children: [
              for (final work in member.topWorks)
                musicWorkRow(context, work, member: true),
            ],
          ),
        ),
      if (member.partners.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '常合作',
            margin: gap,
            children: [
              for (final partner in member.partners)
                AppRow(
                  title: Text(
                    partner.name,
                    style: TextStyle(
                      color: MemberTone.of(partner.name, theme.brightness).text,
                    ),
                  ),
                  value: Text('${partner.count} 次', style: digits),
                ),
            ],
          ),
        ),
      if (member.recentSessions.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '最近场次',
            margin: gap,
            children: [
              for (final session in member.recentSessions)
                musicSessionRow(context, session),
            ],
          ),
        ),
      if (member.originalWorks.isNotEmpty)
        SliverToBoxAdapter(
          child: AppSection(
            header: '原创作品',
            margin: gap,
            children: [
              for (final work in member.originalWorks)
                musicWorkRow(context, work),
            ],
          ),
        ),
    ];
  });
}
