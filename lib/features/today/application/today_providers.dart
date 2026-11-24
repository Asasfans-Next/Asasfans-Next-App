import '../../music/application/music_providers.dart';
import '../../../core/network/api_failure.dart';
import '../../rules/application/feed_visibility.dart';
import '../../rules/application/rules_providers.dart';
import '../../../core/domain/content_identity.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/local_date_provider.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../calendar/domain/calendar_agenda.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../content/application/community_video_pager.dart';
import '../../content/application/content_providers.dart';
import '../../content/domain/community_video_repository.dart';
import '../../content/domain/fanart_repository.dart';
import '../../preferences/application/preferences_controller.dart';
import '../../preferences/domain/app_preferences.dart';

final todayScheduleProvider = FutureProvider.autoDispose<CalendarSnapshot>((
  ref,
) {
  final day = ref.watch(localDateProvider);
  return ref.watch(
    monthEventsProvider(DateTime.utc(day.year, day.month)).future,
  );
});

/// Today's week, Monday to Sunday, for the strip of days above the
/// schedule: the month holding today, and the neighbouring one too when the
/// week runs across a month's edge. Each event appears once, whichever
/// month carried it.
final todayWeekProvider = FutureProvider.autoDispose<List<CalendarEvent>>((
  ref,
) async {
  final day = ref.watch(localDateProvider);
  final monday = CalendarAgenda.weekStart(day);
  final sunday = monday.add(const Duration(days: 6));
  final months = {
    DateTime.utc(monday.year, monday.month),
    DateTime.utc(sunday.year, sunday.month),
  };
  final snapshots = await Future.wait([
    for (final month in months) ref.watch(monthEventsProvider(month).future),
  ]);
  final seen = <String>{};
  return List.unmodifiable([
    for (final snapshot in snapshots)
      for (final event in snapshot.events)
        if (seen.add(event.identity)) event,
  ]);
});

/// A random handful of works: a fresh draw on each load, pull to refresh
/// and 换一批, not tied to the day. One request brings up to ten from each
/// source; a second is made only when the rules leave too few for two rows.
final todayFanartProvider = FutureProvider.autoDispose<List<FanartItem>>((
  ref,
) async {
  final cancellation = RequestCancellation();
  ref.onDispose(cancellation.cancel);
  final repository = ref.watch(fanartRepositoryProvider);
  final rules = ref.read(rulesControllerProvider.notifier);
  final items = <FanartItem>[];
  final seen = <ContentIdentity>{};
  for (var draw = 0; draw < 2; draw++) {
    final batch = await repository.sample(
      query: const FanartQuery(limit: todayFanartCount),
      cancellation: cancellation,
    );
    if (cancellation.isCancelled) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    items.addAll(batch.where((item) => seen.add(item.identity)));
    if (batch.isEmpty) break;
    final policy = await rules.ready();
    if (cancellation.isCancelled) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    if (projectFeed(items, RuleSubjects.fanart, policy).items.length >=
        todayFanartCount) {
      break;
    }
  }
  return List.unmodifiable(items);
});

/// The most works Today shows: two rows of at most five.
const todayFanartCount = 10;

final todayClipsProvider = FutureProvider.autoDispose<List<CommunityVideo>>((
  ref,
) async {
  ref.watch(localDateProvider);
  final cancellation = RequestCancellation();
  ref.onDispose(cancellation.cancel);
  final pager = CommunityVideoPager(
    ref.watch(communityVideoRepositoryProvider),
    query: const CommunityVideoQuery(),
    anyTags: CommunityChannel.clips.tags,
    now: ref.read(currentTimeProvider)(),
    pageSize: 6,
  );
  final rules = ref.read(rulesControllerProvider.notifier);
  final items = <CommunityVideo>[];
  for (var scan = 0; scan < 3; scan++) {
    final page = await pager.next(cancellation: cancellation);
    if (cancellation.isCancelled) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    items.addAll(page.videos);
    if (!page.hasMore) break;
    final policy = await rules.ready();
    if (cancellation.isCancelled) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    if (projectFeed(items, RuleSubjects.video, policy).items.length >= 6) break;
  }
  return List.unmodifiable(items);
});

/// Error from the latest Today calendar refresh when the displayed snapshot
/// stayed intact (either because force-refresh threw before invalidation, or
/// because the calendar repository fell back to stale cached data).
final todayScheduleRefreshErrorProvider = StateProvider.autoDispose<Object?>((
  ref,
) {
  ref.watch(localDateProvider);
  return null;
});

/// Error from the latest Today music refresh when the catalogue repository
/// fell back to its cached copy with a warning instead of throwing.
final todayMusicRefreshErrorProvider = StateProvider.autoDispose<Object?>(
  (ref) => null,
);

