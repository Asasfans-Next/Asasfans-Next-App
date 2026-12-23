import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/domain/content_identity.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../../../shared/widgets/feed_offset_memory.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../../shared/widgets/query_summary.dart';
import '../../handoff/application/handoff_coordinator.dart';
import '../../handoff/application/handoff_providers.dart';
import '../../handoff/domain/return_context.dart';
import '../../handoff/presentation/anchor_restore.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/presentation/rule_filter_scope.dart';
import '../application/content_providers.dart';
import '../application/dynamic_feed_controller.dart';
import '../application/fanart_feed_controller.dart' show FeedStatus;
import '../domain/dynamic_repository.dart';
import '../domain/saved_channel.dart';
import 'content_images.dart';
import 'content_search_control.dart';
import 'dynamic_card.dart';
import 'feed_status_footer.dart';
import 'saved_channel_bar.dart';

/// Historical dynamics list with keyword search and auto-append.
class DynamicFeedView extends ConsumerStatefulWidget {
  const DynamicFeedView({super.key});

  @override
  ConsumerState<DynamicFeedView> createState() => _DynamicFeedViewState();
}

class _DynamicFeedViewState extends ConsumerState<DynamicFeedView>
    with FeedOffsetMemory {
  @override
  String get offsetStorageId => 'feed-offset-dynamics';

  ScrollController get _scrollController => feedScrollController();
  late final DynamicFeedController _controller = ref.read(
    dynamicFeedControllerProvider,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.loadInitial();
      unawaited(_restoreReturn());
    });
    _handoff.addListener(_onHandoff);
  }

  late final HandoffCoordinator _handoff = ref.read(handoffCoordinatorProvider);

  /// A 继续挑选 aimed at this feed while it is already built.
  void _onHandoff() {
    if (mounted && _handoff.hasBrowseRestoreFor('dynamics')) {
      unawaited(_restoreReturn());
    }
  }

  @override
  void dispose() {
    _handoff.removeListener(_onHandoff);
    super.dispose();
  }

  /// Bumped by each restore that starts; an older one then stops.
  var _restoreSerial = 0;

  /// Identities in display order, as last built.
  List<ContentIdentity> _visible = const [];

  Future<void> _restoreReturn() async {
    final pending = await ref
        .read(handoffCoordinatorProvider)
        .listRestoreFor(ContentChannel.dynamics.slug);
    if (!mounted || pending == null) return;
    // One restore at a time, and only while the user has not moved on: a
    // newer restore, or a query or refresh of their own, ends this one.
    final serial = ++_restoreSerial;
    var generation = _controller.generation;
    bool current() =>
        mounted &&
        serial == _restoreSerial &&
        _controller.generation == generation;
    if (pending.query case final values?) {
      final applying = _controller.applyQuery(
        ChannelSpec(
          version: ChannelSpec.currentVersion,
          values: values,
        ).toDynamic(),
      );
      generation = _controller.generation;
      await applying;
    }
    final anchor = pending.anchor;
    if (anchor == null || !current()) return;
    await waitForFirstPage(
      _controller,
      () =>
          _controller.state.status == FeedStatus.idle ||
          _controller.state.status == FeedStatus.loadingFirstPage,
    );
    // _visible is refreshed by the build that follows a change, not by it.
    await WidgetsBinding.instance.endOfFrame;
    for (var page = 0; page < restorePageBudget; page++) {
      // The viewport may be filling itself; let that page land first.
      await waitForFirstPage(
        _controller,
        () => _controller.state.status == FeedStatus.appending,
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!current()) return;
      if (_visible.contains(anchor.identity) ||
          _controller.state.status != FeedStatus.ready) {
        break;
      }
      await _controller.loadMore();
    }
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !current()) return;
    // The return decides the position now, not a remembered offset.
    cancelOffsetSettle();
    final result = await restoreAnchor(
      scope: context,
      controller: _scrollController,
      anchor: anchor,
      order: _visible,
    );
    if (result == AnchorRestore.offsetOnly && mounted) {
      showAnchorFallbackNotice(context);
    }
  }

  void _applyQuery(DynamicQuery query) {
    _controller.applyQuery(query);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final state = _controller.state;
      // The controls sit over the reading column they filter, from the same
      // left edge as every other channel.
      final filters = Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppTokens.readingWidth + 32,
          ),
          child: _DynamicFilterBar(query: state.query, onChanged: _applyQuery),
        ),
      );
      return RuleFilterScope(
        items: state.items,
        subjectOf: RuleSubjects.dynamic,
        unavailableBuilder: (status) => FeedScrollView(
          controller: _scrollController,
          onRefresh: _controller.refresh,
          header: [filters],
          placeholder: status,
        ),
        builder: (visible) => AutoFillViewport(
          controller: _scrollController,
          resetKey: (_controller.generation, visible.epoch),
          scrollResetKey: state.query,
          canLoadMore: state.status == FeedStatus.ready,
          onLoadMore: () => _controller.loadMore(automatic: true),
          child: _buildBody(
            state.copyWith(items: visible.items),
            visible.userHidden.length,
            [
              filters,
              if (state.status == FeedStatus.failed && visible.items.isNotEmpty)
                FeedStaleNotice(
                  failure: state.failure,
                  onRetry: _controller.refresh,
                ),
              RuleStatusBar(visibility: visible),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildBody(DynamicFeedState state, int hidden, List<Widget> header) {
    _visible = [for (final post in state.items) post.identity];
    final returnQuery = ChannelSpec.ofDynamic(state.query).values;
    final placeholder = state.items.isNotEmpty
        ? null
        : switch (state.status) {
            FeedStatus.failed => AppError(
              message: state.failure?.message ?? '内容加载失败',
              failure: state.failure,
              onRetry: _controller.refresh,
            ),
            FeedStatus.idle ||
            FeedStatus.loadingFirstPage => const _DynamicSkeleton(),
            FeedStatus.endOfList ||
            FeedStatus.stalled when hidden > 0 => AppEmpty(
              icon: AppIcons.rulesFiltered,
              title: '已加载的 $hidden 条内容都被你的规则屏蔽',
              actionLabel: '查看内容规则',
              onAction: () => context.go('/mine/rules'),
            ),
            FeedStatus.endOfList => AppEmpty.filtered(
              noun: '动态',
              filtered: state.query != const DynamicQuery(),
              onClear: () => _applyQuery(const DynamicQuery()),
              onRefresh: _controller.refresh,
            ),
            _ => null,
          };
    return FeedScrollView(
      storageKey: const PageStorageKey('historical-dynamics-feed'),
      controller: _scrollController,
      onRefresh: _controller.refresh,
      header: header,
      placeholder: placeholder,
      slivers: [
        // One reading column: a comfortable line length on wide windows
        // rather than a wall of cards, left-aligned like the other channels.
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverPadding(
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              0,
              math.max(
                16,
                constraints.crossAxisExtent - AppTokens.readingWidth - 16,
              ),
              0,
            ),
            sliver: SliverList.separated(
              itemCount: state.items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) => DynamicCard(
                key: ValueKey(state.items[index].identity),
                post: state.items[index],
                returnQuery: returnQuery,
                anchorOf: () => ReturnAnchor(
                  identity: state.items[index].identity,
                  offset: _scrollController.hasClients
                      ? _scrollController.offset
                      : null,
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: FeedStatusFooter(
            status: state.status,
            failure: state.failure,
            onRetry: _controller.loadMore,
            onRefresh: _controller.refresh,
          ),
        ),
      ],
    );
  }
}

/// Entries of the feed's own shape while the first page loads.
class _DynamicSkeleton extends StatelessWidget {
  const _DynamicSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget line(double share, double height) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: share,
      child: AppLoading.box(
        height: height,
        radius: AppTokens.nestedThumbRadius,
      ),
    );
    final gutter = AppTokens.gutter(MediaQuery.sizeOf(context).width);
    return Semantics(
      label: '正在加载',
      excludeSemantics: true,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppTokens.readingWidth + 2 * gutter,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final last in const [.72, .46, .6]) ...[
                  const SizedBox(height: AppTokens.cardPadding),
                  Row(
                    children: [
                      const AppLoading.box(
                        width: 38,
                        height: 38,
                        radius: AppTokens.pillRadius,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [line(.32, 14), line(.5, 10)],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  line(1, 14),
                  const SizedBox(height: 12),
                  line(.94, 14),
                  const SizedBox(height: 12),
                  line(last, 14),
                  const SizedBox(height: 28),
                  const Divider(height: 1),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DynamicFilterBar extends ConsumerWidget {
  const _DynamicFilterBar({required this.query, required this.onChanged});
  final DynamicQuery query;
  final ValueChanged<DynamicQuery> onChanged;

  /// What the panel's four groups and its bars take at the default text size;
  /// the popover is no taller than that, and scrolls past it.
  static const _panelExtent = 720.0;

  /// Opens over the feed instead of pushing it down: beside the button on a
  /// wide window, a half-height sheet on a phone.
  Future<void> _filter(
    BuildContext context,
    BuildContext button,
    WidgetRef ref,
  ) async {
    final feed = ref.read(dynamicFeedControllerProvider);
    final window = MediaQuery.sizeOf(context);
    final next = await showAppSheet<DynamicQuery>(
      context,
      anchorContext: button,
      detents: window.width >= AppTokens.expanded
          ? [
              math.min(
                .9,
                MediaQuery.textScalerOf(context).scale(_panelExtent) /
                    window.height,
              ),
            ]
          : const [.62, .92],
      // A query applied from elsewhere replaces the draft being edited.
      builder: (sheet) => ListenableBuilder(
        listenable: feed,
        builder: (_, _) => _DynamicFilterPanel(
          key: ValueKey(feed.state.query),
          query: feed.state.query,
          onApply: (next) => Navigator.pop(sheet, next),
          onClose: () => Navigator.pop(sheet),
        ),
      ),
    );
    if (next != null && context.mounted) onChanged(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members =
        ref.watch(dynamicMembersProvider).valueOrNull ??
        const <DynamicMember>[];
    final member = members
        .where((member) => member.id == query.memberId)
        .firstOrNull;
    final feed = ref.read(dynamicFeedControllerProvider);
    final isBusy = feed.state.isBusy;
    // What the panel sets; the keyword has its own field.
    final count =
        (query.memberId == null ? 0 : 1) +
        (query.type == null ? 0 : 1) +
        (query.from == null && query.to == null ? 0 : 1) +
        (query.sort == DynamicSort.newest ? 0 : 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ContentSearchControl.rowWidth,
              ),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: ContentSearchControl(
                      value: query.keyword,
                      hint: '搜索历史动态',
                      expanded: true,
                      onSubmitted: (keyword) =>
                          onChanged(query.copyWith(keyword: keyword)),
                      filter: Builder(
                        builder: (button) => AppButton.icon(
                          tooltip: '筛选与排序',
                          selected: count > 0,
                          icon: Badge(
                            isLabelVisible: count > 0,
                            label: Text('$count'),
                            child: const Icon(AppIcons.filter),
                          ),
                          onPressed: () => _filter(context, button, ref),
                        ),
                      ),
                    ),
                  ),
                  AppMenu(
                    tooltip: '更多内容操作',
                    filled: true,
                    icon: AppIcons.more,
                    items: [
                      SavedChannelBar.menuEntry(
                        context,
                        ref,
                        feed: ChannelFeed.dynamic,
                        currentSpec: () => ChannelSpec.ofDynamic(query),
                        onOpen: (spec) => onChanged(spec.toDynamic()),
                      ),
                      AppMenuItem(
                        label: '刷新',
                        icon: AppIcons.refresh,
                        enabled: !isBusy,
                        onSelected: isBusy ? null : feed.refresh,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          QuerySummary(
            padding: const EdgeInsets.only(top: 2),
            clearTooltip: '清除筛选',
            onClear: () => onChanged(const DynamicQuery()),
            applied: [
              if (query.keyword.isNotEmpty)
                (
                  label: '“${query.keyword}”',
                  remove: () => onChanged(query.copyWith(keyword: '')),
                ),
              if (query.memberId != null)
                (
                  label: member?.name ?? '指定成员',
                  remove: () => onChanged(query.copyWith(clearMember: true)),
                ),
              if (query.type != null)
                (
                  label: dynamicTypeLabel(query.type!),
                  remove: () => onChanged(query.copyWith(clearType: true)),
                ),
              if (query.from != null || query.to != null)
                (
                  label: _rangeLabel(query.from, query.to),
                  remove: () => onChanged(query.copyWith(clearRange: true)),
                ),
              if (query.sort != DynamicSort.newest)
                (
                  label: _sortLabel(query.sort),
                  remove: () =>
                      onChanged(query.copyWith(sort: DynamicSort.newest)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The day before the server's exclusive [to], by calendar date: a day that
/// starts daylight saving is 23 hours long.
DateTime _lastDay(DateTime to) => DateTime(to.year, to.month, to.day - 1);

/// A date range in words. The picker stores calendar dates and the server's
/// `to` is exclusive, so the last day shown is the one before it.
String _rangeLabel(DateTime? from, DateTime? to) {
  String day(DateTime value) => '${value.year}年${value.month}月${value.day}日';
  final last = to == null ? null : _lastDay(to);
  return switch ((from, last)) {
    (final from?, final last?) when DateUtils.isSameDay(from, last) => day(
      from,
    ),
    (final from?, final last?) => '${day(from)}–${day(last)}',
    (final from?, null) => '${day(from)} 起',
    (null, final last?) => '至 ${day(last)}',
    _ => '已选日期',
  };
}

String _sortLabel(DynamicSort sort) => switch (sort) {
  DynamicSort.newest => '最新发布',
  DynamicSort.oldest => '最早发布',
  DynamicSort.likes => '点赞最多',
  DynamicSort.comments => '评论最多',
};

class _DynamicFilterPanel extends ConsumerStatefulWidget {
  const _DynamicFilterPanel({
    super.key,
    required this.query,
    required this.onApply,
    required this.onClose,
  });
  final DynamicQuery query;
  final ValueChanged<DynamicQuery> onApply;
  final VoidCallback onClose;
  @override
  ConsumerState<_DynamicFilterPanel> createState() =>
      _DynamicFilterPanelState();
}

class _DynamicFilterPanelState extends ConsumerState<_DynamicFilterPanel> {
  late DynamicQuery _draft = widget.query;
  // A chosen extra member keeps the section open; the notice was accepted.
  late bool _moreOpen =
      _draft.memberId != null && !_primaryIds.contains(_draft.memberId);

  Future<void> _toggleMore() async {
    if (!_moreOpen && !await confirmMoreMembers(context)) return;
    if (mounted) setState(() => _moreOpen = !_moreOpen);
  }

  static const _primaryIds = [
    'uid:672328094',
    'uid:672353429',
    'uid:672342685',
    'uid:3537115310721181',
    'uid:3537115310721781',
    'uid:703007996',
  ];

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _draft.from != null && _draft.to != null
          ? DateTimeRange(start: _draft.from!, end: _lastDay(_draft.to!))
          : null,
    );
    if (picked == null || !mounted) return;
    // The server's `to` is exclusive and serialized as a date. Preserve the
    // selected last day, including when the user chooses just one day.
    setState(
      () => _draft = _draft.copyWith(
        from: picked.start,
        to: DateTime(picked.end.year, picked.end.month, picked.end.day + 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(dynamicMembersProvider);
    final roster = members.valueOrNull ?? const <DynamicMember>[];
    final primary = [
      for (final id in _primaryIds)
        ...roster.where((member) => member.id == id),
    ];
    final other = roster.where((member) => !_primaryIds.contains(member.id));
    Widget memberButton(DynamicMember member) => MemberChoiceButton(
      label: member.name,
      members: [member.name],
      image: member.avatarUrl,
      selected: _draft.memberId == member.id,
      onPressed: () =>
          setState(() => _draft = _draft.copyWith(memberId: member.id)),
    );
    return AppFilterPanel(
      title: '筛选动态',
      onReset: () => setState(() => _draft = const DynamicQuery()),
      onApply: () => widget.onApply(_draft),
      onClose: widget.onClose,
      sections: [
        AppFilterSection(
          title: '成员',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (members.isLoading) ...[
                const AppLoading.box(height: 40),
                const SizedBox(height: 8),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppChoice(
                    selected: _draft.memberId == null,
                    onSelected: (_) => setState(
                      () => _draft = _draft.copyWith(clearMember: true),
                    ),
                    label: const Text('全部成员'),
                  ),
                  for (final member in primary) memberButton(member),
                ],
              ),
              if (members.hasError)
                AppError(
                  compact: true,
                  message: '成员暂时加载失败',
                  onRetry: () => ref.invalidate(dynamicMembersProvider),
                ),
              if (other.isNotEmpty) ...[
                const SizedBox(height: 12),
                AppButton(
                  onPressed: _toggleMore,
                  child: Row(
                    children: [
                      const Expanded(child: Text('更多成员')),
                      AnimatedRotation(
                        turns: _moreOpen ? .5 : 0,
                        duration: appMotion(context, AppTokens.controlMotion),
                        child: const Icon(AppIcons.expand),
                      ),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: appMotion(context, AppTokens.controlMotion),
                  curve: AppCurves.standard,
                  alignment: Alignment.topCenter,
                  child: !_moreOpen
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final member in other) memberButton(member),
                            ],
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
        AppFilterSection(
          title: '动态类型',
          child: AppChoiceWrap<DynamicType?>(
            values: const [null, ...DynamicType.values],
            labelOf: (type) => type == null ? '全部' : dynamicTypeLabel(type),
            selected: _draft.type,
            onChanged: (type) => setState(
              () => _draft = type == null
                  ? _draft.copyWith(clearType: true)
                  : _draft.copyWith(type: type),
            ),
          ),
        ),
        AppFilterSection(
          title: '发布日期',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                onPressed: _pickRange,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.dateRange),
                    SizedBox(width: 8),
                    Text('选择日期'),
                  ],
                ),
              ),
              if (_draft.from != null && _draft.to != null)
                Text(
                  '${_day(_draft.from!)} — ${_day(_lastDay(_draft.to!))}',
                  style: const TextStyle(fontFeatures: AppTheme.tabular),
                ),
              if (_draft.from != null || _draft.to != null)
                AppButton.icon(
                  tooltip: '清除日期',
                  icon: const Icon(AppIcons.close),
                  onPressed: () => setState(
                    () => _draft = _draft.copyWith(clearRange: true),
                  ),
                ),
            ],
          ),
        ),
        AppFilterSection(
          title: '排序',
          child: AppSegments<DynamicSort>(
            values: DynamicSort.values,
            labelOf: _sortLabel,
            selected: _draft.sort,
            onChanged: (sort) =>
                setState(() => _draft = _draft.copyWith(sort: sort)),
          ),
        ),
      ],
    );
  }

  static String _day(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}
