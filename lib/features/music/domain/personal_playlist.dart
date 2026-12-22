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

/// [track] is null once the radio no longer has the song; its [date] may
/// still be known. [order] is its place in the session it was sung in, null
/// when unknown, as in every offline copy.
typedef PlaylistSong = ({
  String id,
  String title,
  MusicTrack? track,
  DateTime? date,
  int? order,
});
typedef PlaylistDetail = ({
  PersonalPlaylist list,
  List<PlaylistSong> songs,
  bool offline,
});

/// [songs] by the day they were sung, in a new list. [newest] turns only the
/// days round: a day's sessions stay together, each in the order it was
/// sung, with songs of unknown place after the rest. Songs without a day
/// come last either way, and whatever is still equal keeps its place.
List<PlaylistSong> playlistByDate(
  List<PlaylistSong> songs, {
  required bool newest,
}) {
  int nullsLast<T extends Comparable<Object?>>(
    T? a,
    T? b, {
    bool descending = false,
  }) {
    if (a == null || b == null) {
      return (a == null ? 1 : 0) - (b == null ? 1 : 0);
    }
    return descending ? b.compareTo(a) : a.compareTo(b);
  }

  final order = songs.indexed.toList()
    ..sort((x, y) {
      final (i, a) = x;
      final (j, b) = y;
      return [
        nullsLast<DateTime>(a.date, b.date, descending: newest),
        nullsLast<String>(a.track?.sessionId, b.track?.sessionId),
        nullsLast<num>(a.order, b.order),
        i - j,
      ].firstWhere((result) => result != 0, orElse: () => 0);
    });
  return [for (final (_, song) in order) song];
}
