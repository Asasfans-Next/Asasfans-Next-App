import 'dart:convert';

import '../../../core/storage/local_database.dart';

/// The last few global searches, on this device only: a row of the
/// preferences table that backups do not carry.
class SearchHistoryStore {
  SearchHistoryStore(this._db);
  final LocalDatabase _db;
  static const key = 'app.search.recent';

  Future<List<String>> read() async {
    final rows = (await _db.batch([
      const SqlStatement('SELECT value FROM preferences WHERE key=?', [
        key,
      ], true),
    ])).single;
    if (rows.isEmpty) return const [];
    final value = jsonDecode(rows.single['value'] as String);
    return [
      if (value is List)
        for (final item in value)
          if (item is String && item.isNotEmpty) item,
    ];
  }

  Future<void> write(List<String> values) => _db.batch([
    values.isEmpty
        ? const SqlStatement('DELETE FROM preferences WHERE key=?', [key])
        : SqlStatement(
            'INSERT INTO preferences(key, value) VALUES (?, ?) '
            'ON CONFLICT(key) DO UPDATE SET value=excluded.value',
            [key, jsonEncode(values)],
          ),
  ], write: true);
}
