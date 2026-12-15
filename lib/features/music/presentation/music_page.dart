import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../content/presentation/content_images.dart';
import '../../library/application/library_providers.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_widgets.dart';

enum _MusicTab {
  songs('歌曲'),
  sessions('场次'),
  works('作品'),
  catalog('精选');

  const _MusicTab(this.label);
  final String label;
}

const _songSorts = [('newest', '最新'), ('oldest', '最早'), ('hot', '最热')];
const _sessionSorts = [('newest', '最新'), ('oldest', '最早'), ('songs', '歌最多')];
const _workSorts = [('count', '唱得最多'), ('latest', '最近唱过'), ('title', '曲名')];

typedef _SongFilters = ({
  String? versionType,
  bool lyricsOnly,
  bool studioOnly,
});

class MusicPage extends ConsumerStatefulWidget {
  const MusicPage({super.key});
  @override
  ConsumerState<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends ConsumerState<MusicPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  var _tab = _MusicTab.songs;
  var _q = '';
  var _members = const <String>{};
  int? _year;
  var _songSort = 'newest';
  var _sessionSort = 'newest';
  var _workSort = 'count';
  String? _versionType;
  var _lyricsOnly = false;
  var _studioOnly = false;
  var _shuffling = false;

  String get _membersParam => [
    for (final name in asfmMembers)
      if (_members.contains(name)) name,
  ].join(',');

  int get _songFilterCount =>
      (_versionType != null ? 1 : 0) +
      (_lyricsOnly ? 1 : 0) +
      (_studioOnly ? 1 : 0);

  /// A title left by a global search's 查看全部, taken up once.
  void _takeKeyword(String? keyword) {
    if (keyword == null) return;
    _searchDebounce?.cancel();
    final trimmed = keyword.trim();
    _tab = _MusicTab.songs;
    _q = trimmed;
    _searchController.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    _members = const {};
    _year = null;
    _songSort = 'newest';
    _versionType = null;
    _lyricsOnly = false;
    _studioOnly = false;
    Future.microtask(
      () => ref.read(musicKeywordRequestProvider.notifier).state = null,
    );
  }

  @override
  void initState() {
    super.initState();
    _takeKeyword(ref.read(musicKeywordRequestProvider));
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    final next = raw.trim();
    _searchDebounce?.cancel();
    if (next == _q) return;
    if (next.isEmpty) {
      setState(() => _q = '');
      return;
    }
    _searchDebounce = Timer(AppTokens.emphasisMotion, () {
      if (mounted && _q != next) setState(() => _q = next);
    });
  }

  void _applySearchNow(String raw) {
    _searchDebounce?.cancel();
    final next = raw.trim();
    if (mounted && _q != next) setState(() => _q = next);
  }

  Future<void> _toggleMore() async {
    final open = ref.read(musicMoreMembersProvider);
    if (!open && !await confirmMoreMembers(context)) return;
    if (!mounted) return;
    ref.read(musicMoreMembersProvider.notifier).state = !open;
  }

  Future<void> _openFilterPanel(BuildContext anchorContext) async {
    final wide = MediaQuery.sizeOf(context).width >= AppTokens.expanded;
    final current = (
      versionType: _versionType,
      lyricsOnly: _lyricsOnly,
      studioOnly: _studioOnly,
    );
    final result = await showAppSheet<_SongFilters>(
      context,
      anchorContext: anchorContext,
      detents: wide ? const [.48] : const [.48, .85],
      builder: (sheetContext) => _MusicFilterPanel(
        filters: current,
        onApply: (filters) => Navigator.pop(sheetContext, filters),
        onClose: () => Navigator.pop(sheetContext),
      ),
    );
    if (result != null && mounted && result != current) {
      setState(() {
        _versionType = result.versionType;
        _lyricsOnly = result.lyricsOnly;
        _studioOnly = result.studioOnly;
      });
    }
  }

