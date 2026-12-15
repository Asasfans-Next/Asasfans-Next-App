import '../../../core/storage/local_database.dart';
import '../../music/domain/music_track.dart';
import 'library_codec.dart';

/// A radio performance id and when the account kept or played it, in Unix
/// milliseconds.
typedef FmEntry = ({String id, int at});

/// One change to the account's radio favorites: `add` or `remove`.
typedef FmOp = ({String op, String id});

/// Kept songs share the collections outbox using keys of the form `song:<id>`.
class CloudMusic {
  CloudMusic(this.db, this.owner);
  final LocalDatabase db;
  final String owner;

  /// Queues every song [owner] keeps, as after importing a backup.
  static List<SqlStatement> queueCurrent(String owner) => [
    SqlStatement(
      "INSERT INTO cloud_outbox(owner,key,op,queued_at) SELECT owner,'song:'||song_id,'add',? "
      "FROM music_favorites WHERE owner=? AND owner<>'local' "
      'ON CONFLICT(owner,key) DO UPDATE SET op=excluded.op,queued_at=MAX(cloud_outbox.queued_at+1,excluded.queued_at)',
      [DateTime.now().microsecondsSinceEpoch, owner],
    ),
  ];

  /// Queued changes, oldest first.
  Future<List<SqlRow>> pending() async => (await db.batch([
    SqlStatement(
      "SELECT key,op,queued_at FROM cloud_outbox WHERE owner=? AND key LIKE 'song:%' "
      'ORDER BY queued_at,key',
      [owner],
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

  /// The ids this device keeps for [owner].
  Future<Set<String>> ids() async => {
    for (final row in (await db.batch([
      SqlStatement('SELECT song_id FROM music_favorites WHERE owner=?', [
        owner,
      ], true),
    ])).single)
      row['song_id'] as String,
  };

  /// The account decides which songs are kept and when. A song new to this
  /// device is stored as [found] has it; one [found] lacks stays in the
  /// account only, as do the [hidden] ones the radio does not know, which
  /// leave this device. Rows with a change still queued are left alone.
  /// [renamed] songs (old id to current id) now stand under their current
  /// id in the account: a row here and a change queued while that happened
  /// move to it too, so taking a song out meanwhile still takes it out.
  Future<void> reconcile(
    List<FmEntry> remote,
    Map<String, MusicTrack> found, {
    Set<String> hidden = const {},
    Map<String, String> renamed = const {},
  }) async {
    final local = (await db.batch([
      SqlStatement(
        'SELECT song_id,snapshot FROM music_favorites WHERE owner=?',
        [owner],
        true,
      ),
    ])).single;
    final kept = {for (final row in local) row['song_id'] as String};
    final ids = {
      for (final entry in remote)
        if (!hidden.contains(entry.id)) entry.id,
    };
    const guard =
        'NOT EXISTS(SELECT 1 FROM cloud_outbox WHERE owner=? AND key=?)';
    await db.batch([
      for (final MapEntry(key: old, value: current) in renamed.entries) ...[
        SqlStatement(
          'UPDATE OR REPLACE cloud_outbox SET key=? WHERE owner=? AND key=?',
          ['song:$current', owner, 'song:$old'],
        ),
        if (found[current] case final track?)
          SqlStatement(
            'UPDATE OR IGNORE music_favorites SET song_id=?,snapshot=? WHERE owner=? AND song_id=?',
            [current, LibraryCodec.encodeSong(track), owner, old],
          ),
      ],
      for (final entry in remote.where((entry) => ids.contains(entry.id)))
        if (kept.contains(entry.id))
          SqlStatement(
            'UPDATE music_favorites SET added_at=? WHERE owner=? AND song_id=? AND $guard',
            [entry.at, owner, entry.id, owner, 'song:${entry.id}'],
          )
        else if (found[entry.id] case final track?)
          SqlStatement(
            'INSERT INTO music_favorites(owner,song_id,snapshot,added_at) SELECT ?,?,?,? WHERE $guard '
            'ON CONFLICT(owner,song_id) DO UPDATE SET added_at=excluded.added_at',
            [
              owner,
              entry.id,
              LibraryCodec.encodeSong(track),
              entry.at,
              owner,
              'song:${entry.id}',
            ],
          ),
      for (final row in local)
        if (!ids.contains(row['song_id']))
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
