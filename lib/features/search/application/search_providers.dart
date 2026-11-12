import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/storage/storage_providers.dart';
import '../../calendar/application/calendar_follow_selection.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../content/application/content_providers.dart';
import '../../content/domain/dynamic_repository.dart';
import '../../content/domain/fanart_repository.dart';
import '../../music/application/music_providers.dart';
import '../../music/domain/music_track.dart';
import '../../novels/application/novel_providers.dart';
import '../../novels/domain/novel_repository.dart';
import '../data/search_history_store.dart';

/// One first page per source for a keyword. Each keeps its own loading and
/// error state, so a source that fails leaves the others' results shown.
final searchFanartProvider = FutureProvider.autoDispose
    .family<FanartPage, String>((ref, keyword) {
      final cancellation = RequestCancellation();
      ref.onDispose(cancellation.cancel);
      return ref
          .watch(fanartRepositoryProvider)
          .page(
            query: FanartQuery(keyword: keyword, limit: 12),
            cancellation: cancellation,
          );
    });

final searchDynamicsProvider = FutureProvider.autoDispose
    .family<DynamicPage, String>((ref, keyword) {
      final cancellation = RequestCancellation();
      ref.onDispose(cancellation.cancel);
      return ref
          .watch(dynamicRepositoryProvider)
          .search(
            query: DynamicQuery(keyword: keyword, limit: 6),
            cancellation: cancellation,
          );
    });

final searchNovelsProvider = FutureProvider.autoDispose
    .family<NovelPage, String>((ref, keyword) {
      final cancellation = RequestCancellation();
      ref.onDispose(cancellation.cancel);
      return ref
          .watch(novelRepositoryProvider)
          .search(
            query: NovelQuery(keyword: keyword, limit: 6),
            cancellation: cancellation,
          );
    });

/// Songs whose title holds the keyword, from the catalogue already on the
/// device, newest day first; songs of members who have left only once 更多成员
/// is open.
final searchSongsProvider = Provider.autoDispose
    .family<AsyncValue<List<MusicTrack>>, String>((ref, keyword) {
      final more = ref.watch(musicMoreMembersProvider);
      final needle = keyword.toLowerCase();
      return ref
          .watch(musicCatalogProvider)
          .whenData(
            (catalog) => [
              for (final session in musicSessions(
                catalog.tracks.where(
                  (track) =>
                      (more || !track.hasMoreMembers) &&
                      track.title.toLowerCase().contains(needle),
                ),
              ))
                ...session.tracks,
            ],
          );
    });

/// Calendar events kept on the device whose title holds the keyword,
/// latest first; at most [searchEventLimit].
final searchEventsProvider = FutureProvider.autoDispose
    .family<List<CalendarEvent>, String>(
      (ref, keyword) => ref
          .watch(calendarEventStoreProvider)
          .searchEvents(
            ref.watch(appEnvironmentProvider).calendarUrl,
            keyword,
            limit: searchEventLimit,
          ),
    );
const searchEventLimit = 50;

/// What was searched on this device, newest first.
final recentSearchesProvider =
    StateNotifierProvider<RecentSearches, List<String>>(
      (ref) =>
          RecentSearches(SearchHistoryStore(ref.watch(localDatabaseProvider))),
    );

class RecentSearches extends StateNotifier<List<String>> {
  RecentSearches(this._store) : super(const []) {
    _loaded = _load();
  }
  final SearchHistoryStore _store;
  static const limit = 8;
  late final Future<void> _loaded;

  Future<void> _load() async {
    try {
      final values = await _store.read();
      if (mounted) state = values.take(limit).toList();
    } on Object {
      // Unreadable history starts again from nothing.
    }
  }

  /// Shown once it is saved, after what earlier runs kept.
  Future<void> add(String keyword) async {
    await _loaded;
    final next = [
      keyword,
      ...state.where((item) => item != keyword),
    ].take(limit).toList();
    await _store.write(next);
    if (mounted) state = next;
  }

  Future<void> clear() async {
    await _loaded;
    await _store.write(const []);
    if (mounted) state = const [];
  }
}
