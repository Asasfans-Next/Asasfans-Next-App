part of 'music_songs_view.dart';

const _versions = {
  'live_clip': '直播切片',
  'live_replay': '录播中截取',
  'studio_remix': '录音室精修',
  'official_cover': '官方翻唱投稿',
  'official_mv': '官方 MV',
  'original_recording': '原创曲录音',
};

const _sources = {
  'asoul_csv': '曲库档案',
  'vtb_studio': 'VTB-STUDIO',
  'netease_radio': '网易云电台',
  'netease_studio': '网易云精修',
  'bili_official': 'B 站官方',
  'bili_studio': 'B 站工作室',
  'bili_clip': 'B 站切片',
};

int _panelCount(MusicSongQuery q) => [
  q.year != null,
  q.language != null,
  q.versionType != null,
  q.source != null,
  q.singing != null,
  !q.graduated,
  q.members.contains(',') && q.allMembers,
  q.studioOnly,
  q.biliOnly,
  q.lyricsOnly,
].where((active) => active).length;

T? _toggle<T>(T? current, T? value) =>
    current == value ? null : value ?? current;

MusicSongQuery _edit(
  MusicSongQuery query, {
  String? q,
  String? scope,
  String? members,
  String? sort,
  String? toggleMood,
  String? toggleGenre,
  bool? playableOnly,
  MusicSongQuery? panel,
  int? toggleYear,
  String? toggleLanguage,
  String? toggleVersion,
  String? toggleSource,
  String? toggleSinging,
  bool? allMembers,
  bool? graduated,
  bool? studioOnly,
  bool? biliOnly,
  bool? lyricsOnly,
}) {
  final filters = panel ?? query;
  final names = members ?? query.members;
  return (
    q: q ?? query.q,
    scope: scope ?? query.scope,
    members: names,
    sort: sort ?? query.sort,
    mood: _toggle(query.mood, toggleMood),
    genre: _toggle(query.genre, toggleGenre),
    playableOnly: playableOnly ?? query.playableOnly,
    year: _toggle(filters.year, toggleYear),
    language: _toggle(filters.language, toggleLanguage),
    versionType: _toggle(filters.versionType, toggleVersion),
    source: _toggle(filters.source, toggleSource),
    singing: _toggle(filters.singing, toggleSinging),
    allMembers: names.contains(',') && (allMembers ?? filters.allMembers),
    graduated: graduated ?? filters.graduated,
    studioOnly: studioOnly ?? filters.studioOnly,
    biliOnly: biliOnly ?? filters.biliOnly,
    lyricsOnly: lyricsOnly ?? filters.lyricsOnly,
  );
}

