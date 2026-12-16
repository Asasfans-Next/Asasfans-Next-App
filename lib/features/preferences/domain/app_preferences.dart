import '../../music/domain/music_track.dart';

enum AppAppearance { system, light, dark }

enum AppMaterial { liquid, clear }

/// What the user asks of the interface material. The effective tier also
/// depends on the platform, system accessibility settings and whether the
/// renderer can run glass at all (see GlassPolicy).
///
/// - [smooth]: solid surfaces, no backdrop sampling at all.
/// - [auto]: glass at a tier chosen per platform (conservative on Android).
/// - [visual]: the most detailed glass the renderer supports.
enum GlassChoice { smooth, auto, visual }

enum HomeSection { calendar, fanart, clips, history, music }

/// The lyrics on the player page: a text size step (0 小, 1 中, 2 大,
/// 3 特大), lines centred instead of left-aligned, and untimed lyrics shown
/// without being asked for.
class MusicLyricSettings {
  const MusicLyricSettings({
    this.size = 1,
    this.centered = false,
    this.showText = true,
  });
  final int size;
  final bool centered;
  final bool showText;

  MusicLyricSettings copyWith({int? size, bool? centered, bool? showText}) =>
      MusicLyricSettings(
        size: size ?? this.size,
        centered: centered ?? this.centered,
        showText: showText ?? this.showText,
      );
}

/// Floating lyrics. [shown] is the bar inside wide windows, on by default
/// as on the web radio; [overApps] is the window over other apps on
/// macOS, Windows and Android, off by default as on the desktop pet. Both
/// share the next line, the lock that lets clicks pass through, a text
/// size step (0–3) and the background's opacity (0–1). [x] and [y] place
/// the in-app bar as fractions of the window, null for its default place.
class MusicFloatLyricSettings {
  const MusicFloatLyricSettings({
    this.shown = true,
    this.overApps = false,
    this.next = true,
    this.locked = false,
    this.size = 1,
    this.color = 0,
    this.opacity = .72,
    this.x,
    this.y,
  });
  final bool shown;
  final bool overApps;
  final bool next;
  final bool locked;
  final int size;

  /// Which of the desktop window's line colours, 0 to 4.
  final int color;
  final double opacity;
  final double? x;
  final double? y;

  MusicFloatLyricSettings copyWith({
    bool? shown,
    bool? overApps,
    bool? next,
    bool? locked,
    int? size,
    int? color,
    double? opacity,
    (double, double)? position,
    bool resetPosition = false,
  }) => MusicFloatLyricSettings(
    shown: shown ?? this.shown,
    overApps: overApps ?? this.overApps,
    next: next ?? this.next,
    locked: locked ?? this.locked,
    size: size ?? this.size,
    color: color ?? this.color,
    opacity: opacity ?? this.opacity,
    x: resetPosition ? null : position?.$1 ?? x,
    y: resetPosition ? null : position?.$2 ?? y,
  );
}

class AppPreferences {
  const AppPreferences({
    this.appearance = AppAppearance.system,
    this.material = AppMaterial.liquid,
    this.visualGlass = false,
    this.hiddenHomeSections = const {},
    this.disclaimerAccepted = false,
    this.musicLoudnessEnabled = true,
    this.musicVolume = .6,
    this.musicPlayMode = MusicPlayMode.list,
    this.musicListEnd = MusicListEnd.loop,
    this.musicSource = MusicSourcePreference.lyrics,
    this.novelTextSize = 17,
    this.novelLineHeight = 1.85,
    this.novelPaper = false,
    this.homeOrder = defaultHomeOrder,
    this.musicLyrics = const MusicLyricSettings(),
    this.musicFloatLyrics = const MusicFloatLyricSettings(),
  });
  final AppAppearance appearance;
  final AppMaterial material;

  /// Stored apart from [material] so an older build that only knows
  /// liquid/clear still reads this database.
  final bool visualGlass;
  final Set<HomeSection> hiddenHomeSections;
  final bool disclaimerAccepted;
  final bool musicLoudnessEnabled;
  final double musicVolume;

  final MusicPlayMode musicPlayMode;
  final MusicListEnd musicListEnd;
  final MusicSourcePreference musicSource;

  /// Kept on this device only, out of backups.
  final MusicLyricSettings musicLyrics;
  final MusicFloatLyricSettings musicFloatLyrics;

  /// The reader's body text, in logical pixels before the system's own
  /// text scale, and its line height; each one of the steps below.
  final double novelTextSize;
  final double novelLineHeight;

  /// The reader on a warm paper tone instead of the app's own background.
  final bool novelPaper;

  /// The order of Today's sections under its schedule, which stays on top.
  final List<HomeSection> homeOrder;
  static const defaultHomeOrder = [
    HomeSection.history,
    HomeSection.music,
    HomeSection.clips,
    HomeSection.fanart,
  ];

  static const novelTextSizes = [15.0, 17.0, 19.0, 21.0];
  static const novelLineHeights = [1.6, 1.85, 2.1];

  GlassChoice get glass => material == AppMaterial.clear
      ? GlassChoice.smooth
      : visualGlass
      ? GlassChoice.visual
      : GlassChoice.auto;

