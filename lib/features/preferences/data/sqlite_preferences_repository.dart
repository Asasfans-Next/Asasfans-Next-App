import '../../music/domain/music_track.dart';
import '../../../core/storage/local_database.dart';
import '../../../core/storage/storage_failure.dart';
import '../domain/app_preferences.dart';

class SqlitePreferencesRepository implements PreferencesRepository {
  SqlitePreferencesRepository(this._database);
  final LocalDatabase _database;
  static const _read = SqlStatement(
    'SELECT key, value FROM preferences',
    [],
    true,
  );

  @override
  Future<AppPreferences> load() async =>
      _decode((await _database.batch([_read])).single);
  @override
  Future<AppPreferences> setMaterial(AppMaterial material) =>
      _set('ui.material', material.name);
  @override
  Future<AppPreferences> setGlass(GlassChoice glass) async {
    const upsert =
        'INSERT INTO preferences(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value';
    final results = await _database.batch([
      SqlStatement(upsert, [
        'ui.material',
        (glass == GlassChoice.smooth ? AppMaterial.clear : AppMaterial.liquid)
            .name,
      ]),
      glass == GlassChoice.visual
          ? const SqlStatement(upsert, ['ui.glassTier', 'visual'])
          : const SqlStatement(
              "DELETE FROM preferences WHERE key = 'ui.glassTier'",
            ),
      _read,
    ], write: true);
    return _decode(results.last);
  }

  @override
  Future<AppPreferences> setAppearance(AppAppearance appearance) =>
      _set('appearance', appearance.name);
  @override
  Future<AppPreferences> setHomeSection(HomeSection section, bool visible) =>
      _set('home.${section.name}.visible', '$visible');
  @override
  Future<AppPreferences> setMusicLoudnessEnabled(bool enabled) =>
      _set('music.loudness', '$enabled');
  @override
  Future<AppPreferences> setMusicVolume(double volume) {
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    return _set('music.volume', '$volume');
  }

  @override
  Future<AppPreferences> setMusicPlayMode(MusicPlayMode value) =>
      _set('music.playMode', value.name);

  @override
  Future<AppPreferences> setMusicListEnd(MusicListEnd value) =>
      _set('music.listEnd', value.name);

  @override
  Future<AppPreferences> setMusicSource(MusicSourcePreference value) =>
      _set('music.source', value.name);

  @override
  Future<AppPreferences> setNovelTextSize(double size) {
    if (!AppPreferences.novelTextSizes.contains(size)) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    return _set('novel.textSize', '$size');
  }

  @override
  Future<AppPreferences> setNovelLineHeight(double height) {
    if (!AppPreferences.novelLineHeights.contains(height)) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    return _set('novel.lineHeight', '$height');
  }

  @override
  Future<AppPreferences> setNovelPaper(bool paper) =>
      _set('novel.paper', '$paper');

  @override
  Future<AppPreferences> setHomeOrder(List<HomeSection> order) {
    final movable = AppPreferences.defaultHomeOrder;
    if (order.length != movable.length || !order.toSet().containsAll(movable)) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    return _set('home.order', order.map((section) => section.name).join(','));
  }

  @override
  Future<AppPreferences> acceptDisclaimer() =>
      _set('app.disclaimer.accepted', 'true');

  Future<AppPreferences> _set(String key, String value) async {
    final results = await _database.batch([
      SqlStatement(
        'INSERT INTO preferences(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        [key, value],
      ),
      _read,
    ], write: true);
    return _decode(results.last);
  }

  static AppPreferences _decode(List<SqlRow> rows) {
    final values = {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
    final appearance = values['appearance'];
    final matched = AppAppearance.values
        .where((value) => value.name == appearance)
        .firstOrNull;
    if (appearance != null && matched == null) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    final material = values['ui.material'];
    final matchedMaterial = AppMaterial.values
        .where((value) => value.name == material)
        .firstOrNull;
    if (material != null && matchedMaterial == null) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    final tier = values['ui.glassTier'];
    if (tier != null && tier != 'visual') {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    final hidden = <HomeSection>{};
    for (final section in HomeSection.values) {
      final visible = values['home.${section.name}.visible'];
      if (visible != null && visible != 'true' && visible != 'false') {
        throw const StorageFailure(StorageFailureKind.invalidData);
      }
      if (visible == 'false') hidden.add(section);
    }
    final volume = double.tryParse(values['music.volume'] ?? '.6');
    if (volume == null || !volume.isFinite || volume < 0 || volume > 1) {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }
    // Any value in a sane range reads back, so a step a newer build adds
    // still opens here; anything else is damage and fails like the rest.
    double ranged(String key, double min, double max, double fallback) {
      final raw = values[key];
      if (raw == null) return fallback;
      final value = double.tryParse(raw);
      if (value == null || !value.isFinite || value < min || value > max) {
        throw const StorageFailure(StorageFailureKind.invalidData);
      }
      return value;
    }

    final paper = values['novel.paper'];
    if (paper != null && paper != 'true' && paper != 'false') {
      throw const StorageFailure(StorageFailureKind.invalidData);
    }

    // Names a newer build adds are passed over; one named twice is damage.
    // Sections it leaves out keep their default place after the rest.
    final order = <HomeSection>[];
    for (final name in (values['home.order'] ?? '').split(',')) {
      final section = AppPreferences.defaultHomeOrder
          .where((section) => section.name == name)
          .firstOrNull;
      if (section == null) continue;
      if (order.contains(section)) {
        throw const StorageFailure(StorageFailureKind.invalidData);
      }
      order.add(section);
    }
    order.addAll(
      AppPreferences.defaultHomeOrder.where(
        (section) => !order.contains(section),
      ),
    );

    return AppPreferences(
      homeOrder: List.unmodifiable(order),
      novelPaper: paper == 'true',
      musicPlayMode:
          MusicPlayMode.values.asNameMap()[values['music.playMode']] ??
          MusicPlayMode.list,
      musicListEnd:
          MusicListEnd.values.asNameMap()[values['music.listEnd']] ??
          MusicListEnd.loop,
      musicSource:
          MusicSourcePreference.values.asNameMap()[values['music.source']] ??
          MusicSourcePreference.lyrics,
      novelTextSize: ranged('novel.textSize', 12, 28, 17),
      novelLineHeight: ranged('novel.lineHeight', 1.2, 2.6, 1.85),
      musicVolume: volume,
      musicLoudnessEnabled: values['music.loudness'] != 'false',
      appearance: matched ?? AppAppearance.system,
      material: matchedMaterial ?? AppMaterial.liquid,
      visualGlass: tier == 'visual',
      hiddenHomeSections: Set.unmodifiable(hidden),
      disclaimerAccepted: values['app.disclaimer.accepted'] == 'true',
    );
  }
}