  Future<void> _shuffleSongs(MusicSongQuery query) async {
    if (_shuffling) return;
    setState(() => _shuffling = true);
    try {
      final list = ref.read(musicSongListProvider(query));
      final tracks = await list.take(MusicAudioHandler.maxQueue);
      if (tracks.isEmpty) return;
      await ref
          .read(musicAudioHandlerProvider)
          .playTracks(tracks, shuffle: true);
    } finally {
      if (mounted) setState(() => _shuffling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      musicKeywordRequestProvider,
      (_, keyword) => setState(() => _takeKeyword(keyword)),
    );
    final more = ref.watch(musicMoreMembersProvider);
    final latestSession = ref.watch(musicLatestSessionProvider);
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final kept = ref.watch(musicFavoriteIdsProvider).valueOrNull?.length;
    final playlists = ref.watch(musicPlaylistsProvider).valueOrNull?.length;
    final downloaded = ref.watch(
      musicDownloadsProvider.select((d) => d.loaded ? d.items.length : null),
    );
    final recent = ref.watch(
      musicRecentProvider.select((r) => r.loaded ? r.plays.length : null),
    );

    final songQuery = (
      scope: 'all',
      allMembers: _members.length > 1,
      mood: null,
      singing: null,
      source: null,
      playableOnly: false,
      biliOnly: false,
      q: _q,
      members: _membersParam,
      year: _year,
      sort: _songSort,
      graduated: more,
      versionType: _versionType,
      language: null,
      genre: null,
      lyricsOnly: _lyricsOnly,
      studioOnly: _studioOnly,
    );
    final sessionQuery = (
      songsOnly: true,
      q: _q,
      members: _membersParam,
      year: _year,
      sort: _sessionSort,
    );
    final workQuery = (
      language: null,
      genre: null,
      originalOnly: false,
      studioOnly: false,
      q: _q,
      members: _membersParam,
      sort: _workSort,
    );

    final songs = _tab == _MusicTab.songs
        ? ref.watch(musicSongListProvider(songQuery))
        : null;
    final facets = (_tab == _MusicTab.songs || _tab == _MusicTab.sessions)
        ? ref.watch(musicFacetsProvider(songQuery)).valueOrNull
        : null;
    final years = [
      for (final entry in facets?.byYear ?? const <({int year, int count})>[])
        if (entry.year > 0) entry.year,
    ]..sort((a, b) => b.compareTo(a));

    final theme = Theme.of(context);
    final handler = ref.read(musicAudioHandlerProvider);
    final bottomPad = MediaQuery.paddingOf(context).bottom + 24;

    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar.root(
        title: const Text('音乐'),
        actions: const [MusicStudioButton()],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = AppTokens.gutter(constraints.maxWidth);
          final narrow = constraints.maxWidth < AppTokens.compact;
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          // The newest session and the library's cards side by side on a
          // wide page, one above the other on a narrower one.
          final content = constraints.maxWidth - gutter * 2;
          final side = content >= 880
              ? ((content - 12) * .42).clamp(360.0, 520.0)
              : null;
          final showLatest =
              !latestSession.hasError &&
              !(latestSession.hasValue && latestSession.value == null);
          final latestWidth = side == null ? content : content - 12 - side;
          var thumb = content < AppTokens.compact
              ? 128.0
              : side == null
              ? 192.0
              : ((latestWidth - 32) * .4).clamp(224.0, 288.0);
          // No picture where it would leave the words too little room.
          if (latestWidth - 32 - thumb - 16 < 150 * textScale) thumb = 0;
          final latest = _LatestSession(
            session: latestSession.valueOrNull,
            thumb: thumb,
          );

          final showBrowseFilters = _tab != _MusicTab.catalog;
          final searchHint = switch (_tab) {
            _MusicTab.songs => '搜索歌名',
            _MusicTab.sessions => '搜索场次',
            _MusicTab.works => '搜索作品',
            _MusicTab.catalog => '',
          };

          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  MediaQuery.paddingOf(context).top + 8,
                  gutter,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const RootHeading(title: '音乐', fadeOutOnScroll: true),
                    const SizedBox(height: 12),
                    if (showLatest && side == null) ...[
                      latest,
                      const SizedBox(height: 12),
                    ],
                    _LibraryShortcuts(
                      latest: showLatest && side != null ? latest : null,
                      width: side,
                      entries: [
                        (
                          AppIcons.favoriteOn,
                          '收藏的歌',
                          '收藏',
                          kept == null ? null : '$kept 首',
                          '嘉然',
                          '/music/favorites',
                        ),
                        (
                          AppIcons.playlists,
                          '歌单',
                          '歌单',
                          playlists == null ? null : '$playlists 个',
                          '心宜',
                          '/music/playlists',
                        ),
                        (
                          AppIcons.history,
                          '最近播放',
                          '最近',
                          recent == null ? null : '$recent 首',
                          '乃琳',
                          '/music/recent',
                        ),
                        (
                          AppIcons.downloaded,
                          '已下载',
                          '已下载',
                          downloaded == null ? null : '$downloaded 首',
                          '贝拉',
                          '/music/downloads',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 420 * textScale.clamp(1.0, 1.5),
                    ),
                    child: AppSegments<_MusicTab>(
                      values: _MusicTab.values,
                      labelOf: (tab) => tab.label,
                      selected: _tab,
                      onChanged: (tab) => setState(() => _tab = tab),
                    ),
                  ),
                ),
              ),
              if (showBrowseFilters)
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
                  // As wide as the list under it: one right edge for the page.
                  child: AppSearchField(
                    controller: _searchController,
                    hintText: searchHint,
                    onChanged: _onSearchChanged,
                    onSubmitted: _applySearchNow,
                    onClear: () => _applySearchNow(''),
                  ),
                ),
            ],
          );

          final membersRow = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: Row(
              spacing: 8,
              children: [
                for (final name in asfmMembers)
                  MemberChoiceButton(
                    label: name,
                    members: [name],
                    selected: _members.contains(name),
                    onPressed: () => setState(() {
                      _members = _members.contains(name)
                          ? ({..._members}..remove(name))
                          : {..._members, name};
                    }),
                  ),
                if (_tab == _MusicTab.songs)
                  AppChoice(
                    label: const Text('更多成员'),
                    selected: more,
                    onSelected: (_) => unawaited(_toggleMore()),
                  ),
              ],
            ),
          );

          final memberProfile = _members.length == 1
              ? AppButton.withIcon(
                  tonal: true,
                  onPressed: () =>
                      unawaited(context.push(musicMemberPath(_members.single))),
                  icon: const Icon(AppIcons.user),
                  label: const Text('成员资料'),
                )
              : null;

          final yearMenu = AppMenu(
            items: [
              for (final year in [null, ...years])
                AppMenuItem(
                  label: year == null ? '全部年份' : '$year 年',
                  selected: year == _year,
                  onSelected: () => setState(() => _year = year),
                ),
            ],
            builder: (context, toggle, open) => AppButton.withIcon(
              tonal: true,
              selected: open || _year != null,
              onPressed: years.isEmpty ? null : toggle,
              icon: const Icon(AppIcons.year),
              label: Text(_year == null ? '全部年份' : '$_year 年'),
            ),
          );

          Widget sortMenu({
            required List<(String, String)> options,
            required String selected,
            required ValueChanged<String> onSelected,
          }) {
            final defaultKey = options.first.$1;
            final label = options
                .firstWhere(
                  (entry) => entry.$1 == selected,
                  orElse: () => options.first,
                )
                .$2;
            return AppMenu(
              items: [
                for (final (key, text) in options)
                  AppMenuItem(
                    icon: AppIcons.sortOrder,
                    label: text,
                    selected: key == selected,
                    onSelected: () => onSelected(key),
                  ),
              ],
              builder: (context, toggle, open) => AppButton.withIcon(
                tonal: true,
                selected: open || selected != defaultKey,
                onPressed: toggle,
                icon: const Icon(AppIcons.sortOrder),
                label: Text(label),
              ),
            );
          }

          Widget controlsBar(List<Widget> controls) => narrow
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
                  child: Row(spacing: 8, children: controls),
                )
              : Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
                  child: Wrap(spacing: 8, runSpacing: 8, children: controls),
                );

          final Widget? sectionHeader;
          if (_tab == _MusicTab.songs && songs != null) {
            final songSortMenu = sortMenu(
              options: _songSorts,
              selected: _songSort,
              onSelected: (value) => setState(() => _songSort = value),
            );
            final filterCount = _songFilterCount;
            final filterButton = Builder(
              builder: (buttonContext) => AppButton.withIcon(
                tonal: true,
                selected: filterCount > 0,
                onPressed: () => unawaited(_openFilterPanel(buttonContext)),
                icon: Badge(
                  isLabelVisible: filterCount > 0,
                  label: Text('$filterCount'),
                  child: const Icon(AppIcons.filter),
                ),
                label: const Text('筛选'),
              ),
            );
            final shuffle = AppButton.withIcon(
              primary: true,
              onPressed: songs.items.isEmpty || _shuffling
                  ? null
                  : () => unawaited(_shuffleSongs(songQuery)),
              icon: _shuffling
                  ? const AppLoading.inline(size: 16)
                  : const Icon(AppIcons.shuffle),
              label: const Text('随机播放'),
            );
            final countReady = songs.items.isNotEmpty || songs.done;
            final title = Text.rich(
              TextSpan(
                text: _q.isEmpty ? '歌曲' : '搜索结果',
                style: theme.textTheme.titleLarge,
                children: [
                  if (countReady)
                    TextSpan(
                      text: '  ${songs.total} 首',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
            final titleGroup = Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [title, ?memberProfile],
            );
            // Wide: the title on the left, the pills on the right, the
            // primary last. Narrow: the pills under the title, the primary
            // first, scrolling sideways rather than wrapping.
            sectionHeader = narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 8),
                        child: titleGroup,
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                        child: Row(
                          spacing: 8,
                          children: [
                            shuffle,
                            yearMenu,
                            songSortMenu,
                            filterButton,
                          ],
                        ),
                      ),
                    ],
                  )
                : Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        titleGroup,
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            yearMenu,
                            songSortMenu,
                            filterButton,
                            shuffle,
                          ],
                        ),
                      ],
                    ),
                  );
          } else if (_tab == _MusicTab.sessions) {
            sectionHeader = controlsBar([
              yearMenu,
              sortMenu(
                options: _sessionSorts,
                selected: _sessionSort,
                onSelected: (value) => setState(() => _sessionSort = value),
              ),
              ?memberProfile,
            ]);
          } else if (_tab == _MusicTab.works) {
            sectionHeader = controlsBar([
              sortMenu(
                options: _workSorts,
                selected: _workSort,
                onSelected: (value) => setState(() => _workSort = value),
              ),
              ?memberProfile,
            ]);
          } else {
            sectionHeader = const SizedBox(height: 16);
          }

          final Widget? songsPlaceholder;
          if (_tab == _MusicTab.songs && songs != null && songs.items.isEmpty) {
            if (songs.loading) {
              songsPlaceholder = Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, bottomPad),
                child: const Align(
                  alignment: Alignment.topCenter,
                  child: AppLoading.list(),
                ),
              );
            } else if (songs.failure != null) {
              songsPlaceholder = Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(songs.failure!.message),
                    const SizedBox(height: 12),
                    AppButton(
                      primary: true,
                      onPressed: () => unawaited(songs.retry()),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              );
            } else {
              songsPlaceholder = Center(
                child: Text(_q.isEmpty ? '没有符合条件的歌' : '没有找到这首歌'),
              );
            }
          } else {
            songsPlaceholder = null;
          }

          return AutoFillViewport(
            controller: _scrollController,
            resetKey: (_tab, _tab == _MusicTab.songs ? songQuery : null),
            canLoadMore:
                _tab == _MusicTab.songs &&
                songs != null &&
                !songs.loading &&
                !songs.done &&
                songs.failure == null &&
                songs.items.isNotEmpty,
            onLoadMore: () => unawaited(songs?.loadMore()),
            child: RefreshIndicator(
              edgeOffset: MediaQuery.paddingOf(context).top,
              onRefresh: () async {
                ref.invalidate(musicLatestSessionProvider);
                ref.invalidate(musicFacetsProvider(songQuery));
                switch (_tab) {
                  case _MusicTab.songs:
                    ref.invalidate(musicSongListProvider(songQuery));
                  case _MusicTab.sessions:
                    ref.invalidate(musicSessionListProvider(sessionQuery));
                  case _MusicTab.works:
                    ref.invalidate(musicWorkListProvider(workQuery));
                  case _MusicTab.catalog:
                    ref.invalidate(musicCatalogPlaylistsProvider);
                }
                try {
                  await ref.read(musicLatestSessionProvider.future);
                } on Object {
                  // The refreshed providers report their own state.
                }
              },
              child: CustomScrollView(
                key: const PageStorageKey('music-catalog'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: header),
                  if (showBrowseFilters) SliverToBoxAdapter(child: membersRow),
                  SliverToBoxAdapter(child: sectionHeader),
                  if (_tab == _MusicTab.songs && songs != null) ...[
                    if (songsPlaceholder != null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: songsPlaceholder,
                      )
                    else ...[
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: gutter),
                        // One card for the whole list, a hairline between rows.
                        sliver: DecoratedSliver(
                          decoration: AppCard.decorationOf(
                            context,
                            lift: false,
                          ),
                          sliver: SliverList.builder(
                            itemCount: songs.items.length,
                            itemBuilder: (context, index) => musicSongDivided(
                              index,
                              MusicSongTile(
                                track: songs.items[index],
                                keyword: _q,
                                selected: songs.items[index].id == currentId,
                                // On through the loaded list as it is shown.
                                onPlay: () => unawaited(
                                  handler.playTracks(songs.items, start: index),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: bottomPad),
                          child: songs.failure != null
                              ? AppError(
                                  compact: true,
                                  icon: AppIcons.warning,
                                  message: songs.failure!.message,
                                  onRetry: () => unawaited(songs.retry()),
                                )
                              : songs.loading
                              ? const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: Center(
                                    child: AppLoading.inline(size: 22),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ] else ...[
                    // The same margins as the song list.
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      sliver: switch (_tab) {
                        _MusicTab.sessions => MusicSessionsSliver(
                          query: sessionQuery,
                        ),
                        _MusicTab.works => MusicWorksSliver(query: workQuery),
                        _ => const MusicCatalogSliver(),
                      },
                    ),
                    SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MusicFilterPanel extends StatefulWidget {
  const _MusicFilterPanel({
    required this.filters,
    required this.onApply,
    required this.onClose,
  });

  final _SongFilters filters;
  final ValueChanged<_SongFilters> onApply;
  final VoidCallback onClose;

  @override
  State<_MusicFilterPanel> createState() => _MusicFilterPanelState();
}

class _MusicFilterPanelState extends State<_MusicFilterPanel> {
  late String? _versionType = widget.filters.versionType;
  late bool _lyricsOnly = widget.filters.lyricsOnly;
  late bool _studioOnly = widget.filters.studioOnly;

  @override
  Widget build(BuildContext context) => AppFilterPanel(
    title: '筛选歌曲',
    onReset: () => setState(() {
      _versionType = null;
      _lyricsOnly = false;
      _studioOnly = false;
    }),
    onApply: () => widget.onApply((
      versionType: _versionType,
      lyricsOnly: _lyricsOnly,
      studioOnly: _studioOnly,
    )),
    onClose: widget.onClose,
    sections: [
      AppFilterSection(
        title: '版本',
        child: AppChoiceWrap<String?>(
          values: [null, ...musicVersionLabels.keys],
          labelOf: (value) =>
              value == null ? '全部版本' : musicVersionLabels[value]!,
          selected: _versionType,
          onChanged: (value) => setState(() => _versionType = value),
        ),
      ),
      AppFilterSection(
        title: '条件',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppChoice(
              label: const Text('只看有歌词'),
              selected: _lyricsOnly,
              onSelected: (value) => setState(() => _lyricsOnly = value),
            ),
            AppChoice(
              label: const Text('只看精修'),
              selected: _studioOnly,
              onSelected: (value) => setState(() => _studioOnly = value),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The places songs are kept on this device, as cards under the stage,
/// in the shape the Mine page gives its shortcuts: a tinted badge,
/// the name and how many. Four abreast while they fit, two rows of two
/// on a phone; large text stacks them.
class _LibraryShortcuts extends StatelessWidget {
  const _LibraryShortcuts({required this.entries, this.latest, this.width});

  /// Icon, name, short name, how many (null until known), badge tone, route.
  final List<(IconData, String, String, String?, String, String)> entries;

  /// The newest session, which the cards sit beside two by two in [width]
  /// and as tall as it.
  final Widget? latest;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tile(
      (IconData, String, String, String?, String, String) entry, {
      required bool compact,
    }) {
      final (icon, name, short, detail, tone, path) = entry;
      final label = compact ? short : name;
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppPressable(
          onTap: () => context.go(path),
          radius: AppTokens.cardRadius,
          child: Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(10, 10, 8, 10)
                : const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                ToneBadge(icon: icon, member: tone, size: compact ? 32 : 36),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        detail ?? ' ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    const gap = 10.0;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final latest = this.latest;
    final width = this.width;
    if (latest != null && width != null) {
      final compact = width / 2 < 168 * scale + gap;
      return IntrinsicHeight(
        child: Row(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: latest),
            SizedBox(
              width: width,
              child: Column(
                spacing: gap,
                children: [
                  for (var at = 0; at < entries.length; at += 2)
                    Expanded(
                      child: Row(
                        spacing: gap,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in entries.skip(at).take(2))
                            Expanded(child: tile(entry, compact: compact)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        bool fits(int abreast) =>
            constraints.maxWidth / abreast >= 100 * scale + gap;
        // All in one row, or two rows of two on a phone, or one a row.
        final abreast = fits(entries.length)
            ? entries.length
            : entries.length.isEven && fits(2)
            ? 2
            : 1;
        final compact = constraints.maxWidth / abreast < 168 * scale + gap;
        return Column(
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var at = 0; at < entries.length; at += abreast)
              if (abreast == 1)
                tile(entries[at], compact: false)
              else
                IntrinsicHeight(
                  child: Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in entries.skip(at).take(abreast))
                        Expanded(child: tile(entry, compact: compact)),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// The newest session at the head of the page: its picture, day and
/// singers, with a button that plays it; the card opens the session.
class _LatestSession extends ConsumerWidget {
  const _LatestSession({required this.session, required this.thumb});

  /// Null while it loads; the card keeps its place meanwhile.
  final FmSession? session;

  /// The picture's width; 0 leaves it out.
  final double thumb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final session = this.session;
    final today = ref.watch(localDateProvider);
    final more = ref.watch(musicMoreMembersProvider);
    final tracks = session == null
        ? const <MusicTrack>[]
        : musicVisible([
            for (final performance in session.performances) performance.track,
          ], more: more);
    final count = session == null
        ? 0
        : (session.performances.isNotEmpty ? tracks.length : session.songCount);
    final members = session == null
        ? const <String>[]
        : (session.members.isNotEmpty
              ? session.members
              : [
                  ...{for (final track in tracks) ...track.members},
                ]);
    final date = session?.date;
    final day = date == null
        ? ' '
        : '${date.year != today.year ? '${date.year}年' : ''}'
              '${date.month}月${date.day}日 星期${'一二三四五六日'[date.weekday - 1]}';
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        onTap: session == null
            ? null
            : () => unawaited(context.push(musicSessionPath(session.id))),
        radius: AppTokens.cardRadius,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              if (thumb > 0) ...[
                musicArtwork(
                  context,
                  cover: session?.replayCover,
                  frame: session?.frame,
                  width: thumb,
                  wide: true,
                ),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '最新歌回',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Wraps between the day and the weekday, never inside one.
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final part in day.split(' '))
                          Text(
                            part,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTheme.tabular,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      session == null
                          ? ' '
                          : [
                              if (members.isNotEmpty) members.join('、'),
                              '$count 首',
                            ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontFeatures: AppTheme.tabular,
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppButton.withIcon(
                      primary: true,
                      onPressed: tracks.isEmpty
                          ? null
                          : () => unawaited(
                              ref
                                  .read(musicAudioHandlerProvider)
                                  .playTracks(tracks),
                            ),
                      icon: const Icon(AppIcons.play),
                      label: const Text('播放这天'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
