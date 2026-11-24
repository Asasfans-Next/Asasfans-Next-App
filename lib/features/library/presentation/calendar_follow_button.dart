import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../calendar/application/calendar_reminders.dart';
import '../../calendar/domain/calendar_event.dart';
import '../application/library_providers.dart';
import '../domain/library_models.dart';
import 'library_common.dart';

class CalendarFollowButton extends ConsumerStatefulWidget {
  const CalendarFollowButton({
    required this.event,
    this.source,
    this.iconOnly = false,
    super.key,
  });
  final CalendarEvent event;
  final Uri? source;
  final bool iconOnly;
  @override
  ConsumerState<CalendarFollowButton> createState() =>
      _CalendarFollowButtonState();
}

class _CalendarFollowButtonState extends ConsumerState<CalendarFollowButton> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    if (widget.event.hasEnded(ref.watch(currentTimeProvider)())) {
      return const SizedBox.shrink();
    }
    final key = CalendarFollowKey(
      source: widget.source ?? ref.watch(appEnvironmentProvider).calendarUrl,
      uid: widget.event.uid,
      recurrenceId: widget.event.recurrenceId,
    );
    final provider = isFollowingCalendarProvider(key);
    final state = ref.watch(provider);
    final starred = state.valueOrNull ?? false;
    final label = state.hasError
        ? '重试星标状态'
        : starred
        ? '取消星标'
        : '星标这场';
    final onPressed = _busy || state.isLoading
        ? null
        : state.hasError
        ? () => ref.invalidate(provider)
        : () async {
            final showToast = captureAppToast(context);
            setState(() => _busy = true);
            try {
              final repository = ref.read(libraryRepositoryProvider);
              if (starred) {
                await repository.unfollowCalendar(key);
              } else {
                await repository.followCalendar(key, widget.event);
                // Starred; a sheet closed meanwhile takes this button along.
                if (!mounted) return;
                unawaited(AppHaptics.light(this.context));
                final reminders = ref.read(calendarReminderControllerProvider);
                if (reminders.preferences.enabled && !reminders.permission) {
                  await ref
                      .read(calendarReminderControllerProvider.notifier)
                      .requestPermission();
                }
              }
            } catch (error) {
              showToast(libraryError(error));
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          };
    final icon = Icon(
      state.hasError
          ? AppIcons.refresh
          : starred
          ? AppIcons.followOn
          : AppIcons.follow,
      color: starred ? Theme.of(context).colorScheme.primary : null,
    );
    return widget.iconOnly
        ? AppButton.icon(tooltip: label, onPressed: onPressed, icon: icon)
        : AppButton.withIcon(
            tooltip: label,
            selected: starred,
            tonal: true,
            onPressed: onPressed,
            icon: icon,
            label: Text(
              state.hasError
                  ? '重试'
                  : starred
                  ? '已星标'
                  : '星标这场',
            ),
          );
  }
}
