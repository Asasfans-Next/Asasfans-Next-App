import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';
import 'music_works_view.dart' show MusicWorkPlayButton;

/// The radio page at [section]; the 电台 section is the bare `/music`.
String musicSectionPath(MusicSection section) =>
    section == MusicSection.radio ? '/music' : '/music?tab=${section.name}';

/// Opens [section] of the radio page. A jump that brings conditions
/// ([songs], [sessions], [works] or [category]) replaces whatever that
/// section was set to; without them the section shows as it was left.
void openMusicSection(
  BuildContext context,
  WidgetRef ref,
  MusicSection section, {
  MusicSongQuery? songs,
  MusicSessionQuery? sessions,
  MusicWorkQuery? works,
  String? category,
}) {
  if (songs != null) ref.read(musicSongQueryProvider.notifier).state = songs;
  if (sessions != null) {
    ref.read(musicSessionQueryProvider.notifier).state = sessions;
  }
  if (works != null) ref.read(musicWorkQueryProvider.notifier).state = works;
  if (category != null) {
    ref.read(musicPlaylistCategoryProvider.notifier).state = category;
  }
  context.go(musicSectionPath(section));
}

/// One section of the radio page: the page's [header], then the section's
/// slivers in the page's margins, pulled to refresh and read on before the
/// end. Each section keeps its own scroll offset for the run.
class MusicSectionScroll extends StatefulWidget {
  const MusicSectionScroll({
    super.key,
    required this.section,
    required this.header,
    required this.slivers,
    this.onRefresh,
    this.canLoadMore = false,
    this.onLoadMore,
    this.resetKey,
  });

  final MusicSection section;
  final Widget header;

  /// The section's slivers, given the page's side margin.
  final List<Widget> Function(BuildContext context, double gutter) slivers;
  final Future<void> Function()? onRefresh;
  final bool canLoadMore;
  final VoidCallback? onLoadMore;

  /// Changes when what the section lists changes: the page returns to the
  /// top and reading ahead starts over.
  final Object? resetKey;

  @override
  State<MusicSectionScroll> createState() => _MusicSectionScrollState();
}

class _MusicSectionScrollState extends State<MusicSectionScroll> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = AppTokens.gutter(constraints.maxWidth);
        Widget scroll = CustomScrollView(
          key: PageStorageKey('music-${widget.section.name}'),
          controller: _controller,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: widget.header),
            ...widget.slivers(context, gutter),
            SliverToBoxAdapter(child: SizedBox(height: mq.padding.bottom + 24)),
          ],
        );
        if (widget.onRefresh case final onRefresh?) {
          scroll = RefreshIndicator(
            edgeOffset: mq.padding.top,
            onRefresh: onRefresh,
            child: scroll,
          );
        }
        return AutoFillViewport(
          controller: _controller,
          resetKey: (widget.section, widget.resetKey),
          scrollResetKey: widget.resetKey,
          canLoadMore: widget.canLoadMore,
          onLoadMore: widget.onLoadMore ?? () {},
          child: scroll,
        );
      },
    );
  }
}

/// A radio search box bound to a section's query: it shows [value], and
/// reports what was typed once typing pauses or on submit. A change of
/// [value] from elsewhere (a jump, a reset) replaces the text.
class MusicSearchField extends StatefulWidget {
  const MusicSearchField({
    super.key,
    required this.value,
    required this.hintText,
    required this.onChanged,
    this.onSubmitted,
  });

  final String value;
  final String hintText;
  final ValueChanged<String> onChanged;

  /// Instead of [onChanged] on submit, as the 电台 section's box does.
  final ValueChanged<String>? onSubmitted;

  @override
  State<MusicSearchField> createState() => _MusicSearchFieldState();
}

class _MusicSearchFieldState extends State<MusicSearchField> {
  late final _controller = TextEditingController(text: widget.value);
  Timer? _debounce;

