import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../content/presentation/content_images.dart';
import '../../calendar/application/calendar_follow_selection.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../calendar/application/calendar_reminders.dart';
import '../../calendar/domain/event_classifier.dart';
import '../../calendar/domain/calendar_agenda.dart';
import '../../calendar/presentation/calendar_event_widgets.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';
import 'calendar_follow_button.dart';
import 'library_common.dart';
import 'library_paged_list.dart';

class CalendarFollowsPage extends ConsumerStatefulWidget {
  const CalendarFollowsPage({super.key});
  @override
  ConsumerState<CalendarFollowsPage> createState() =>
      _CalendarFollowsPageState();
}

class _CalendarFollowsPageState extends ConsumerState<CalendarFollowsPage> {
  static const _starBarLength = 32.0;
  static final _starBarWidth = MemberBar.widthFor(4, _starBarLength);

  /// Past the members' bar, where a starred entry's words start.
  static final _starTextStart = 16 + _starBarWidth + AppTokens.rowLeadingGap;

  bool _refreshing = false;
  final _changingMembers = <String>{};

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    final day = ref.read(localDateProvider);
    try {
      await ref.read(refreshCalendarProvider)(
        DateTime.utc(day.year, day.month),
      );
    } catch (_) {
      if (mounted) {
        showAppToast(context, '日历刷新失败');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _member(String member, bool followed) async {
    setState(() => _changingMembers.add(member));
    try {
      final saved = await libraryAction(
        context,
        () => setCalendarMemberFollow(ref, member, followed),
      );
      if (saved && followed && mounted) {
        final reminders = ref.read(calendarReminderControllerProvider);
        if (reminders.preferences.enabled && !reminders.permission) {
          await ref
              .read(calendarReminderControllerProvider.notifier)
              .requestPermission();
        }
      }
    } finally {
      if (mounted) setState(() => _changingMembers.remove(member));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final follows = ref.watch(calendarFollowSelectionProvider);
    final upcoming = ref.watch(followedUpcomingProvider);
    final now = ref.watch(currentTimeProvider)();
    final today = ref.watch(localDateProvider);
    Widget heading(String text, {double top = 0}) => Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(text, style: theme.textTheme.titleLarge),
      ),
    );
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('关注日程'),
        actions: [
          AppButton.icon(
            tooltip: '刷新当前日历',
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const AppLoading.inline(size: 20)
                : const Icon(AppIcons.refresh),
          ),
        ],
      ),
      body: LibraryBody(
        child: LibraryPagedList<CalendarFollow>(
          state: ref.watch(calendarFollowsProvider),
          pager: ref.read(calendarFollowsProvider.notifier),
          empty: '还没有星标场次',
          dividerIndent: _starTextStart,
          header: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading('成员关注'),
                AppSection(
                  children: [
                    if (follows.hasError)
                      AppError(
                        compact: true,
                        message: libraryError(follows.error!),
                        onRetry: () =>
                            ref.invalidate(calendarFollowSelectionProvider),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(AppTokens.cardPadding),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final member
                                in EventClassifier.memberAliases.keys)
                              MemberChoiceButton(
                                label: member,
                                members: [member],
                                selected:
                                    follows.valueOrNull?.members.contains(
                                      member,
                                    ) ??
                                    false,
                                onPressed:
                                    follows.hasValue &&
                                        !_changingMembers.contains(member)
                                    ? () => _member(
                                        member,
                                        !follows.requireValue.members.contains(
                                          member,
                                        ),
                                      )
                                    : null,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                // What all of it adds up to: the members' events and the
                // starred ones, as the calendar draws them.
                heading('接下来 30 天', top: 24),
                if (upcoming.hasValue && upcoming.hasError)
                  FeedStaleNotice(
                    failure: null,
                    onRetry: () => ref.invalidate(followedUpcomingProvider),
                  ),
                switch (upcoming) {
                  AsyncValue(valueOrNull: final value?) when value.isEmpty =>
                    const AppSection(
                      children: [
                        AppEmpty(
                          compact: true,
                          icon: AppIcons.calendarFollows,
                          title: '关注的成员和星标场次接下来没有安排',
                        ),
                      ],
                    ),
                  AsyncValue(valueOrNull: final value?) => CalendarAgendaCard(
                    rows: [
                      for (final event in value)
                        CalendarAgendaRow(
                          event: event,
                          showDay: true,
                          today: today,
                          now: now,
                        ),
                    ],
                  ),
                  AsyncValue(hasError: true) => AppSection(
                    children: [
                      AppError(
                        compact: true,
                        message: '日历暂时读取失败',
                        onRetry: () => ref.invalidate(followedUpcomingProvider),
                      ),
                    ],
                  ),
                  _ => const AppLoading.list(itemCount: 3),
                },
                heading('全部星标', top: 24),
              ],
            ),
          ),
          itemBuilder: (context, entry) {
            final event = entry.event;
            return AppRow(
              // The stars end where those of the agenda above do.
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              leadingWidth: _starBarWidth,
              leading: MemberBar(
                members: event.isCancelled
                    ? const []
                    : calendarEventCast(event),
                fallback: event.isCancelled
                    ? colors.outlineVariant
                    : calendarEventColor(event),
                thickness: 4,
                length: _starBarLength,
              ),
              title: Text(
                event.title.isEmpty ? '未命名安排' : event.title,
                style: TextStyle(
                  decoration: event.isCancelled
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              subtitle: Text.rich(
                TextSpan(
                  text: CalendarAgenda.range(event),
                  children: [
                    if (event.isCancelled)
                      TextSpan(
                        text: '\n已取消',
                        style: TextStyle(color: colors.error),
                      ),
                  ],
                ),
                style: const TextStyle(fontFeatures: AppTheme.tabular),
              ),
              onTap: () =>
                  showCalendarEvent(context, event, source: entry.key.source),
              trailing: CalendarFollowButton(
                event: event,
                source: entry.key.source,
                iconOnly: true,
              ),
            );
          },
        ),
      ),
    );
  }
}