Widget _pickButton(
  String title,
  String? selected,
  Map<String, int>? counts,
  ValueChanged<String> pick, {
  bool grid = false,
}) {
  final options =
      <String>{
          ...?counts?.keys,
          ?selected,
        }.where((key) => key == selected || (counts?[key] ?? 0) > 0).toList()
        ..sort(
          (a, b) => a == b
              ? 0
              : a == '其他'
              ? 1
              : b == '其他'
              ? -1
              : (counts?[b] ?? 0).compareTo(counts?[a] ?? 0),
        );
  return Builder(
    builder: (context) => AppButton(
      tonal: true,
      selected: selected != null,
      onPressed: options.isEmpty
          ? null
          : () async {
              final result = await showAppSheet<String>(
                context,
                anchorContext: context,
                maxWidth: grid ? 460 : 300,
                builder: (sheet) => Column(
                  children: [
                    AppPanelHeader(
                      title: title,
                      onClose: () => Navigator.pop(sheet),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
                          builder: (context, box) => Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final option in options)
                                SizedBox(
                                  width: grid
                                      ? (box.maxWidth - 8) / 2
                                      : box.maxWidth,
                                  child: AppChoice(
                                    label: Text(
                                      counts == null
                                          ? option
                                          : '$option  ${counts[option] ?? 0}',
                                      style: const TextStyle(
                                        fontFeatures: AppTheme.tabular,
                                      ),
                                    ),
                                    selected: option == selected,
                                    onSelected: (_) =>
                                        Navigator.pop(sheet, option),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (result != null && context.mounted) pick(result);
            },
      child: Text(selected ?? title),
    ),
  );
}

Future<void> _openFilters(
  BuildContext context,
  WidgetRef ref,
  MusicSongQuery request,
) async {
  final initial = ref.read(musicSongQueryProvider);
  final result = await showAppSheet<MusicSongQuery>(
    context,
    anchorContext: context,
    detents: MediaQuery.sizeOf(context).width >= AppTokens.expanded
        ? const [.8]
        : const [.6, .9],
    builder: (_) => _SongFilters(initial: initial, request: request),
  );
  if (result != null && context.mounted) {
    final state = ref.read(musicSongQueryProvider.notifier);
    state.state = _edit(state.state, panel: result);
  }
}

class _SongFilters extends ConsumerStatefulWidget {
  const _SongFilters({required this.initial, required this.request});
  final MusicSongQuery initial;
  final MusicSongQuery request;

  @override
  ConsumerState<_SongFilters> createState() => _SongFiltersState();
}

class _SongFiltersState extends ConsumerState<_SongFilters> {
  late MusicSongQuery draft = widget.initial;

  void change(MusicSongQuery next) => setState(() => draft = next);

  @override
  Widget build(BuildContext context) {
    final initial = widget.initial;
    final counts = musicSearchTerm(widget.request.q) == null
        ? null
        : ref.watch(musicFacetsProvider(widget.request)).valueOrNull;
    Widget choice(String label, bool selected, MusicSongQuery next) =>
        AppChoice(
          label: Text(
            label,
            style: const TextStyle(fontFeatures: AppTheme.tabular),
          ),
          selected: selected,
          onSelected: (_) => change(next),
        );
    Widget section(String title, List<Widget> choices) => choices.isEmpty
        ? const SizedBox.shrink()
        : AppFilterSection(
            title: title,
            child: Wrap(spacing: 8, runSpacing: 8, children: choices),
          );
    final years = <int>{
      if (counts != null)
        for (final entry in counts.byYear)
          if (entry.year > 0 && entry.count > 0) entry.year,
      ?initial.year,
      ?draft.year,
    }.toList()..sort((a, b) => b.compareTo(a));
    return AppFilterPanel(
      title: '更多筛选',
      onReset: () => change(_edit(draft, panel: musicSongQuery)),
      onClose: () => Navigator.pop(context),
      onApply: () => Navigator.pop(context, draft),
      sections: [
        section('年份', [
          for (final year in years)
            choice('$year', draft.year == year, _edit(draft, toggleYear: year)),
        ]),
        section('语种', [
          for (final value in <String>{
            '国语',
            '粤语',
            '日语',
            '英语',
            '韩语',
            '纯音乐',
            '多语',
            '其他',
            '未知',
            ?initial.language,
          })
            if (counts == null ||
                (counts.byLanguage[value] ?? 0) > 0 ||
                initial.language == value ||
                draft.language == value)
              choice(
                value,
                draft.language == value,
                _edit(draft, toggleLanguage: value),
              ),
        ]),
        section('演唱', [
          choice(
            '独唱',
            draft.singing == 'solo',
            _edit(draft, toggleSinging: 'solo'),
          ),
          choice(
            '合唱',
            draft.singing == 'chorus',
            _edit(draft, toggleSinging: 'chorus'),
          ),
          if (draft.members.contains(','))
            choice(
              '选中的成员同时参与',
              draft.allMembers,
              _edit(draft, allMembers: !draft.allMembers),
            ),
          choice(
            '不含毕业成员',
            !draft.graduated,
            _edit(draft, graduated: !draft.graduated),
          ),
        ]),
        section('版本', [
          for (final entry in _versions.entries)
            if (counts == null ||
                (counts.byVersionType[entry.key] ?? 0) > 0 ||
                initial.versionType == entry.key ||
                draft.versionType == entry.key)
              choice(
                entry.value,
                draft.versionType == entry.key,
                _edit(draft, toggleVersion: entry.key),
              ),
        ]),
        section('只看', [
          if (counts == null ||
              counts.studioTotal > 0 ||
              initial.studioOnly ||
              draft.studioOnly)
            choice(
              '录音室版',
              draft.studioOnly,
              _edit(draft, studioOnly: !draft.studioOnly),
            ),
          if (counts == null ||
              counts.biliTotal > 0 ||
              initial.biliOnly ||
              draft.biliOnly)
            choice(
              '有视频',
              draft.biliOnly,
              _edit(draft, biliOnly: !draft.biliOnly),
            ),
          if (counts == null ||
              counts.lyricsTotal > 0 ||
              initial.lyricsOnly ||
              draft.lyricsOnly)
            choice(
              '有歌词',
              draft.lyricsOnly,
              _edit(draft, lyricsOnly: !draft.lyricsOnly),
            ),
        ]),
        if (initial.source case final source?)
          section('来源', [
            choice(
              _sources[source] ?? source,
              draft.source != null,
              _edit(draft, toggleSource: source),
            ),
          ]),
      ],
    );
  }
}
