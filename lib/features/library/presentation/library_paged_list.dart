import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/auto_fill_viewport.dart';
import '../application/library_pager.dart';
import 'library_common.dart';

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

  /// What stands where the rows would be, or after the last of them.
  Widget _end(BuildContext context, LibraryListState<T> state) {
    if (state.items.isEmpty) {
      if (state.loading) {
        return const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: AppLoading.list(),
        );
      }
      return switch (state.failure) {
        final failure? => AppError(
          icon: AppIcons.warning,
          message: libraryError(failure),
          onRetry: widget.pager.retry,
        ),
        null => AppEmpty(title: widget.empty, detail: widget.emptyHint),
      };
    }
    if (state.failure case final failure?) {
      return AppError(
        compact: true,
        icon: AppIcons.warning,
        message: libraryError(failure),
        onRetry: widget.pager.retry,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: state.loading && state.ready
            ? const AppLoading.inline(size: 22)
            : Text(
                state.loading || state.next != null ? '' : '已显示全部',
                style: Theme.of(context).textTheme.bodySmall,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final padding = MediaQuery.paddingOf(context);
    return AutoFillViewport(
      controller: _scroll,
      resetKey: (widget.pager, state.epoch),
      // Taking a row out reads the list again; the reader stays where they
      // were rather than being sent back to the top.
      scrollResetKey: widget.pager,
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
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
                        // The card's corners, which a row's swipe tray would
                        // otherwise square off.
                        const corner = Radius.circular(AppTokens.cardRadius);
                        final first = index == 0 && !opens;
                        final last = index == state.items.length - 1;
                        var row = widget.itemBuilder(context, item);
                        if (first || last) {
                          row = ClipRRect(
                            borderRadius: BorderRadius.vertical(
                              top: first ? corner : Radius.zero,
                              bottom: last ? corner : Radius.zero,
                            ),
                            child: row,
                          );
                        }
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
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    section,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                          fontFeatures: AppTheme.tabular,
                                        ),
                                  ),
                                ),
                              )
                            else if (index > 0)
                              Divider(indent: widget.dividerIndent),
                            row,
                          ],
                        );
                      },
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(bottom: padding.bottom),
                  child: _end(context, state),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
