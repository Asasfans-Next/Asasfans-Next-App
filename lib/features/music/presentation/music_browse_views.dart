import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/presentation/content_images.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';
import 'music_cards.dart';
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
    ref.read(musicPlaylistSearchProvider.notifier).state = '';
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
        final list = AutoFillViewport(
          controller: _controller,
          resetKey: (widget.section, widget.resetKey),
          scrollResetKey: widget.resetKey,
          canLoadMore: widget.canLoadMore,
          onLoadMore: widget.onLoadMore ?? () {},
          child: scroll,
        );
        if (mq.size.width >= AppTokens.expanded) return list;
        return Stack(
          fit: StackFit.expand,
          children: [
            list,
            Positioned(
              right: gutter,
              bottom: mq.padding.bottom + 12,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) {
                  if (!_controller.hasClients ||
                      _controller.offset < mq.size.height) {
                    return const SizedBox.shrink();
                  }
                  return AppGlassButton.icon(
                    tooltip: '回到顶部',
                    icon: const Icon(AppIcons.collapse),
                    onPressed: () {
                      final duration = appMotion(
                        context,
                        AppTokens.controlMotion,
                      );
                      if (duration == Duration.zero) {
                        _controller.jumpTo(0);
                      } else {
                        unawaited(
                          _controller.animateTo(
                            0,
                            duration: duration,
                            curve: AppCurves.standard,
                          ),
                        );
                      }
                    },
                  );
                },
              ),
            ),
          ],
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

Widget musicMultiFilter(
  String title,
  String? selected,
  List<String> options,
  ValueChanged<String> onChanged, {
  Map<String, int>? counts,
  bool members = false,
}) {
  final current = selected == null || selected.isEmpty
      ? <String>[]
      : selected.split(',');
  final label = current.isEmpty
      ? title
      : current.length > 1
      ? '$title · ${current.length}'
      : current.single;
  return Builder(
    builder: (context) {
      Future<void> open() async {
        final chosen = current.toSet();
        final result = await showAppSheet<String>(
          context,
          anchorContext: context,
          builder: (sheet) => StatefulBuilder(
            builder: (_, refresh) => AppFilterPanel(
              title: title,
              onClose: () => Navigator.pop(sheet),
              onReset: () => refresh(chosen.clear),
              onApply: () => Navigator.pop(
                sheet,
                (members
                        ? options.where(chosen.contains)
                        : (chosen.toList()..sort()))
                    .join(','),
              ),
              sections: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in options)
                      AppChoice(
                        label: Text(
                          counts?[option] == null
                              ? option
                              : '$option  ${counts![option]}',
                        ),
                        selected: chosen.contains(option),
                        onSelected: (on) => refresh(() {
                          if (on) {
                            chosen.add(option);
                          } else {
                            chosen.remove(option);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
        if (result != null && context.mounted) onChanged(result);
      }

      if (members && current.isNotEmpty) {
        return MemberChoiceButton(
          label: current.length <= 2 ? current.join('、') : label,
          members: current,
          selected: true,
          onPressed: open,
        );
      }
      return AppButton(
        tonal: true,
        selected: current.isNotEmpty,
        onPressed: options.isEmpty ? null : open,
        child: Text(members ? '全部成员' : label),
      );
    },
  );
}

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
    if (MediaQuery.sizeOf(context).width < AppTokens.expanded) {
      return musicMultiFilter(
        '成员',
        members,
        asfmMembers,
        onChanged,
        counts: counts,
        members: true,
      );
    }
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
    return SliverMainAxisGroup(
      slivers: [
        if (items.isNotEmpty)
          SliverLayoutBuilder(
            builder: (context, constraints) {
              const gap = AppTokens.itemGap;
              final columns =
                  ((constraints.crossAxisExtent + gap) ~/ (144 + gap)).clamp(
                    1,
                    items.length,
                  );
              final width =
                  ((constraints.crossAxisExtent + gap) / columns - gap).clamp(
                    0.0,
                    200.0,
                  );
              return SliverList.builder(
                itemCount: (items.length + columns - 1) ~/ columns,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: gap,
                    children: [
                      for (final work
                          in items.skip(index * columns).take(columns))
                        SizedBox(
                          width: width,
                          child: musicWorkCard(context, work),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (page.failure != null)
          SliverToBoxAdapter(
            child: AppError(
              message: items.isEmpty ? '作品加载失败' : '加载更多作品',
              retryLabel: items.isEmpty ? '重新加载' : '重试',
              compact: items.isNotEmpty,
              onRetry: page.retry,
            ),
          )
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
}

Widget musicBrowseError(Object error, String noun, VoidCallback retry) =>
    error is ApiFailure && error.kind == ApiFailureKind.notFound
    ? AppEmpty(title: '找不到该$noun')
    : AppError(
        message: error is ApiFailure ? error.message : '$noun加载失败',
        onRetry: retry,
      );

String musicCatalogStats(FmCatalogPlaylist item) {
  final ms = item.duration.inMilliseconds;
  final minutes = (ms / Duration.millisecondsPerMinute).round();
  final duration = switch (ms) {
    >= Duration.millisecondsPerHour => '${minutes ~/ 60} 小时 ${minutes % 60} 分',
    > 0 && < Duration.millisecondsPerMinute => '不足 1 分钟',
    _ => '${minutes.clamp(0, 59)} 分钟',
  };
  return '${item.songCount} 首 · $duration';
}

String musicLength(Duration d) => d.inHours == 0
    ? musicDuration(d)
    : '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, "0")}:${(d.inSeconds % 60).toString().padLeft(2, "0")}';
String musicSessionDate(DateTime date) =>
    "${date.toIso8601String().substring(0, 10).replaceAll('-', '.')}  周${'一二三四五六日'[date.weekday - 1]}";

Widget musicWorkCard(BuildContext context, FmWork work) => MusicPlaylistCard(
  title: work.title,
  detail: work.originalArtist ?? '原唱未登记',
  count: '唱过 ${work.count} 次',
  cover: work.cover,
  frame: work.frame,
  members: work.members,
  play: work.hasAudio
      ? MusicWorkPlayButton(key: ValueKey(work.id), work: work)
      : null,
  onTap: () => context.push(musicWorkPath(work.id)),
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
  if (!wide) {
    return MusicCover(
      members: members,
      size: width,
      cover: cover,
      frame: frame,
      radius: radius,
    );
  }
  final height = width * 9 / 16;
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final url = musicImageUrl(cover: cover, frame: frame, pixels: width * ratio);
  final colors = Theme.of(context).colorScheme;
  final fallback = ColoredBox(
    color: colors.surfaceContainerHigh,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(AppIcons.video, color: colors.onSurfaceVariant),
        if (members.isNotEmpty)
          Align(
            alignment: Alignment.bottomCenter,
            child: MemberBar(
              members: members,
              fallback: colors.primary,
              thickness: 3,
              horizontal: true,
            ),
          ),
      ],
    ),
  );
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
