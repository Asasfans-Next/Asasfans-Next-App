import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../library/presentation/library_common.dart';
import '../../library/presentation/library_paged_list.dart';
import '../application/update_providers.dart';
import '../domain/update_repository.dart';
import 'update_card.dart';

/// The in-app inbox.
class UpdatesPage extends ConsumerStatefulWidget {
  const UpdatesPage({super.key});
  @override
  ConsumerState<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends ConsumerState<UpdatesPage> {
  UpdateFilter _filter = UpdateFilter.inbox;

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(updateControllerProvider);
    final state = ref.watch(updateListProvider(_filter));
    final pager = ref.read(updateListProvider(_filter).notifier);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('更新'),
        actions: [
          AppButton.withIcon(
            tonal: true,
            tooltip: '全部标记已读',
            onPressed: state.items.isEmpty ? null : controller.markAllRead,
            icon: const Icon(AppIcons.markAllRead),
            label: const Text('全部已读'),
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryPagedList(
          state: state,
          pager: pager,
          empty: switch (_filter) {
            UpdateFilter.inbox => '收件箱是空的',
            UpdateFilter.unread => '没有未读更新',
            UpdateFilter.archived => '没有归档的更新',
          },
          dividerIndent: UpdateCard.dividerIndent,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: AppSegments<UpdateFilter>(
                  values: UpdateFilter.values,
                  labelOf: (filter) => switch (filter) {
                    UpdateFilter.inbox => '收件箱',
                    UpdateFilter.unread => '未读',
                    UpdateFilter.archived => '已归档',
                  },
                  selected: _filter,
                  onChanged: (filter) => setState(() => _filter = filter),
                ),
              ),
              const UpdateStatusBanner(),
            ],
          ),
          itemBuilder: (context, event) => UpdateCard(event: event),
        ),
      ),
    );
  }
}

/// Says when an inbox action could not be saved.
class UpdateStatusBanner extends ConsumerWidget {
  const UpdateStatusBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failure = ref.watch(updateControllerProvider).storageFailure;
    if (failure == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: AppSection(
        children: [
          AppRow(
            leading: const Icon(AppIcons.warning),
            title: Semantics(liveRegion: true, child: Text(failure.message)),
          ),
        ],
      ),
    );
  }
}
