import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/application/content_providers.dart';
import '../../content/domain/dynamic_repository.dart';
import '../../content/domain/fanart_repository.dart';
import '../../music/application/music_providers.dart';
import '../../music/domain/music_track.dart';
import '../../novels/application/novel_providers.dart';
import '../../novels/domain/novel_repository.dart';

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

/// What was searched in this run, newest first.
final recentSearchesProvider = StateProvider<List<String>>((ref) => const []);
