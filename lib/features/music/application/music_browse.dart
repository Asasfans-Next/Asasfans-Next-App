import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_lyric_versions.dart';
import 'music_providers.dart';

/// The radio page's sections, in the order its segments show them. The
/// route's `tab` query names one; none is the 电台 section.
enum MusicSection {
  radio('电台'),
  songs('曲库'),
  sessions('场次'),
  works('作品'),
  playlists('歌单'),
  review('回顾');

  const MusicSection(this.label);
  final String label;

  static MusicSection fromName(String? name) =>
      values.where((section) => section.name == name).firstOrNull ?? radio;
}

const MusicSessionQuery musicSessionQuery = (
  q: '',
  members: '',
  year: null,
  songsOnly: true,
  sort: 'newest',
);

const MusicWorkQuery musicWorkQuery = (
  q: '',
  members: '',
  language: null,
  genre: null,
  originalOnly: false,
  studioOnly: false,
  sort: 'count',
);

/// What each section is set to, kept for the run: a section left and opened
/// again shows its search and filters as they were. A jump from another
/// section replaces the whole query.
final musicSongQueryProvider = StateProvider<MusicSongQuery>(
  (ref) => musicSongQuery,
);
final musicSessionQueryProvider = StateProvider<MusicSessionQuery>(
  (ref) => musicSessionQuery,
);
final musicWorkQueryProvider = StateProvider<MusicWorkQuery>(
  (ref) => musicWorkQuery,
);

/// The category the 歌单 section shows, null for every category.
final musicPlaylistCategoryProvider = StateProvider<String?>((ref) => null);

/// The words the 歌单 section is searched by; a new category clears them.
final musicPlaylistSearchProvider = StateProvider<String>((ref) {
  ref.watch(musicPlaylistCategoryProvider);
  return '';
});

/// The radio's catalogue, read through the music client (app User-Agent).
final asfmApiProvider = Provider<AsfmApi>(
  (ref) => AsfmApi(ref.watch(musicDioProvider)),
);

/// One list the radio serves a page at a time. The first page loads when it
/// is made; [loadMore] adds the next. A failure is kept in [failure] and the
/// items already read stay.
class MusicPagedList<T> extends ChangeNotifier {
  MusicPagedList(this._fetch) {
    _load();
  }

  final Future<FmPage<T>> Function(String? cursor) _fetch;
  var _items = <T>[];
  final sessions = <String, FmSession>{};
  var _total = 0;
  String? _cursor;
  var _started = false;
  var _loading = false;
  var _disposed = false;
  ApiFailure? _failure;

  List<T> get items => _items;

  /// How many match in all, as the radio counts them.
  int get total => _total;
  bool get loading => _loading;
  ApiFailure? get failure => _failure;

  /// Nothing more to read.
  bool get done => _started && _cursor == null && _failure == null;

  /// Reads the next page unless one is on its way or the list is done.
  Future<void> loadMore() =>
      _started && _cursor == null ? Future.value() : _load();

  /// Tries again after a failure, from where it stopped.
  Future<void> retry() => _load();

  /// The first [count] items, reading on as needed; fewer when the list
  /// ends or a page fails.
  Future<List<T>> take(int count) async {
    while (_items.length < count && !done && !_disposed) {
      await _load();
      if (_failure != null) break;
    }
    return _items.take(count).toList();
  }

  Future<void>? _pending;

