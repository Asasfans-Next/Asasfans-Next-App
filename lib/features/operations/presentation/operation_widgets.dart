import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/media_cover.dart';
import '../application/operations_controller.dart';
import '../domain/app_operations.dart';

Future<void> openOperation(
  BuildContext context,
  WidgetRef ref,
  OperationAction action,
) async {
  if (action.type == 'collection' &&
      RegExp(r'^[a-z0-9-]+$').hasMatch(action.value)) {
    await context.push<void>('/collections/${action.value}');
    return;
  }
  final uri = action.type == 'url' ? operationHttps(action.value) : null;
  if (uri == null) return;
  final toast = captureAppToast(context);
  final opened = await ref.read(externalLinkServiceProvider).open(uri);
  if (!opened) {
    toast('无法打开链接');
  }
}

/// The fanart channel's entry to live campaigns: a slim strip that the viewer
/// can close into a button beside the channel tabs (see [CampaignShortcuts]).
class CampaignStrip extends ConsumerWidget {
  const CampaignStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(operationsProvider.notifier);
    final campaigns = ref
        .watch(operationsProvider)
        .campaigns
        .where((item) => item.strip && !controller.collapsed(item.id))
        .toList();
    if (campaigns.isEmpty) return const SizedBox.shrink();
    for (final item in campaigns) {
      controller.report('strip', item.id, 'impression');
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        spacing: 8,
        children: [
          for (final item in campaigns)
            _CampaignRow(
              item: item,
              onOpen: () {
                controller.report('strip', item.id, 'click');
                openOperation(context, ref, item.action!);
              },
              onCollapse: () async {
                controller.report('strip', item.id, 'dismiss');
                final toast = captureAppToast(context);
                try {
                  await controller.collapse(item.id);
                } catch (_) {
                  toast('收起状态保存失败');
                }
              },
            ),
        ],
      ),
    );
  }
}

class _CampaignRow extends StatelessWidget {
  const _CampaignRow({
    required this.item,
    required this.onOpen,
    required this.onCollapse,
  });
  final AppOperation item;
  final VoidCallback onOpen, onCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // With large text the button takes a row of its own, so the title keeps
    // its words.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final open = AppButton.withIcon(
      primary: true,
      onPressed: onOpen,
      icon: const Icon(AppIcons.proceed),
      label: Text(item.buttonLabel),
    );
    final row = Row(
      children: [
        // The icon it collapses into, beside the channel tabs.
        Icon(AppIcons.activity, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: AppTokens.rowLeadingGap),
        Expanded(
          child: Text(
            item.title,
            maxLines: stacked ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (!stacked) open,
        AppButton.icon(
          tooltip: '收起',
          onPressed: onCollapse,
          icon: const Icon(AppIcons.close),
        ),
      ],
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row,
                Padding(padding: const EdgeInsets.only(bottom: 8), child: open),
              ],
            )
          : row,
    );
  }
}

/// Closed campaign strips, kept as buttons beside the tabs until they end.
class CampaignShortcuts extends ConsumerWidget {
  const CampaignShortcuts({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(operationsProvider.notifier);
    final campaigns = ref
        .watch(operationsProvider)
        .campaigns
        .where((item) => item.strip && controller.collapsed(item.id));
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final item in campaigns)
          AppButton.icon(
            tooltip: item.title,
            filled: true,
            onPressed: () {
              controller.report('strip', item.id, 'click');
              openOperation(context, ref, item.action!);
            },
            icon: Icon(
              AppIcons.activity,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
      ],
    );
  }
}

String _date(DateTime value) {
  final local = value.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// 今日's live announcements, newest first, with a dot on unread ones.
class AnnouncementCards extends ConsumerWidget {
  const AnnouncementCards({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(operationsProvider).announcements
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AnnouncementList(items: items),
    );
  }
}

/// Announcement rows in one card, shared by 今日 and the full list.
class AnnouncementList extends ConsumerWidget {
  const AnnouncementList({required this.items, super.key});
  final List<AppOperation> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(operationsProvider).now;
    final controller = ref.read(operationsProvider.notifier);
    return AppSection(
      dividerIndent: _AnnouncementRow.textStart,
      children: [
        for (final item in items)
          _AnnouncementRow(
            item: item,
            unread: !controller.read(item.id),
            ended: item.endedAt(now),
            onTap: () => showAnnouncement(context, ref, item),
          ),
      ],
    );
  }
}

