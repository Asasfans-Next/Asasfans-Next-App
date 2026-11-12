import 'dart:convert';
import 'dart:io';

import '../../library/data/library_codec.dart';
import '../domain/music_track.dart';

/// A song and when it last began to play.
typedef MusicPlay = ({MusicTrack track, DateTime playedAt});

/// Recently played songs in one small file beside the personal database,
/// newest first. Kept on this device only, outside the database and
/// backups.
class MusicRecentStore {
  MusicRecentStore(this._file);
  final Future<File> Function() _file;

  /// The saved plays; none when there is no file. A damaged file reads as
  /// none too, and the next play replaces it.
  Future<List<MusicPlay>> read() async {
    try {
      final file = await _file();
      if (!await file.exists() || await file.length() > 1 << 20) return [];
      final raw = jsonDecode(await file.readAsString());
      if (raw case {'v': 1, 'plays': final List<Object?> plays}) {
        return [
          for (final play in plays)
            if (play case {'at': final int at, 'song': final Object song})
              (
                track: LibraryCodec.decodeSong(jsonEncode(song)),
                playedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
              ),
        ];
      }
    } on Object {
      // Nothing to show; the next play writes a good file.
    }
    return [];
  }

  /// Replaces the saved plays; none removes the file.
  Future<void> write(List<MusicPlay> plays) async {
    final file = await _file();
    if (plays.isEmpty) {
      if (await file.exists()) await file.delete();
      return;
    }
    final payload = jsonEncode({
      'v': 1,
      'plays': [
        for (final play in plays)
          {
            'at': play.playedAt.millisecondsSinceEpoch,
            'song': jsonDecode(LibraryCodec.encodeSong(play.track)),
          },
      ],
    });
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(payload, flush: true);
    await temporary.rename(file.path);
  }
}