  @override
  void didUpdateWidget(MusicSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        widget.value != _controller.text.trim()) {
      _debounce?.cancel();
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _send(String raw) {
    _debounce?.cancel();
    final next = raw.trim();
    if (next != widget.value) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) => AppSearchField(
    controller: _controller,
    hintText: widget.hintText,
    onChanged: widget.onSubmitted != null
        ? null
        : (raw) {
            _debounce?.cancel();
            if (raw.trim().isEmpty) return _send('');
            _debounce = Timer(AppTokens.emphasisMotion, () => _send(raw));
          },
    onSubmitted: (raw) => widget.onSubmitted != null
        ? widget.onSubmitted!(raw.trim())
        : _send(raw),
    onClear: () => widget.onSubmitted != null ? null : _send(''),
  );
}

/// Shown in place of a list whose search words the radio would refuse.
Widget musicTooManyWords() => const AppEmpty(
  icon: AppIcons.noResults,
  title: '搜索词太多了',
  detail: '最多 16 个词，删掉一些再试。',
);

/// The member filter: everyone, or any of the five members together.
/// [members] is comma-joined in [asfmMembers] order, as the queries take it.
class MusicMembersMenu extends StatelessWidget {
  const MusicMembersMenu({
    super.key,
    required this.members,
    required this.onChanged,
    this.counts = const {},
  });

  final String members;
  final ValueChanged<String> onChanged;

  /// How many each member has under the other conditions, when known.
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final selected = [
      for (final name in asfmMembers)
        if (members.split(',').contains(name)) name,
    ];
    String toggled(String name) => [
      for (final other in asfmMembers)
        if (other == name ? !selected.contains(name) : selected.contains(other))
          other,
    ].join(',');
    final label = selected.isEmpty
        ? '全部成员'
        : selected.length <= 2
        ? selected.join('、')
        : '${selected.take(2).join('、')} 等 ${selected.length} 位';
    return AppMenu(
      items: [
        AppMenuItem(
          label: '全部成员',
          selected: selected.isEmpty,
          onSelected: () => onChanged(''),
        ),
        for (final name in asfmMembers)
          AppMenuItem(
            label: counts[name] == null ? name : '$name  ${counts[name]}',
            selected: selected.contains(name),
            onSelected: () => onChanged(toggled(name)),
          ),
      ],
      builder: (context, toggle, open) => selected.isEmpty
          ? AppButton.withIcon(
              tonal: true,
              selected: open,
              onPressed: toggle,
              icon: const Icon(AppIcons.user),
              label: Text(label),
            )
          : MemberChoiceButton(
              label: label,
              members: selected,
              selected: true,
              onPressed: toggle,
            ),
    );
  }
}

/// A tonal button that opens a one-choice menu of [options] (key, label),
/// marked while [selected] is not the first option.
Widget musicSortMenu({
  required List<(String, String)> options,
  required String selected,
  required ValueChanged<String> onSelected,
  IconData icon = AppIcons.sortOrder,
}) {
  final label = options
      .firstWhere((entry) => entry.$1 == selected, orElse: () => options.first)
      .$2;
  return AppMenu(
    items: [
      for (final (key, text) in options)
        AppMenuItem(
          label: text,
          selected: key == selected,
          onSelected: () => onSelected(key),
        ),
    ],
    builder: (context, toggle, open) => AppButton.withIcon(
      tonal: true,
      selected: open || selected != options.first.$1,
      onPressed: toggle,
      icon: Icon(icon),
      label: Text(label),
    ),
  );
}

/// A row of controls under a section's search box: one line sliding
/// sideways on a phone, wrapped lines on a wider page.
Widget musicToolRow(
  BuildContext context,
  double gutter,
  List<Widget> controls,
) => MediaQuery.sizeOf(context).width < AppTokens.compact
    ? SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
        child: Row(spacing: 8, children: controls),
      )
    : Padding(
        padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: controls),
      );

/// Pages a song, session, work or curated playlist opens; ids are encoded
/// as one path segment.
String musicWorkPath(String id) => '/music/works/${Uri.encodeComponent(id)}';
String musicSessionPath(String id) =>
    '/music/sessions/${Uri.encodeComponent(id)}';
