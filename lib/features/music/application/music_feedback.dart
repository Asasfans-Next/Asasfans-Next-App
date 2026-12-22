import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_audio_handler.dart';
import 'music_browse.dart';

/// What the radio already has of a video. A failed read counts as nothing.
final musicVideoProvider = FutureProvider.autoDispose
    .family<FmVideoMatches, String>(
      (ref, bvid) => ref.watch(asfmApiProvider).byBvid(bvid),
    );

double _seconds(Duration value) => (value.inMilliseconds / 100).round() / 10;

/// What is known of [track] for feedback on it, with how it is playing while
/// it is the song in the player.
Map<String, Object> musicFeedbackContext(
  MusicTrack track,
  MusicAudioHandler handler,
) => {
  'title': track.title,
  if (track.date case final date?)
    'date': date.toIso8601String().substring(0, 10),
  if (track.members.isNotEmpty) 'members': track.singers,
  if (track.duration > Duration.zero) 'catalogSec': _seconds(track.duration),
  if (handler.current?.id == track.id) ...{
    'source': ?handler.sourceKey,
    'positionSec': _seconds(handler.position),
    if (handler.playerDuration case final duration?)
      'durationSec': _seconds(duration),
  },
};
