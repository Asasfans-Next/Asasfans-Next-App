import 'package:flutter/material.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../application/library_pager.dart';
import 'library_common.dart';
import '../../../shared/widgets/feed_scroll_view.dart';

class LibraryPagedList<T> extends StatefulWidget {
  const LibraryPagedList({
    required this.state,
    required this.pager,
    required this.empty,
    required this.itemBuilder,
    this.header,
    this.emptyHint,
    this.sectionOf,
    this.dividerIndent = 16,
    super.key,
  });
  final LibraryListState<T> state;
  final LibraryPager<T> pager;
  final String empty;

  /// How something gets here, said under [empty].
  final String? emptyHint;
  final Widget Function(BuildContext, T) itemBuilder;
  final Widget? header;

  /// The run an item belongs to, headed where it changes, such as its day.
  final String Function(T)? sectionOf;

  /// Where the hairline between two items starts: under their text, past
  /// any leading picture.
  final double dividerIndent;
  @override
  State<LibraryPagedList<T>> createState() => _LibraryPagedListState<T>();
}

class _LibraryPagedListState<T> extends State<LibraryPagedList<T>> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final padding = MediaQuery.paddingOf(context);
    return AutoFillViewport(
      controller: _scroll,
      resetKey: (widget.pager, state.epoch),
      scrollResetKey: (widget.pager, state.epoch),
      canLoadMore: state.canLoadMore,
      onLoadMore: widget.pager.loadMore,
      child: RefreshIndicator(
        onRefresh: widget.pager.refresh,
        edgeOffset: padding.top,
        child: Scrollbar(
          controller: _scroll,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: padding.top + 4)),
              if (widget.header != null)
                SliverToBoxAdapter(child: widget.header),
              if (state.items.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  sliver: DecoratedSliver(
                    decoration: AppCard.decorationOf(context, lift: false),
                    sliver: SliverList.builder(
                      itemCount: state.items.length,
                      itemBuilder: (context, index) {
                        final item = state.items[index];
                        final section = widget.sectionOf?.call(item);
                        final opens =
                            section != null &&
                            (index == 0 ||
                                widget.sectionOf!(state.items[index - 1]) !=
                                    section);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (opens)
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  index == 0 ? 12 : 16,
                                  16,
                                  0,
                                ),
                                child: Text(
                                  section,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                        fontFeatures: AppTheme.tabular,
                                      ),
                                ),
                              )
                            else if (index > 0)
                              Divider(indent: widget.dividerIndent),
                            widget.itemBuilder(context, item),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 20 + padding.bottom),
                  child: Center(
                    child: state.loading
                        ? const AppLoading()
                        : state.failure != null
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(libraryError(state.failure!)),
                              const SizedBox(height: 8),
                              AppButton(
                                onPressed: widget.pager.retry,
                                child: const Text('重试'),
                              ),
                            ],
                          )
                        : state.items.isEmpty
                        ? FeedMessage(
                            icon: AppIcons.empty,
                            text: widget.empty,
                            detail: widget.emptyHint,
                          )
                        : Text(
                            state.next == null ? '已显示全部' : '',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