String musicMemberPath(String name) =>
    '/music/members/${Uri.encodeComponent(name)}';
String musicCatalogPath(String id) =>
    '/music/catalog/${Uri.encodeComponent(id)}';

class MusicSessionsSliver extends ConsumerWidget {
  const MusicSessionsSliver({super.key, required this.query});
  final MusicSessionQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _paged(
    context,
    ref.watch(musicSessionListProvider(query)),
    '场次',
    musicSessionRow,
  );
}

class MusicWorksSliver extends ConsumerWidget {
  const MusicWorksSliver({super.key, required this.query});
  final MusicWorkQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(musicWorkListProvider(query));
    final items = page.items;
    if (items.isEmpty && page.done) {
      return const SliverToBoxAdapter(
        child: AppEmpty(title: '没有找到作品', detail: '试试其他歌名、译名或原唱，或减少筛选条件。'),
      );
    }
    if (page.failure == null) return _paged(context, page, '作品', musicWorkRow);
    return SliverMainAxisGroup(
      slivers: [
        if (items.isNotEmpty)
          DecoratedSliver(
            decoration: AppCard.decorationOf(context, lift: false),
            sliver: SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, i) {
                final row = musicWorkRow(context, items[i]);
                return i == 0
                    ? row
                    : Column(
                        children: [
                          Divider(indent: row.textStartIndent),
                          row,
                        ],
                      );
              },
            ),
          ),
        SliverToBoxAdapter(
          child: AppError(
            message: items.isEmpty ? '作品加载失败' : '加载更多作品',
            retryLabel: items.isEmpty ? '重新加载' : '重试',
            compact: items.isNotEmpty,
            onRetry: page.retry,
          ),
        ),
      ],
    );
  }
}

Widget _paged<T>(
  BuildContext context,
  MusicPagedList<T> page,
  String noun,
  AppRow Function(BuildContext, T) row,
) {
  final items = page.items;
  if (items.isEmpty && page.done) {
    return SliverToBoxAdapter(child: AppEmpty(title: '没有符合条件的$noun'));
  }
  return SliverMainAxisGroup(
    slivers: [
      if (items.isNotEmpty)
        DecoratedSliver(
          decoration: AppCard.decorationOf(context, lift: false),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final child = row(context, items[i]);
              return i == 0
                  ? child
                  : Column(
                      children: [
                        Divider(indent: child.textStartIndent),
                        child,
                      ],
                    );
            },
          ),
        ),
      if (page.failure case final failure?)
        SliverToBoxAdapter(child: musicBrowseError(failure, noun, page.retry))
      else if (!page.done)
        SliverLayoutBuilder(
          builder: (context, constraints) {
            if (!page.loading) {
              if (constraints.remainingCacheExtent > 0) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) page.loadMore();
                });
              }
              return const SliverToBoxAdapter();
            }
            return SliverToBoxAdapter(
              child: items.isEmpty
                  ? const AppLoading.list()
                  : const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: AppLoading.inline()),
                    ),
            );
          },
        ),
    ],
  );
}

Widget musicBrowseError(Object error, String noun, VoidCallback retry) =>
    error is ApiFailure && error.kind == ApiFailureKind.notFound
    ? AppEmpty(title: '找不到该$noun')
    : AppError(
        message: error is ApiFailure ? error.message : '$noun加载失败',
        onRetry: retry,
      );

