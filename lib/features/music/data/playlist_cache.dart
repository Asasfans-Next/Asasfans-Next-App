import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import '../../library/data/library_codec.dart';
import '../domain/music_track.dart';
import '../domain/personal_playlist.dart';

/// Only the owner's library and opened private playlists are cached.
class PlaylistCache {
  PlaylistCache(this._database, this.owner);
  final Future<String> Function() _database;
  final String owner;

  Future<File> _file(String id) async => File(
    path.join(
      path.dirname(await _database()),
      'fm_playlists',
      base64Url.encode(utf8.encode(owner)),
      '${base64Url.encode(utf8.encode(id))}.json',
    ),
  );

  Future<T?> _read<T>(String id, T Function(dynamic) decode) async {
    try {
      return decode(jsonDecode(await (await _file(id)).readAsString()));
    } on Object {
      return null;
    }
  }

  Future<void> _write(String id, Object Function() value) async {
    try {
      final file = await _file(id);
      await file.parent.create(recursive: true);
      final scratch = File('${file.path}.${newPlaylistId()}.tmp');
      await scratch.writeAsString(jsonEncode(value()));
      await scratch.rename(file.path);
    } on Object {
      // A cache miss must leave the network result usable.
    }
  }

  Future<void> saveEntries(List<PlaylistEntry> entries) => _write(
    'index',
    () => [
      for (final e in entries) [e.id, e.name, e.count, e.shared, e.firstId],
    ],
  );

  Future<List<PlaylistEntry>?> entries() => _read(
    'index',
    (data) => [
      for (final e in data as List)
        (
          id: e[0] as String,
          name: e[1] as String,
          count: e[2] as int,
          shared: e[3] as bool,
          firstId: e[4] as String?,
        ),
    ],
  );

  Future<void> save(PlaylistDetail detail) => _write(
    detail.list.id,
    () => {
      'list': detail.list.toJson(),
      'songs': [
        for (final s in detail.songs)
          [
            s.id,
            s.title,
            s.track == null ? null : LibraryCodec.encodeSong(s.track!),
          ],
      ],
    },
  );

  static PlaylistSong _song(String id, String title, MusicTrack? track) =>
      (id: id, title: title, track: track, date: track?.date, order: null);

  Future<PlaylistDetail?> get(String id) => _read(
    id,
    (data) => (
      list: PersonalPlaylist.fromJson(data['list'] as Map<String, dynamic>),
      songs: [
        for (final s in data['songs'] as List)
          _song(
            s[0] as String,
            s[1] as String,
            s[2] == null ? null : LibraryCodec.decodeSong(s[2] as String),
          ),
      ],
      offline: true,
    ),
  );

  Future<void> forget(String id) async {
    try {
      await (await _file(id)).delete();
    } on FileSystemException {
      return;
    }
  }
}
