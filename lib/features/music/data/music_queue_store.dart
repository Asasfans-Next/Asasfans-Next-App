import 'dart:convert';
import 'dart:io';

import '../../library/data/library_codec.dart';
import '../domain/music_track.dart';

/// The last run's queue in one small file beside the personal database:
/// the songs as the catalogue listed them, which one was on and where it
/// stopped. Kept on this device only, outside the database and backups.
class MusicQueueStore {
  MusicQueueStore(this._file);
  final Future<File> Function() _file;

  /// The saved queue, or null when there is none or it cannot be read.
  Future<
    ({
      List<MusicTrack> tracks,
      int index,
      Duration at,
      List<String> played,
      bool fromReplay,
    })?
  >
  read() async {
    try {
      final file = await _file();
      if (!await file.exists() || await file.length() > 1 << 20) return null;
      final raw = jsonDecode(await file.readAsString());
      if (raw case {
        'v': 1,
        'index': final int index,
        'positionMs': final int at,
        'tracks': final List<Object?> songs,
      }) {
        final tracks = [
          for (final song in songs) LibraryCodec.decodeSong(jsonEncode(song)),
        ];
        if (index < 0 || index >= tracks.length || at < 0) return null;
        final ids = tracks.map((t) => t.id).toSet();
        final played = (raw['played'] as List<Object?>? ?? const [])
            .whereType<String>()
            .where(ids.contains)
            .toSet()
            .toList();
        return (
          tracks: tracks,
          index: index,
          at: Duration(milliseconds: at),
          played: played,
          fromReplay: raw['fromReplay'] == true,
        );
      }
    } on Object {
      // A damaged file only means nothing is put back.
    }
    return null;
  }

  /// Replaces the saved queue; an empty one removes the file.
  Future<void> write(
    List<MusicTrack> tracks,
    int index,
    Duration at, {
    List<String> played = const [],
    bool fromReplay = false,
  }) async {
    final file = await _file();
    if (tracks.isEmpty || index < 0 || index >= tracks.length) {
      if (await file.exists()) await file.delete();
      return;
    }
    final payload = jsonEncode({
      'v': 1,
      'played': played,
      'fromReplay': fromReplay,
      'index': index,
      'positionMs': at.inMilliseconds,
      'tracks': [
        for (final track in tracks) jsonDecode(LibraryCodec.encodeSong(track)),
      ],
    });
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(payload, flush: true);
    await temporary.rename(file.path);
  }
}
