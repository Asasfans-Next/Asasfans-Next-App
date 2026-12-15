import 'dart:convert';

import '../../../core/storage/local_database.dart';
import '../../music/domain/music_track.dart';
import 'library_codec.dart';

/// A kept song as the account holds it.
class CloudSong {
  const CloudSong(this.track, this.addedAt);
  final MusicTrack track;
  final int addedAt;
}

final _control = RegExp(r'[\u0000-\u001f\u007f-\u009f]');

/// [text] without control characters, cut to [max].
String _clip(String text, int max) {
  final clean = text.replaceAll(_control, ' ').trim();
  if (clean.length <= max) return clean;
  final kept = StringBuffer();
  for (final rune in clean.runes) {
    final next = String.fromCharCode(rune);
    if (kept.length + next.length > max) break;
    kept.write(next);
  }
  return kept.toString().trim();
}

/// A song as the account keeps it; only dated songs with a numeric id and
/// named singers sync, the rest stay on this device.
Map<String, Object?>? cloudSong(MusicTrack track) {
  final title = _clip(track.title, 200);
  final members = [
    for (final member in track.members.take(12))
      if (_clip(member, 32).isNotEmpty) _clip(member, 32),
  ];
  final date = track.date;
  if (!RegExp(r'^[1-9]\d{0,15}$').hasMatch(track.id) ||
      date == null ||
      title.isEmpty ||
      members.isEmpty) {
    return null;
  }
  String two(int value) => value.toString().padLeft(2, '0');
  return {
    'id': track.id,
    'title': title,
    'members': members,
    'date':
        '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-${two(date.day)}',
    'durationMs': track.duration.inMilliseconds.clamp(1, 86400000),
    'status': _clip(track.status, 40),
  };
}

/// Reads a synced song, by the rules a stored song must meet.
MusicTrack cloudTrack(Object? json) => LibraryCodec.decodeSong(
  jsonEncode({'v': 1, ...json as Map<String, dynamic>}),
);

/// Kept songs share the collections outbox using keys of the form `song:<id>`.
class CloudMusic {
  CloudMusic(this.db, this.owner);
  final LocalDatabase db;
  final String owner;

  /// Copies what the device kept as a guest to [owner] and queues it.
  static List<SqlStatement> copyLocal(String owner) => [
    SqlStatement(
      "INSERT INTO music_favorites SELECT ?,song_id,snapshot,added_at FROM music_favorites WHERE owner='local' ON CONFLICT DO NOTHING",
      [owner],
    ),
    ...queueCurrent(owner),
  ];

  /// Queues every kept song.
  static List<SqlStatement> queueCurrent(String owner) {
    final at = DateTime.now().microsecondsSinceEpoch;
    const merge =
        'ON CONFLICT(owner,key) DO UPDATE SET op=excluded.op,queued_at=MAX(cloud_outbox.queued_at+1,excluded.queued_at)';
    return [
      SqlStatement(
        "INSERT INTO cloud_outbox(owner,key,op,queued_at) SELECT owner,'song:'||song_id,'add',? "
        "FROM music_favorites WHERE owner=? AND owner<>'local' $merge",
        [at, owner],
      ),
    ];
  }

  /// Queued changes of one kind, oldest first, a kept song with its row.
  Future<List<SqlRow>> pending(String kind) async => (await db.batch([
    SqlStatement(
      'SELECT o.key,o.op,o.queued_at,f.snapshot,f.added_at FROM cloud_outbox o '
      "LEFT JOIN music_favorites f ON f.owner=o.owner AND o.key='song:'||f.song_id "
      'WHERE o.owner=? AND o.key LIKE ? ORDER BY o.queued_at,o.key',
      [owner, '$kind:%'],
      true,
    ),
  ])).single;

  /// Forgets changes that were sent, unless one was queued again since.
  Future<void> acknowledge(Iterable<SqlRow> sent) => db.batch([
    for (final row in sent)
      SqlStatement(
        'DELETE FROM cloud_outbox WHERE owner=? AND key=? AND queued_at=?',
        [owner, row['key'], row['queued_at']],
      ),
  ], write: true);

  /// The account controls membership and timestamps. Keep the device's
  /// snapshot for a matching id, since the account lacks radio fields.
  Future<void> reconcileSongs(List<CloudSong> remote) async {
    final ids = {for (final song in remote) song.track.id};
    final local = (await db.batch([
      SqlStatement(
        'SELECT song_id,snapshot FROM music_favorites WHERE owner=?',
        [owner],
        true,
      ),
    ])).single;
    const guard =
        'NOT EXISTS(SELECT 1 FROM cloud_outbox WHERE owner=? AND key=?)';
    await db.batch([
      for (final song in remote)
        SqlStatement(
          'INSERT INTO music_favorites(owner,song_id,snapshot,added_at) SELECT ?,?,?,? WHERE $guard '
          'ON CONFLICT(owner,song_id) DO UPDATE SET added_at=excluded.added_at',
          [
            owner,
            song.track.id,
            LibraryCodec.encodeSong(song.track),
            song.addedAt,
            owner,
            'song:${song.track.id}',
          ],
        ),
      for (final row in local)
        if (!ids.contains(row['song_id']) &&
            cloudSong(LibraryCodec.decodeSong(row['snapshot'] as String)) !=
                null)
          SqlStatement(
            'DELETE FROM music_favorites WHERE owner=? AND song_id=? AND snapshot=? AND $guard',
            [
              owner,
              row['song_id'],
              row['snapshot'],
              owner,
              'song:${row['song_id']}',
            ],
          ),
    ], write: true);
  }
}