  AppPreferences _copy({
    AppAppearance? appearance,
    AppMaterial? material,
    bool? visualGlass,
    Set<HomeSection>? hiddenHomeSections,
    bool? disclaimerAccepted,
    bool? musicLoudnessEnabled,
    double? musicVolume,
    MusicPlayMode? musicPlayMode,
    MusicListEnd? musicListEnd,
    MusicSourcePreference? musicSource,
    double? novelTextSize,
    double? novelLineHeight,
    bool? novelPaper,
    List<HomeSection>? homeOrder,
    MusicLyricSettings? musicLyrics,
    MusicFloatLyricSettings? musicFloatLyrics,
  }) => AppPreferences(
    appearance: appearance ?? this.appearance,
    material: material ?? this.material,
    visualGlass: visualGlass ?? this.visualGlass,
    hiddenHomeSections: hiddenHomeSections ?? this.hiddenHomeSections,
    disclaimerAccepted: disclaimerAccepted ?? this.disclaimerAccepted,
    musicLoudnessEnabled: musicLoudnessEnabled ?? this.musicLoudnessEnabled,
    musicVolume: musicVolume ?? this.musicVolume,
    musicPlayMode: musicPlayMode ?? this.musicPlayMode,
    musicListEnd: musicListEnd ?? this.musicListEnd,
    musicSource: musicSource ?? this.musicSource,
    novelTextSize: novelTextSize ?? this.novelTextSize,
    novelLineHeight: novelLineHeight ?? this.novelLineHeight,
    novelPaper: novelPaper ?? this.novelPaper,
    homeOrder: homeOrder ?? this.homeOrder,
    musicLyrics: musicLyrics ?? this.musicLyrics,
    musicFloatLyrics: musicFloatLyrics ?? this.musicFloatLyrics,
  );

  AppPreferences withGlass(GlassChoice value) => _copy(
    material: value == GlassChoice.smooth
        ? AppMaterial.clear
        : AppMaterial.liquid,
    visualGlass: value == GlassChoice.visual,
  );
  bool shows(HomeSection section) => !hiddenHomeSections.contains(section);

  AppPreferences withAppearance(AppAppearance value) =>
      _copy(appearance: value);
  AppPreferences withMaterial(AppMaterial value) => _copy(material: value);
  AppPreferences withSection(HomeSection section, bool visible) => _copy(
    hiddenHomeSections: Set.unmodifiable(
      visible
          ? ({...hiddenHomeSections}..remove(section))
          : {...hiddenHomeSections, section},
    ),
  );
  AppPreferences withMusicLoudnessEnabled(bool value) =>
      _copy(musicLoudnessEnabled: value);
  AppPreferences withMusicVolume(double value) => _copy(musicVolume: value);
  AppPreferences withMusicPlayMode(MusicPlayMode value) =>
      _copy(musicPlayMode: value);
  AppPreferences withMusicListEnd(MusicListEnd value) =>
      _copy(musicListEnd: value);
  AppPreferences withMusicSource(MusicSourcePreference value) =>
      _copy(musicSource: value);
  AppPreferences withNovelTextSize(double value) => _copy(novelTextSize: value);
  AppPreferences withNovelLineHeight(double value) =>
      _copy(novelLineHeight: value);
  AppPreferences withNovelPaper(bool value) => _copy(novelPaper: value);
  AppPreferences withHomeOrder(List<HomeSection> value) =>
      _copy(homeOrder: List.unmodifiable(value));
  AppPreferences withDisclaimerAccepted() => _copy(disclaimerAccepted: true);
  AppPreferences withMusicLyrics(MusicLyricSettings value) =>
      _copy(musicLyrics: value);
  AppPreferences withMusicFloatLyrics(MusicFloatLyricSettings value) =>
      _copy(musicFloatLyrics: value);
}

abstract interface class PreferencesRepository {
  Future<AppPreferences> load();

  /// Returns the committed snapshot, not an optimistic echo of the input.
  Future<AppPreferences> setMaterial(AppMaterial material);

  /// Writes both stored keys behind [GlassChoice] in one transaction.
  Future<AppPreferences> setGlass(GlassChoice glass);
  Future<AppPreferences> setAppearance(AppAppearance appearance);
  Future<AppPreferences> setHomeSection(HomeSection section, bool visible);
  Future<AppPreferences> acceptDisclaimer();
  Future<AppPreferences> setMusicLoudnessEnabled(bool enabled);
  Future<AppPreferences> setMusicVolume(double volume);
  Future<AppPreferences> setMusicPlayMode(MusicPlayMode value);
  Future<AppPreferences> setMusicListEnd(MusicListEnd value);
  Future<AppPreferences> setMusicSource(MusicSourcePreference value);
  Future<AppPreferences> setNovelTextSize(double size);
  Future<AppPreferences> setNovelLineHeight(double height);
  Future<AppPreferences> setNovelPaper(bool paper);

  /// [order] holds each of [AppPreferences.defaultHomeOrder] once.
  Future<AppPreferences> setHomeOrder(List<HomeSection> order);
  Future<AppPreferences> setMusicLyrics(MusicLyricSettings value);
  Future<AppPreferences> setMusicFloatLyrics(MusicFloatLyricSettings value);
}
