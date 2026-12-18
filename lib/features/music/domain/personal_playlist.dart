import 'dart:math';

import 'music_track.dart';

String newPlaylistId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  return [
    for (var i = 0; i < 16; i++)
      '${const {4, 6, 8, 10}.contains(i) ? "-" : ""}${bytes[i].toRadixString(16).padLeft(2, "0")}',
  ].join();
}

bool validPlaylistName(String name) =>
    name.trim().isNotEmpty &&
    name.trim().runes.length <= 40 &&
    !name.contains(RegExp(r'[\x00\r\n]'));

({String id, bool shared})? parsePlaylistLink(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'len5010.top' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  if (uri.path == '/fm/share' &&
      RegExp(r'^[a-f0-9]{64}$').hasMatch(uri.fragment)) {
    return (id: uri.fragment, shared: true);
  }
  final parts = uri.pathSegments;
  if (parts.length == 3 &&
      parts[0] == 'fm' &&
      parts[1] == 'playlists' &&
      parts.last.isNotEmpty &&
      !parts.last.contains('/') &&
      parts.last != '.' &&
      parts.last != '..') {
    return (id: parts.last, shared: false);
  }
  return null;
}

class PersonalPlaylist {
  const PersonalPlaylist(
    this.id,
    this.name,
    this.revision,
    this.shared,
    this.ids,
  );
  final String id;
  final String name;
  final int revision;
  final bool shared;
  final List<String> ids;

  factory PersonalPlaylist.fromJson(Map<String, dynamic> data) =>
      PersonalPlaylist(
        data['id'] as String? ?? '',
        data['name'] as String,
        data['revision'] as int,
        data['shared'] as bool? ?? false,
        List<String>.from(data['performanceIds'] as List),
      );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'revision': revision,
    'shared': shared,
    'performanceIds': ids,
  };
}

typedef PlaylistEntry = ({
  String id,
  String name,
  int count,
  bool shared,
  String? firstId,
});
typedef PlaylistSong = ({String id, String title, MusicTrack? track});
typedef PlaylistDetail = ({
  PersonalPlaylist list,
  List<PlaylistSong> songs,
  bool offline,
});
