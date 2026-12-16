import 'package:asasfans_next/features/music/domain/music_track.dart';
import 'package:asasfans_next/features/preferences/application/preferences_controller.dart';
import 'package:asasfans_next/features/preferences/domain/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MemoryPreferencesRepository implements PreferencesRepository {
  MemoryPreferencesRepository([
    this.values = const AppPreferences(disclaimerAccepted: true),
  ]);
  AppPreferences values;
  Object? failure;
  int writes = 0;
  @override
  Future<AppPreferences> acceptDisclaimer() async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withDisclaimerAccepted();
  }

  @override
  Future<AppPreferences> setMusicLoudnessEnabled(bool enabled) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicLoudnessEnabled(enabled);
  }

  @override
  Future<AppPreferences> setMusicLyrics(MusicLyricSettings value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicLyrics(value);
  }

  @override
  Future<AppPreferences> setMusicFloatLyrics(
    MusicFloatLyricSettings value,
  ) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicFloatLyrics(value);
  }

  @override
  Future<AppPreferences> setMusicVolume(double volume) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicVolume(volume);
  }

  @override
  Future<AppPreferences> setMusicPlayMode(MusicPlayMode value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicPlayMode(value);
  }

  @override
  Future<AppPreferences> setMusicListEnd(MusicListEnd value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicListEnd(value);
  }

  @override
  Future<AppPreferences> setMusicSource(MusicSourcePreference value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMusicSource(value);
  }

  @override
  Future<AppPreferences> setNovelTextSize(double size) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withNovelTextSize(size);
  }

  @override
  Future<AppPreferences> setNovelLineHeight(double height) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withNovelLineHeight(height);
  }

  @override
  Future<AppPreferences> setNovelPaper(bool paper) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withNovelPaper(paper);
  }

  @override
  Future<AppPreferences> setHomeOrder(List<HomeSection> order) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withHomeOrder(order);
  }

  @override
  Future<AppPreferences> load() async {
    if (failure != null) throw failure!;
    return values;
  }

  @override
  Future<AppPreferences> setMaterial(AppMaterial value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withMaterial(value);
  }

  @override
  Future<AppPreferences> setGlass(GlassChoice value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withGlass(value);
  }

  @override
  Future<AppPreferences> setAppearance(AppAppearance value) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withAppearance(value);
  }

  @override
  Future<AppPreferences> setHomeSection(
    HomeSection section,
    bool visible,
  ) async {
    if (failure != null) throw failure!;
    writes++;
    return values = values.withSection(section, visible);
  }
}

Override offlinePreferences([AppPreferences values = const AppPreferences()]) =>
    preferencesRepositoryProvider.overrideWithValue(
      MemoryPreferencesRepository(values.withDisclaimerAccepted()),
    );