  Future<void> _load() => _pending ??= () async {
    _loading = true;
    _failure = null;
    _notify();
    try {
      final page = await _fetch(_cursor);
      if (_disposed) return;
      _items = [..._items, ...page.items];
      sessions.addAll(page.sessions);
      _total = page.total;
      _cursor = page.nextCursor;
      _started = true;
    } on ApiFailure catch (failure) {
      _failure = failure;
    } on Object {
      _failure = const ApiFailure(ApiFailureKind.invalidResponse);
    } finally {
      _loading = false;
      _pending = null;
      _notify();
    }
  }();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Performances matching a query, as tracks.
final musicSongListProvider = ChangeNotifierProvider.autoDispose
    .family<MusicPagedList<MusicTrack>, MusicSongQuery>((ref, query) {
      final api = ref.watch(asfmApiProvider);
      return MusicPagedList((cursor) async {
        final page = await api.songs(query, cursor: cursor, limit: 50);
        return FmPage(
          [for (final item in page.items) item.track],
          page.total,
          page.nextCursor,
          sessions: page.sessions,
        );
      });
    });

final musicWorkListProvider = ChangeNotifierProvider.autoDispose
    .family<MusicPagedList<FmWork>, MusicWorkQuery>((ref, query) {
      final api = ref.watch(asfmApiProvider);
      return MusicPagedList(
        (cursor) => api.works(query, cursor: cursor, limit: 36),
      );
    });

final musicSessionListProvider = ChangeNotifierProvider.autoDispose
    .family<MusicPagedList<FmSession>, MusicSessionQuery>((ref, query) {
      final api = ref.watch(asfmApiProvider);
      return MusicPagedList(
        (cursor) => api.sessions(query, cursor: cursor, limit: 18),
      );
    });

final musicFacetsProvider = FutureProvider.autoDispose
    .family<FmFacets, MusicSongQuery>(
      (ref, query) => ref.watch(asfmApiProvider).facets(query),
    );

final musicPicksProvider = FutureProvider.autoDispose
    .family<FmPicks, ({String? mood, String? genre, int batch})>(
      (ref, query) => ref
          .watch(asfmApiProvider)
          .picks(mood: query.mood, genre: query.genre, batch: query.batch),
    );

final musicStatsProvider = FutureProvider.autoDispose.family<FmStats, int?>(
  (ref, year) => ref.watch(asfmApiProvider).stats(year: year),
);

final musicWorkProvider = FutureProvider.autoDispose.family<FmWork, String>(
  (ref, id) => ref.watch(asfmApiProvider).work(id),
);

/// A session by id or `YYYY-MM-DD`.
final musicSessionProvider = FutureProvider.autoDispose
    .family<FmSession, String>(
      (ref, idOrDate) => ref.watch(asfmApiProvider).session(idOrDate),
    );

/// The newest session with songs, in full; null when there is none.
final musicLatestSessionProvider = FutureProvider<FmSession?>((ref) async {
  final api = ref.watch(asfmApiProvider);
  final page = await api.sessions((
    q: '',
    members: '',
    year: null,
    songsOnly: true,
    sort: 'newest',
  ), limit: 1);
  final latest = page.items.firstOrNull;
  return latest == null ? null : api.session(latest.id);
});

/// Every session on Beijing calendar day [date] (`YYYY-MM-DD`), in full.
final musicDaySessionsProvider = FutureProvider.autoDispose
    .family<List<FmSession>, String>((ref, date) async {
      final api = ref.watch(asfmApiProvider);
      final page = await api.sessions((
        q: date,
        members: '',
        year: null,
        songsOnly: true,
        sort: 'newest',
      ));
      return Future.wait([
        for (final session in page.items)
          if (session.date.toIso8601String().startsWith(date))
            api.session(session.id),
      ]);
    });

/// Songs sung on month-day [monthDay] (`MM-DD`) in any year.
final musicOnThisDayProvider = FutureProvider.autoDispose
    .family<FmOnThisDay, String>(
      (ref, monthDay) =>
          ref.watch(asfmApiProvider).onThisDay(monthDay, limit: 20),
    );

final musicMembersProvider = FutureProvider<List<FmMember>>(
  (ref) => ref.watch(asfmApiProvider).members(),
);

final musicMemberProvider = FutureProvider.autoDispose.family<FmMember, String>(
  (ref, name) => ref.watch(asfmApiProvider).member(name),
);

/// The playlists the radio curates.
final musicCatalogPlaylistsProvider = FutureProvider<List<FmCatalogPlaylist>>(
  (ref) => ref.watch(asfmApiProvider).playlists(),
);

final musicCatalogPlaylistProvider = FutureProvider.autoDispose
    .family<FmCatalogPlaylist, String>(
      (ref, id) => ref.watch(asfmApiProvider).playlist(id),
    );

/// Lyrics of the song now playing, timed to the audio being played; null
/// when there are none.
final musicLyricsProvider = FutureProvider.autoDispose<MusicLyrics?>((
  ref,
) async {
  final playing = ref.watch(
    musicAudioHandlerProvider.select(
      (handler) =>
          (handler.current?.id, handler.lyricsTiming, handler.replayParts),
    ),
  );
  final (id, timing, parts) = playing;
  if (id == null) return null;
  final lyrics = await ref
      .watch(asfmApiProvider)
      .lyrics(id, source: timing?.source);
  final text = lyrics.text;
  if (text == null || text.trim().isEmpty) return null;
  final source = timing?.source;
  final offset = lyrics.offsets[source];
  final synced =
      lyrics.live &&
      (lyrics.audioSource == 'any' ||
          (source != null && (lyrics.audioSource == source || offset != null)));
  if (!synced) {
    return MusicLyrics([
      for (final line in parseLyrics(text).lines)
        MusicLyricLine(null, line.text),
    ]);
  }
  // A replay crossing video parts maps each line into the part it falls in.
  if (parts != null) {
    final lines = parseLyrics(text, wordTimings: lyrics.wordTimings).lines;
    final timed = [
      for (final line in lines)
        if (lyricPlaybackTime(line.at, parts, lyrics) case final at?)
          MusicLyricLine(at, line.text, line.words),
    ]..sort((a, b) => a.at!.compareTo(b.at!));
    return timed.isNotEmpty
        ? MusicLyrics(timed)
        : MusicLyrics([
            for (final line in lines) MusicLyricLine(null, line.text),
          ]);
  }
  final shift = Duration(
    microseconds: ((offset ?? 0) * Duration.microsecondsPerSecond).round(),
  );
  return parseLyrics(
    text,
    shift: shift - (timing?.start ?? Duration.zero),
    wordTimings: lyrics.wordTimings,
  );
});

/// Looks saved songs up in the radio's catalogue, gathering the ids asked
/// for while one frame builds into one request.
class MusicLookup {
  MusicLookup(this._api);
  final AsfmApi _api;
  final _waiting = <String, Completer<(FmPerformance?, FmRemoval?)>>{};
  var _scheduled = false;

