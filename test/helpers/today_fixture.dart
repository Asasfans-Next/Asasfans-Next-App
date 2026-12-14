import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:asasfans_next/features/music/data/asfm_api.dart';
import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asasfans_next/core/time/local_date_provider.dart';
import 'package:asasfans_next/features/calendar/domain/calendar_event.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/content/domain/community_video_repository.dart';
import 'package:asasfans_next/features/content/domain/fanart_repository.dart';
import 'package:asasfans_next/features/today/application/today_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'preferences_fixture.dart';
import 'library_fixture.dart';
import 'package:asasfans_next/features/preferences/application/preferences_controller.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';

/// Shell/layout tests must never resolve the production sources by accident.
/// Repository behavior is covered separately; these are stable display inputs.
List<Override> offlineTodayOverrides({
  List<CalendarEvent> events = const [],
  List<FanartItem> fanart = const [],
  List<CommunityVideo> clips = const [],
  PreferencesRepository? preferences,
}) => [
  ...offlineLibrary(),
  if (preferences == null)
    offlinePreferences()
  else
    preferencesRepositoryProvider.overrideWithValue(preferences),
  currentTimeProvider.overrideWithValue(
    () => DateTime(2026, 9, 21, 12).toUtc(),
  ),
  todayScheduleProvider.overrideWith(
    (ref) async => CalendarSnapshot(
      events: events,
      fetchedAt: DateTime(2026, 9, 21, 12).toUtc(),
    ),
  ),
  todayFanartProvider.overrideWith((ref) async => fanart),
  todayClipsProvider.overrideWith((ref) async => clips),
  onThisDayProvider.overrideWith((ref) async => const []),
  asfmApiProvider.overrideWithValue(FixtureRadio()),
];

class FixturePerformance extends Fake implements FmPerformance {
  FixturePerformance(this.track);
  @override
  final MusicTrack track;
}

FmSession fixtureSession(String id, List<MusicTrack> tracks) => FmSession(
  id: id,
  date: tracks.first.date!,
  title: '场次 $id',
  host: null,
  members: {for (final track in tracks) ...track.members}.toList(),
  replayUrl: null,
  replayCover: null,
  frame: null,
  replayDuration: null,
  eventTag: '',
  songCount: tracks.length,
  performances: tracks.map(FixturePerformance.new).toList(),
);

class FixtureRadio extends AsfmApi {
  FixtureRadio({this.load, this.history = const []}) : super(Dio());
  final Future<List<FmSession>> Function()? load;
  final List<MusicTrack> history;
  final dates = <String>[];
  List<FmSession> _sessions = [];

  @override
  Future<FmPage<FmSession>> sessions(
    MusicSessionQuery query, {
    String? cursor,
    int limit = 30,
  }) async {
    dates.add(query.q);
    _sessions = await load?.call() ?? [];
    return FmPage(_sessions.take(limit).toList(), _sessions.length, null);
  }

  @override
  Future<FmSession> session(String idOrDate) async =>
      _sessions.firstWhere((s) => s.id == idOrDate);

  /// Offline: the songs of the sessions already served, nothing else.
  @override
  Future<FmLookup> lookup(Iterable<String> ids) async {
    final known = {
      for (final session in _sessions)
        for (final song in session.performances) song.id: song,
    };
    return FmLookup({for (final id in ids) id: ?known[id]}, const {});
  }

  @override
  Future<FmOnThisDay> onThisDay(String monthDay, {int limit = 12}) async =>
      FmOnThisDay(
        monthDay,
        history.length,
        history.map(FixturePerformance.new).toList(),
      );
}