class _AnnouncementRow extends StatelessWidget {
  const _AnnouncementRow({
    required this.item,
    required this.unread,
    required this.ended,
    required this.onTap,
  });
  final AppOperation item;
  final bool unread, ended;
  final VoidCallback onTap;

  static const _dot = 8.0, _dotGap = 12.0;
  static final textStart = AppTokens.rowInset.left + _dot + _dotGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final titleStyle = theme.textTheme.titleSmall!;
    return AppPressable(
      radius: AppTokens.controlRadius,
      pressScale: 0.985,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Centred on the title's line at any text size.
            SizedBox(
              height:
                  MediaQuery.textScalerOf(context).scale(titleStyle.fontSize!) *
                  titleStyle.height!,
              child: Center(
                child: Semantics(
                  label: unread ? '未读' : null,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: unread
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      shape: AppShape.circle,
                    ),
                    child: const SizedBox.square(dimension: _dot),
                  ),
                ),
              ),
            ),
            const SizedBox(width: _dotGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                  Text(
                    [_date(item.startsAt), if (ended) '已结束'].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                  if (item.body.isNotEmpty)
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                ],
              ),
            ),
            if (item.image != null)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: AppShape.clip(
                  AppTokens.smallRadius,
                  SizedBox.square(
                    dimension: 64,
                    child: MediaCover(image: item.image!.url, aspectRatio: 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Every announcement this platform was sent, ended ones included.
class AnnouncementsPage extends ConsumerWidget {
  const AnnouncementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(operationsProvider);
    final items = state.announcementHistory;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('公告')),
      // Inside the body, so MediaQuery carries the page bar height.
      body: Builder(
        builder: (context) {
          if (items.isEmpty && state.ready && !state.loading) {
            return state.fresh
                ? const AppEmpty(icon: AppIcons.announcement, title: '暂无公告')
                // Nothing served and nothing kept: not known to be empty.
                : AppError(
                    message: '公告加载失败',
                    onRetry: ref.read(operationsProvider.notifier).refresh,
                  );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: pageInsets(context),
                children: [
                  items.isEmpty
                      ? const AppLoading.list(itemCount: 3)
                      : AnnouncementList(items: items),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Opens one announcement: a bottom sheet on compact windows, a dialog on
/// wide ones. Opening it counts as read.
Future<void> showAnnouncement(
  BuildContext context,
  WidgetRef ref,
  AppOperation item,
) async {
  final controller = ref.read(operationsProvider.notifier);
  controller.report('announcement', item.id, 'impression');
  unawaited(controller.markRead(item.id).catchError((Object _) {}));
  final action = item.action;
  List<Widget> actions(BuildContext shown, {bool fill = false}) {
    final open = action == null
        ? null
        : AppButton(
            primary: true,
            onPressed: () {
              controller.report('announcement', item.id, 'click');
              Navigator.pop(shown);
              openOperation(context, ref, action);
            },
            child: Text(item.buttonLabel),
          );
    return [
      AppButton(onPressed: () => Navigator.pop(shown), child: const Text('关闭')),
      if (open != null) fill ? Expanded(child: open) : open,
    ];
  }

  if (MediaQuery.sizeOf(context).width >= AppTokens.expanded) {
    await showAppDialog<void>(
      context,
      builder: (dialog) => AppDialog(
        maxWidth: 520,
        content: _AnnouncementBody(item: item),
        actions: actions(dialog),
      ),
    );
    return;
  }
  await showAppSheet<void>(
    context,
    detents: const [.55, .92],
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: _AnnouncementBody(item: item),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Row(spacing: 12, children: actions(sheet, fill: true)),
        ),
      ],
    ),
  );
}

/// Picture, title, date and the selectable words.
class _AnnouncementBody extends StatelessWidget {
  const _AnnouncementBody({required this.item});
  final AppOperation item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = item.image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (image != null)
          AppShape.clip(
            AppTokens.artworkRadius,
            MediaCover(
              image: image.url,
              aspectRatio: image.aspectRatio.clamp(.75, 2.4),
            ),
          ),
        Text(
          item.title,
          style: theme.textTheme.titleLarge?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        Text(
          _date(item.startsAt),
          style: theme.textTheme.bodySmall?.copyWith(
            fontFeatures: AppTheme.tabular,
          ),
        ),
        if (item.body.isNotEmpty)
          SelectableText(
            item.body,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
      ],
    );
  }
}