Future<void> _refreshTodayCalendar(
  Ref ref,
  DateTime month, {
  required bool force,
  required bool Function() isDisposed,
}) async {
  if (!isDisposed()) {
    ref.read(todayScheduleRefreshErrorProvider.notifier).state = null;
  }
  if (force) {
    try {
      await ref.read(refreshCalendarProvider)(month);
    } catch (error) {
      if (!isDisposed()) {
        ref.read(todayScheduleRefreshErrorProvider.notifier).state = error;
      }
      return;
    }
    try {
      final snapshot = await ref.read(monthEventsProvider(month).future);
      if (!isDisposed() && snapshot.isStale) {
        ref.read(todayScheduleRefreshErrorProvider.notifier).state =
            const ApiFailure(ApiFailureKind.offline);
      }
    } catch (error) {
      if (!isDisposed()) {
        ref.read(todayScheduleRefreshErrorProvider.notifier).state = error;
      }
    }
    return;
  }
  ref.invalidate(monthEventsProvider(month));
  try {
    final snapshot = await ref.read(monthEventsProvider(month).future);
    if (!isDisposed() && snapshot.isStale) {
      ref.read(todayScheduleRefreshErrorProvider.notifier).state =
          const ApiFailure(ApiFailureKind.offline);
    }
  } catch (_) {
    // The owning AsyncValue keeps its previous snapshot and error.
  }
}

Future<void> _refreshTodayMusic(
  Ref ref, {
  required bool Function() isDisposed,
}) async {
  if (!isDisposed()) {
    ref.read(todayMusicRefreshErrorProvider.notifier).state = null;
  }
  try {
    final catalog = await ref.refresh(musicCatalogProvider.future);
    if (!isDisposed() && catalog.warning != null) {
      ref.read(todayMusicRefreshErrorProvider.notifier).state =
          const ApiFailure(ApiFailureKind.offline);
    }
  } catch (_) {
    // The owning AsyncValue keeps its previous catalogue and error.
  }
}

/// Each module owns its error state. A failed source must not prevent refresh
/// of the other modules or surface several page-level snackbars at once.
final refreshTodayProvider = Provider<Future<void> Function(bool)>((ref) {
  var disposed = false;
  ref.onDispose(() => disposed = true);
  bool isDisposed() => disposed;
  return (forceCalendar) async {
    final preferences = ref.read(preferencesControllerProvider);
    if (preferences.loading && !preferences.ready) return;
    final settings = preferences.values;
    final day = ref.read(localDateProvider);
    final month = DateTime.utc(day.year, day.month);

    await Future.wait([
      if (settings.shows(HomeSection.fanart))
        _settle(ref.refresh(todayFanartProvider.future)),
      if (settings.shows(HomeSection.clips))
        _settle(ref.refresh(todayClipsProvider.future)),
      if (settings.shows(HomeSection.history))
        _settle(ref.refresh(onThisDayProvider.future)),
      if (settings.shows(HomeSection.calendar))
        _settle(
          _refreshTodayCalendar(
            ref,
            month,
            force: forceCalendar,
            isDisposed: isDisposed,
          ),
        ),
      // The song list is large and changes about weekly: only a pull or
      // the refresh button asks for it again, not a return to the app.
      if (forceCalendar && settings.shows(HomeSection.music))
        _settle(_refreshTodayMusic(ref, isDisposed: isDisposed)),
    ]);
  };
});

/// Retries only the visible Today modules that currently hold a stale refresh
/// error, leaving already-fresh modules untouched.
final retryFailedTodayProvider = Provider<Future<void> Function()>((ref) {
  var disposed = false;
  ref.onDispose(() => disposed = true);
  bool isDisposed() => disposed;
  return () async {
    final preferences = ref.read(preferencesControllerProvider);
    if (preferences.loading && !preferences.ready) return;
    final settings = preferences.values;
    final day = ref.read(localDateProvider);
    final month = DateTime.utc(day.year, day.month);

    final retryFanart =
        settings.shows(HomeSection.fanart) &&
        ref.read(todayFanartProvider).hasError;
    final retryClips =
        settings.shows(HomeSection.clips) &&
        ref.read(todayClipsProvider).hasError;
    final retryHistory =
        settings.shows(HomeSection.history) &&
        ref.read(onThisDayProvider).hasError;
    final retryCalendar =
        settings.shows(HomeSection.calendar) &&
        (ref.read(todayScheduleProvider).hasError ||
            ref.read(todayScheduleRefreshErrorProvider) != null);
    final retryMusic =
        settings.shows(HomeSection.music) &&
        (ref.read(musicCatalogProvider).hasError ||
            ref.read(todayMusicRefreshErrorProvider) != null);

    await Future.wait([
      if (retryFanart) _settle(ref.refresh(todayFanartProvider.future)),
      if (retryClips) _settle(ref.refresh(todayClipsProvider.future)),
      if (retryHistory) _settle(ref.refresh(onThisDayProvider.future)),
      if (retryCalendar)
        _settle(
          _refreshTodayCalendar(
            ref,
            month,
            force: true,
            isDisposed: isDisposed,
          ),
        ),
      if (retryMusic) _settle(_refreshTodayMusic(ref, isDisposed: isDisposed)),
    ]);
  };
});

Future<void> _settle<T>(Future<T> request) async {
  try {
    await request;
  } catch (_) {
    /* The owning AsyncValue keeps the error. */
  }
}
