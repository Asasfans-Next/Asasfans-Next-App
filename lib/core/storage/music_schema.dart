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

/// Existing favorites stay with the local owner.
final musicSchemaV13 = <String>[
  '''CREATE TABLE music_favorites_v13 (
    owner TEXT NOT NULL, song_id TEXT NOT NULL, snapshot TEXT NOT NULL,
    added_at INTEGER NOT NULL, PRIMARY KEY(owner,song_id)
  ) WITHOUT ROWID''',
  "INSERT INTO music_favorites_v13 SELECT 'local',song_id,snapshot,added_at FROM music_favorites",
  'DROP TABLE music_favorites',
  'ALTER TABLE music_favorites_v13 RENAME TO music_favorites',
  'CREATE INDEX music_favorites_page ON music_favorites(owner,-added_at,song_id)',
  for (final operation in ['INSERT', 'UPDATE', 'DELETE'])
    '''CREATE TRIGGER music_favorites_${operation.toLowerCase()}_revision
    AFTER $operation ON music_favorites
    BEGIN UPDATE library_meta SET revision=revision+1 WHERE singleton=1; END''',
];
