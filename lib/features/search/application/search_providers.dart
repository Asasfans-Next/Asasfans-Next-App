import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/storage/storage_providers.dart';
import '../../calendar/application/calendar_follow_selection.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../../core/domain/content_identity.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/library_models.dart';
import '../../content/application/content_providers.dart';
import '../../content/domain/dynamic_repository.dart';
import '../../content/domain/fanart_repository.dart';
import '../../music/application/music_browse.dart';
import '../../music/application/music_providers.dart';
import '../../music/data/asfm_api.dart';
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

final searchSongsProvider = FutureProvider.autoDispose
    .family<FmPage<MusicTrack>, String>((ref, keyword) async {
      final term = musicSearchTerm(keyword);
      if (term == null) return const FmPage<MusicTrack>([], 0, null);
      final api = ref.watch(asfmApiProvider);
      final page = await api.songs((
        q: term,
        scope: musicSongQuery.scope,
        allMembers: musicSongQuery.allMembers,
        mood: musicSongQuery.mood,
        singing: musicSongQuery.singing,
        source: musicSongQuery.source,
        playableOnly: musicSongQuery.playableOnly,
        biliOnly: musicSongQuery.biliOnly,
        graduated: ref.watch(musicMoreMembersProvider),
        members: musicSongQuery.members,
        year: musicSongQuery.year,
        sort: musicSongQuery.sort,
        versionType: musicSongQuery.versionType,
        language: musicSongQuery.language,
        genre: musicSongQuery.genre,
        lyricsOnly: musicSongQuery.lyricsOnly,
        studioOnly: musicSongQuery.studioOnly,
      ), limit: 5);
      return FmPage(
        [for (final item in page.items) item.track],
        page.total,
        page.nextCursor,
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

final _libraryChangesProvider = StreamProvider<int>(
  (ref) => ref.watch(libraryRepositoryProvider).changes,
);

/// Kept works whose title, text or author holds the keyword, from every
/// folder of the current collection owner, each once with the folder it was
/// found in, the latest kept first. Read on the device; folders are small.
final searchCollectedProvider = FutureProvider.autoDispose
    .family<List<({LibraryRecord record, String folder})>, String>((
      ref,
      keyword,
    ) async {
      ref.watch(_libraryChangesProvider);
      final repository = ref.watch(libraryRepositoryProvider);
      final needle = keyword.toLowerCase();
      final found =
          <ContentIdentity, ({LibraryRecord record, String folder})>{};
      for (final folder in await repository.folders()) {
        for (final record in await repository.collection(folder.id)) {
          final item = record.item;
          if ([
            item.title,
            item.body,
            item.authorName,
          ].any((text) => text.toLowerCase().contains(needle))) {
            // Kept in several folders: the latest keeping counts.
            final earlier = found[item.identity];
            if (earlier == null || record.at.isAfter(earlier.record.at)) {
              found[item.identity] = (record: record, folder: folder.name);
            }
          }
        }
      }
      return found.values.toList()
        ..sort((a, b) => b.record.at.compareTo(a.record.at));
    });

/// What was searched on this device, newest first.
final recentSearchesProvider =
    StateNotifierProvider<RecentSearches, List<String>>(
      (ref) =>
          RecentSearches(SearchHistoryStore(ref.watch(localDatabaseProvider))),
    );

class RecentSearches extends StateNotifier<List<String>> {
  RecentSearches(this._store) : super(const []) {
    _queue = _load();
  }
  final SearchHistoryStore _store;
  static const limit = 8;

  /// Reads and writes, one after another, so each works from the list the
  /// one before it left.
  late Future<void> _queue;

  Future<void> _load() async {
    try {
      final values = await _store.read();
      if (mounted) state = values.take(limit).toList();
    } on Object {
      // Unreadable history starts again from nothing.
    }
  }

  Future<void> _then(List<String> Function(List<String> state) change) {
    final run = _queue.then((_) async {
      final next = change(state);
      await _store.write(next);
      if (mounted) state = next;
    });
    _queue = run.catchError((Object _) {});
    return run;
  }

  /// Shown once it is saved, after what earlier runs kept.
  Future<void> add(String keyword) => _then(
    (state) => [
      keyword,
      ...state.where((item) => item != keyword),
    ].take(limit).toList(),
  );

  Future<void> remove(String keyword) =>
      _then((state) => [...state.where((item) => item != keyword)]);

  Future<void> clear() => _then((_) => const []);
}