  /// The current record for [id], null when it was removed or is unknown.
  Future<FmPerformance?> current(String id) async => (await lookup(id)).$1;

  Future<(FmPerformance?, FmRemoval?)> lookup(String id) {
    if (_api.seen(id) case final seen?) return Future.value((seen, null));
    final waiting = _waiting.putIfAbsent(id, Completer.new);
    // A frame builds without yielding, so a microtask runs once it is done.
    if (!_scheduled) {
      _scheduled = true;
      scheduleMicrotask(_send);
    }
    return waiting.future;
  }

  Future<void> _send() async {
    _scheduled = false;
    final batch = Map.of(_waiting);
    _waiting.clear();
    final ids = batch.keys.toList();
    for (var start = 0; start < ids.length; start += 500) {
      final chunk = ids.sublist(start, math.min(start + 500, ids.length));
      try {
        final found = await _api.lookup(chunk);
        for (final id in chunk) {
          batch[id]!.complete((found.performances[id], found.removed[id]));
        }
      } on Object catch (error, stack) {
        for (final id in chunk) {
          batch[id]!.completeError(error, stack);
        }
      }
    }
  }
}

final musicLookupProvider = Provider<MusicLookup>(
  (ref) => MusicLookup(ref.watch(asfmApiProvider)),
);

/// The radio's current record for saved song [id]: its cover, sources and
/// where it was sung. Null when the radio removed it.
final musicCurrentProvider = FutureProvider.autoDispose
    .family<FmPerformance?, String>(
      (ref, id) => ref.watch(musicLookupProvider).current(id),
    );
