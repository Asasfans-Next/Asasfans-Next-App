part of 'music_songs_view.dart';

bool _canGroup(MusicSongQuery q) =>
    q.sort == 'newest' &&
    q.q.trim().isEmpty &&
    q.language == null &&
    q.genre == null &&
    q.mood == null &&
    q.versionType == null &&
    q.source == null &&
    q.singing == null &&
    !q.playableOnly &&
    !q.studioOnly &&
    !q.biliOnly &&
    !q.lyricsOnly;

String _dayHeading(DateTime? date) {
  if (date == null) return '没有日期';
  final year = DateTime.now().toUtc().add(const Duration(hours: 8)).year;
  final prefix = date.year == year ? '' : '${date.year}年';
  return '$prefix${date.month}月${date.day}日 星期${'一二三四五六日'[date.weekday - 1]}';
}

/// Days are set in the title face, as the page titles are.
TextStyle? _dayStyle(BuildContext context, DateTime? day) => Theme.of(context)
    .textTheme
    .titleMedium
    ?.copyWith(fontFamily: day == null ? null : AppTheme.titleFamily);

Widget _songGroups(
  BuildContext context,
  WidgetRef ref,
  MusicPagedList<MusicTrack> songs,
  MusicSongQuery query,
  bool bySession,
  String? currentId,
) {
  final tracks = songs.items;
  final api = ref.read(asfmApiProvider);
  Widget row(int index) {
    final track = tracks[index];
    final item = api.seen(track.id);
    final note = [
      if (item?.replayAnchor case final anchor?
          when bySession && track.sessionId != null)
        '录播 ${musicLength(anchor.start)}',
      ?item?.originalArtist,
    ].join(' · ');
    return MusicSongTile(
      track: track,
      keyword: query.q,
      selected: track.id == currentId,
      dated: !bySession && query.sort != 'newest' && query.sort != 'oldest',
      note: note,
      onPlay: () {
        if (track.id == currentId || item?.hasAudio == false) {
          unawaited(playMusicList(ref, tracks, index));
        } else {
          unawaited(
            ref
                .read(musicAudioHandlerProvider)
                .playCatalog(api, query, start: track.id),
          );
        }
      },
    );
  }

  if (query.sort == 'hot' || query.sort == 'duration') {
    return DecoratedSliver(
      decoration: AppCard.decorationOf(context, lift: false),
      sliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (_, index) =>
            musicSongDivided(index, row(index), count: tracks.length),
      ),
    );
  }

  DateTime? day(MusicTrack track) => query.sort == 'newest'
      ? songs.sessions[track.sessionId]?.date ?? track.date
      : track.date;
  Object? key(MusicTrack track) => bySession ? track.sessionId : day(track);
  // Ranges keep the original queue indices when pages meet inside a group.
  final starts = [
    0,
    for (var i = 1; i < tracks.length; i++)
      if (key(tracks[i]) != key(tracks[i - 1])) i,
    tracks.length,
  ];
  return SliverList.builder(
    itemCount: starts.length - 1,
    itemBuilder: (context, index) {
      final start = starts[index];
      final end = starts[index + 1];
      final first = tracks[start];
      final headingStyle = Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontFeatures: AppTheme.tabular);
      final rows = [for (var i = start; i < end; i++) row(i)];
      if (!bySession) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(
                _dayHeading(day(first)),
                style: _dayStyle(context, day(first)),
              ),
              musicSongGroup(rows),
            ],
          ),
        );
      }
      final group = tracks.sublist(start, end);
      final id = first.sessionId;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (id != null)
                _sessionHeader(context, ref, id, songs.sessions[id], group)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Text(
                    '${group.map((track) => _versions[track.versionType]).whereType<String>().toSet().join('、')} · ${group.length} 首',
                    style: headingStyle,
                  ),
                ),
              for (final (i, tile) in rows.indexed) musicSongDivided(i, tile),
            ],
          ),
        ),
      );
    },
  );
}

List<String> _headMembers(List<MusicTrack> tracks, List<String> members) {
  final counts = <String, int>{};
  String key(MusicTrack track) => ([...track.members]..sort()).join('、');
  for (final track in tracks) {
    final names = key(track);
    counts[names] = (counts[names] ?? 0) + 1;
  }
  if (counts.length > 1) {
    for (final entry in counts.entries) {
      if (entry.value * 2 > tracks.length) {
        return tracks.firstWhere((track) => key(track) == entry.key).members;
      }
    }
  }
  return members;
}

Widget _sessionHeader(
  BuildContext context,
  WidgetRef ref,
  String id,
  FmSession? session,
  List<MusicTrack> tracks,
) {
  final first = tracks.first;
  final item = ref.read(asfmApiProvider).seen(first.id);
  final title = musicSessionTitle(session?.title ?? item?.replayTitle ?? '');
  final date = session?.date ?? first.date;
  final hour = title.hour;
  final total = session?.songCount ?? tracks.length;
  final count = total == tracks.length
      ? '$total 首'
      : '${tracks.length} / $total 首';
  final members = _headMembers(
    tracks,
    session?.members ?? {for (final track in tracks) ...track.members}.toList(),
  );
  final bvid = session?.replayBvid ?? item?.replayBvid;
  final replay =
      session?.replayUrl ?? (bvid == null ? null : biliVideoLink(bvid));
  final theme = Theme.of(context);
  final style = theme.textTheme.bodySmall?.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
    fontFeatures: AppTheme.tabular,
  );
  void open() => unawaited(context.push(musicSessionPath(id)));
  final info = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      AppPressable(
        onTap: open,
        child: Text(
          title.name.isEmpty ? _dayHeading(date) : title.name,
          style: title.name.isEmpty
              ? _dayStyle(context, date)
              : theme.textTheme.titleMedium,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (title.tags.isNotEmpty || members.isNotEmpty)
        MemberNames(
          members: members,
          label: [
            if (title.tags.isNotEmpty) title.tags.join(' '),
            if (members.isNotEmpty) members.join('、'),
          ].join(' · '),
          style: style,
        ),
      Text(
        [
          if (title.name.isNotEmpty && date != null) _dayHeading(date),
          if (hour != null) '${hour.toString().padLeft(2, '0')}:00',
          count,
        ].join('  '),
        style: style,
      ),
    ],
  );
  final button = replay == null
      ? null
      : AppButton.withIcon(
          tonal: true,
          icon: const Icon(AppIcons.externalLink),
          label: const Text('看录播'),
          onPressed: () => unawaited(
            openMusicWatch(
              links: ref.read(externalLinkServiceProvider),
              handler: ref.read(musicAudioHandlerProvider),
              toast: captureAppToast(context),
              link: replay,
              failure: '暂时无法打开录播',
            ),
          ),
        );
  return Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
    child: LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= AppTokens.compact;
        final width = wide ? 176.0 : (box.maxWidth * .38).clamp(96.0, 160.0);
        final image = AppPressable(
          onTap: open,
          child: musicArtwork(
            context,
            width: width,
            wide: true,
            frame: session?.frame ?? first.frame,
            members: members,
            cover: session?.replayCover ?? first.cover,
          ),
        );
        if (wide) {
          return Row(
            spacing: 16,
            children: [
              image,
              Expanded(child: info),
              ?button,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              spacing: 12,
              children: [
                image,
                Expanded(child: info),
              ],
            ),
            ?button,
          ],
        );
      },
    ),
  );
}
