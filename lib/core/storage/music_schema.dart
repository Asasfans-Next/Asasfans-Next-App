/// Songs the user keeps. Each row carries the song as the catalogue showed it,
/// so the list still reads when the catalogue cannot be fetched.
final musicSchemaV11 = <String>[
  '''CREATE TABLE music_favorites (
    song_id TEXT NOT NULL PRIMARY KEY,
    snapshot TEXT NOT NULL,
    added_at INTEGER NOT NULL
  ) WITHOUT ROWID''',
  'CREATE INDEX music_favorites_page ON music_favorites(-added_at,song_id)',
  for (final operation in ['INSERT', 'UPDATE', 'DELETE'])
    '''CREATE TRIGGER music_favorites_${operation.toLowerCase()}_revision
    AFTER $operation ON music_favorites
    BEGIN UPDATE library_meta SET revision=revision+1 WHERE singleton=1; END''',
];

/// Kept songs become per owner, as collections are, and playlists arrive.
/// A device where an account was already signed in showed that account the
/// device's kept songs, so each such account starts with a copy of them,
/// queued to sync.
final musicSchemaV13 = <String>[
  '''CREATE TABLE music_favorites_v13 (
    owner TEXT NOT NULL, song_id TEXT NOT NULL, snapshot TEXT NOT NULL,
    added_at INTEGER NOT NULL, PRIMARY KEY(owner,song_id)
  ) WITHOUT ROWID''',
  "INSERT INTO music_favorites_v13 SELECT 'local',song_id,snapshot,added_at FROM music_favorites",
  '''INSERT INTO music_favorites_v13
    SELECT substr(p.key,33),f.song_id,f.snapshot,f.added_at
    FROM music_favorites f JOIN preferences p
    ON p.key LIKE 'account.collections.initialized.%' AND length(p.key)>32''',
  'DROP TABLE music_favorites',
  'ALTER TABLE music_favorites_v13 RENAME TO music_favorites',
  'CREATE INDEX music_favorites_page ON music_favorites(owner,-added_at,song_id)',
  """INSERT INTO cloud_outbox(owner,key,op,queued_at)
    SELECT owner,'song:'||song_id,'add',CAST(strftime('%s','now') AS INTEGER)*1000000
    FROM music_favorites WHERE owner<>'local'""",
  '''CREATE TABLE music_playlists (
    owner TEXT NOT NULL, id TEXT NOT NULL, name TEXT NOT NULL,
    created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    version INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(owner,id)
  ) WITHOUT ROWID''',
  '''CREATE TABLE music_playlist_songs (
    owner TEXT NOT NULL, playlist_id TEXT NOT NULL, position INTEGER NOT NULL,
    song_id TEXT NOT NULL, snapshot TEXT NOT NULL,
    PRIMARY KEY(owner,playlist_id,position), UNIQUE(owner,playlist_id,song_id),
    FOREIGN KEY(owner,playlist_id) REFERENCES music_playlists(owner,id) ON DELETE CASCADE
  ) WITHOUT ROWID''',
  for (final table in [
    'music_favorites',
    'music_playlists',
    'music_playlist_songs',
  ])
    for (final operation in ['INSERT', 'UPDATE', 'DELETE'])
      '''CREATE TRIGGER ${table}_${operation.toLowerCase()}_revision
      AFTER $operation ON $table
      BEGIN UPDATE library_meta SET revision=revision+1 WHERE singleton=1; END''',
];