class MusicCatalogSliver extends ConsumerWidget {
  const MusicCatalogSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(musicCatalogPlaylistsProvider)
      .when(
        loading: () => const SliverToBoxAdapter(child: AppLoading.list()),
        error: (error, _) => SliverToBoxAdapter(
          child: musicBrowseError(
            error,
            '歌单',
            () => ref.invalidate(musicCatalogPlaylistsProvider),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const SliverToBoxAdapter(child: AppEmpty(title: '暂无歌单'));
          }
          final groups = <String, List<FmCatalogPlaylist>>{};
          for (final item in items) {
            (groups[item.category] ??= []).add(item);
          }
          return SliverList.list(
            children: [
              for (final group in groups.entries)
                AppSection(
                  header: group.key.isEmpty ? '其他' : group.key,
                  margin: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final item in group.value)
                      AppRow(
                        leadingWidth: 56,
                        leading: musicArtwork(
                          context,
                          cover: item.cover,
                          width: 56,
                        ),
                        title: _title(item.title),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.description.isNotEmpty)
                              Text(
                                item.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            Text(musicCatalogStats(item), style: _digits),
                          ],
                        ),
                        showChevron: true,
                        onTap: () => context.push(musicCatalogPath(item.id)),
                      ),
                  ],
                ),
            ],
          );
        },
      );
}

const _digits = TextStyle(fontFeatures: AppTheme.tabular);
Text _title(String value) => Text(
  value,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: const TextStyle(
    fontWeight: FontWeight.w600,
    fontFeatures: AppTheme.tabular,
  ),
);

String musicCatalogStats(FmCatalogPlaylist item) =>
    '${item.songCount} 首 · ${musicLength(item.duration)}';
String musicLength(Duration d) => d.inHours == 0
    ? musicDuration(d)
    : '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, "0")}:${(d.inSeconds % 60).toString().padLeft(2, "0")}';
String musicSessionDate(DateTime date) =>
    "${date.toIso8601String().substring(0, 10).replaceAll('-', '.')}  周${'一二三四五六日'[date.weekday - 1]}";

AppRow musicWorkRow(BuildContext context, FmWork work, {bool member = false}) =>
    AppRow(
      leadingWidth: 44,
      leading: musicArtwork(
        context,
        cover: work.cover,
        frame: work.frame,
        members: work.members,
        width: 44,
      ),
      title: _title(work.title),
      subtitle: Text(
        [
          work.originalArtist == null ? '原唱未登记' : '原唱 ${work.originalArtist}',
          if (member && work.memberCount != null)
            '她唱过 ${work.memberCount} 次'
          else
            '唱过 ${work.count} 次',
        ].join(' · '),
        style: _digits,
      ),
      trailing: work.hasAudio
          ? MusicWorkPlayButton(key: ValueKey(work.id), work: work)
          : null,
      onTap: () => context.push(musicWorkPath(work.id)),
    );

AppRow musicSessionRow(BuildContext context, FmSession session) => AppRow(
  leadingWidth: 96,
  leading: musicArtwork(
    context,
    cover: session.replayCover,
    frame: session.frame,
    width: 96,
    wide: true,
  ),
  title: _title(musicSessionDate(session.date)),
  subtitle: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (session.members.isNotEmpty)
        Text(
          session.members.join('、'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      if (session.title.isNotEmpty)
        Text(session.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ],
  ),
  value: Text('${session.songCount} 首', style: _digits),
  onTap: () => context.push(musicSessionPath(session.id)),
);

Widget musicArtwork(
  BuildContext context, {
  required double width,
  String? cover,
  String? frame,
  List<String> members = const [],
  bool wide = false,
  double radius = AppTokens.smallRadius,
}) {
  final height = wide ? width * 9 / 16 : width;
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final url = musicImageUrl(cover: cover, frame: frame, pixels: width * ratio);
  final colors = Theme.of(context).colorScheme;
  final fallback = wide
      ? ColoredBox(
          color: colors.surfaceContainerHigh,
          child: Icon(AppIcons.video, color: colors.onSurfaceVariant),
        )
      : MusicCover(members: members, size: width);
  return SizedBox(
    width: width,
    height: height,
    child: AppShape.clip(
      radius,
      url == null
          ? fallback
          : Image(
              image: MediaImagePolicy.preview(
                Uri.parse(url),
                logicalWidth: width,
                logicalHeight: height,
                devicePixelRatio: ratio,
              ),
              fit: BoxFit.cover,
              frameBuilder: (_, child, index, _) =>
                  index == null ? fallback : child,
              errorBuilder: (_, _, _) => fallback,
            ),
    ),
  );
}
