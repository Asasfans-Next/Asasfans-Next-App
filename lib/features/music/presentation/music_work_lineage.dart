part of 'music_work_page.dart';

class _Lineage extends ConsumerWidget {
  const _Lineage({
    required this.dated,
    required this.member,
    required this.onChanged,
  });
  final List<FmPerformance> dated;
  final String? member;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final current = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final members = [
      for (final name in [...asfmMembers, 'A-SOUL'])
        if (dated.any((song) => _matches(song, name))) name,
    ];
    final years = <int, List<FmPerformance>>{};
    final types = <String>{};
    for (final song in dated.where((song) => _matches(song, member))) {
      (years[song.date!.year] ??= []).add(song);
      types.add(song.versionType);
    }
    final digits = theme.textTheme.labelMedium?.copyWith(
      fontFeatures: AppTheme.tabular,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final target = math.max(36.0, AppTokens.touchTarget(context));
    Widget chip(String name) => AppChoice(
      label: Text(name),
      selected: name == member,
      onSelected: (selected) => onChanged(selected ? name : null),
    );
    Widget mark(String type, Color color) => Icon(
      musicVersionTypes[type]?.$2 ?? AppIcons.music,
      size: 18,
      color: color,
    );
    Widget point(FmPerformance song, [String? row]) {
      final name =
          row ?? (song.members.length == 1 ? song.members.single : 'A-SOUL');
      final active = current == song.id;
      final color = MemberTone.of(name, theme.brightness).text;
      final playable = musicTrackPlayable(ref, song.track);
      final description = [
        '${_date(song.date!)} · ${musicLength(song.duration)}',
        song.members.isEmpty ? 'A-SOUL' : song.members.join('、'),
        musicVersionTypes[song.versionType]?.$1 ?? song.versionType,
        ?_session(song),
      ].join('\n');
      return Tooltip(
        message: description,
        textStyle: theme.textTheme.bodySmall?.copyWith(
          fontFeatures: AppTheme.tabular,
          color: theme.colorScheme.onInverseSurface,
        ),
        decoration: ShapeDecoration(
          color: theme.colorScheme.inverseSurface,
          shape: AppShape.small,
        ),
        child: AppPressable(
          onTap: playable
              ? () => ref
                    .read(musicAudioHandlerProvider)
                    .playPerformance(song.track)
              : null,
          child: SizedBox.square(
            dimension: target,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? AppTheme.brand : theme.colorScheme.surface,
                  border: Border.all(
                    color: active
                        ? AppTheme.brand
                        : color.withValues(alpha: .4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: mark(
                    song.versionType,
                    active
                        ? Colors.white
                        : playable
                        ? color
                        : theme.disabledColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final compact = dated.length <= 2;
    final rowHeight = AppSegments.heightFor(context) + 8;
    final rows = compact ? 1 : members.length;
    Widget yearBand(int year, double yearWidth) {
      final songs = years[year] ?? const <FmPerformance>[];
      final colors = Theme.of(context).colorScheme;
      final width = math.max(yearWidth, songs.length * target);
      final start = DateTime.utc(year);
      final span = DateTime.utc(year + 1).difference(start).inDays;
      final marks = <Widget>[];
      var left = 0.0;
      for (final (index, song) in songs.indexed) {
        final date = song.date!;
        final day = DateTime.utc(
          year,
          date.month,
          date.day,
        ).difference(start).inDays;
        // Leave each later version a full tap target, including same-day duets.
        final x = math.min(
          math.max(day / span * (width - target), left),
          width - target * (songs.length - index),
        );
        left = x + target;
        final lanes = compact
            ? [0]
            : [
                for (final (i, name) in members.indexed)
                  if (_matches(song, name)) i,
              ];
        if (lanes.length > 1) {
          marks.add(
            Positioned(
              left: x + target / 2,
              top: (lanes.first + .5) * rowHeight,
              width: 1,
              height: (lanes.last - lanes.first) * rowHeight,
              child: ColoredBox(color: colors.outline),
            ),
          );
        }
        for (final lane in lanes) {
          marks.add(
            Positioned(
              left: x,
              top: (lane + .5) * rowHeight - target / 2,
              child: point(song, compact ? null : members[lane]),
            ),
          );
        }
      }
      return SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$year', style: digits),
            SizedBox(
              height: rows * rowHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: VerticalDivider(
                        width: 1,
                        color: colors.outlineVariant,
                      ),
                    ),
                  ),
                  for (var i = 0; i < rows; i++)
                    Positioned(
                      top: (i + .5) * rowHeight,
                      left: 0,
                      right: 0,
                      child: Divider(height: 1, color: colors.outlineVariant),
                    ),
                  ...marks,
                ],
              ),
            ),
          ],
        ),
      );
    }

    final wide = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text('版本谱系', style: theme.textTheme.titleLarge),
              if (member != null)
                AppButton(
                  onPressed: () => onChanged(null),
                  child: const Text('显示全体成员'),
                ),
            ],
          ),
          if (compact || !wide)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(spacing: 6, children: members.map(chip).toList()),
            ),
          if (!wide)
            for (final entry in years.entries)
              Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: target,
                    child: Center(child: Text('${entry.key}', style: digits)),
                  ),
                  Expanded(
                    child: Wrap(
                      children: [for (final song in entry.value) point(song)],
                    ),
                  ),
                ],
              )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                if (!compact)
                  Column(
                    children: [
                      for (final name in members)
                        SizedBox(
                          height: rowHeight,
                          child: Center(child: chip(name)),
                        ),
                    ],
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final first = dated.first.date!.year;
                      final last = dated.last.date!.year;
                      final yearWidth = math.max(
                        MediaQuery.textScalerOf(context).scale(60),
                        constraints.maxWidth / (last - first + 1),
                      );
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var year = first; year <= last; year++)
                              yearBand(year, yearWidth),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final type in types)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    mark(type, theme.colorScheme.onSurfaceVariant),
                    Text(
                      musicVersionTypes[type]?.$1 ?? type,
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
