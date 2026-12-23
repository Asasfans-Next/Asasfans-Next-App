import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import '../data/asfm_api.dart';
import '../data/music_download_store.dart';
import '../data/music_stream_repository.dart';
import '../domain/listen_tally.dart';
import '../domain/music_track.dart';
import 'music_windows_level.dart';

// Keep the full catalogue order in memory, and only a window of tracks in
// the platform media session. Fetches are shared by prefetch and skip.
class _Catalog {
  _Catalog(this.api, this.ids, MusicPlayMode mode, {String? start}) {
    if (mode == MusicPlayMode.shuffle) {
      pending = [...ids]..shuffle();
      if (start != null && pending.remove(start)) pending.insert(0, start);
    } else {
      pending = ids
          .skip(start == null ? 0 : math.max(0, ids.indexOf(start)))
          .toList();
    }
  }
  final AsfmApi api;
  final List<String> ids;
  late final List<String> pending;
  Future<void>? loading;

  Future<List<MusicTrack>> batch() async {
    final keys = pending.take(50).toList();
    final tracks = await api.queueTracks(keys);
    pending.removeRange(0, keys.length);
    return tracks;
  }
}

/// Signed stream URLs never enter media metadata or the saved queue.
class MusicAudioHandler extends BaseAudioHandler with ChangeNotifier {
  MusicAudioHandler(
    this._streams, {
    MusicDownload? Function(String id)? offline,
    Future<void>? downloadsReady,
    this.onPlayModeRequest,
    this.onListened,
  }) : _offline = offline ?? _none,
       _downloadsReady = downloadsReady;
  final Future<void>? _downloadsReady;
  final MusicStreamRepository _streams;

  final Future<void> Function(MusicPlayMode)? onPlayModeRequest;

  /// Called with a song's id each time a round of it counts as heard.
  final void Function(String id)? onListened;
  final _tally = ListenTally();
  final _playedIds = <String>[];
  List<String> get playedIds => List.unmodifiable(_playedIds);
  List<MusicTrack> get played {
    final byId = {for (final track in _tracks) track.id: track};
    return [
      for (final id in _playedIds)
        if (id != current?.id) ?byId[id],
    ];
  }

  bool _fromReplay = false;
  bool get fromReplay => _fromReplay;

  /// Why the song that is on stopped, null while all is well.
  String? failure;

  /// The [failure] that trying again cannot help.
  static const noSource = '这首歌暂无可播音源';

  /// A saved copy of a song, played instead of its stream.
  final MusicDownload? Function(String id) _offline;
  static MusicDownload? _none(String _) => null;
  audio.AudioPlayer? _engine;
  audio.AudioPlayer get _player => _engine!;
  final _windowsLevel = WindowsMusicLevel();
  Timer? _peakTimer;
  int _levelRevision = 0;
  Future<void>? _ready;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  List<MusicTrack> _tracks = [];
  List<MusicTrack> get tracks => UnmodifiableListView(_tracks);
  int _index = -1;
  int get index => _index;
  MusicTrack? get current =>
      _index >= 0 && _index < _tracks.length ? _tracks[_index] : null;
  bool get playing => _engine?.playing ?? false;

  /// Where the song is. A replay crossing video parts counts as one song.
  Duration get position =>
      _resumeAt ??
      _seekingTo ??
      _songPosition(_engine?.position ?? Duration.zero);

  /// Where a load or a seek across parts is headed, until the player
  /// reports from there. A load that failed leaves it, as where the song
  /// broke off.
  Duration? _seekingTo;

  Duration _songPosition(Duration local) {
    final index = _engine?.playbackEvent.currentIndex ?? 0;
    return _active?.songPosition(index, local) ?? local;
  }

  /// [position] for what draws it. It moves several times a second, so it
  /// stays out of this object's own notifications.
  ValueListenable<Duration> get positionListenable => _position;
  final _position = ValueNotifier(Duration.zero);

  /// Where the current song starts when 播放 next opens it: set for a queue
  /// put back from the last run, and for the song a sleep timer stopped
  /// before. Null while a song is open.
  Duration? _resumeAt;

  /// Set when the sleep timer runs out while a song is still loading, so
  /// that load opens it paused instead of playing.
  bool _holdPlay = false;

  /// Whether the load under way plays its song once open.
  bool _loadPlays = false;

  /// Changes whenever the songs in the queue change, for whoever keeps it.
  int queueRevision = 0;

  /// The sources the current song can be played from, in the order tried.
  List<MusicSourceKind> get sources => _sources;
  List<MusicSourceKind> _sources = const [];
  MusicSource? _active;

  /// The key of the source last opened or asked for, which stays once none
  /// is left to try.
  String? _tried;

  /// How long a NetEase stream that should be heard may bring nothing, and
  /// how long it may take in all, before another source takes over. Both as
  /// on the web radio.
  static const _stallLimit = Duration(seconds: 6);
  static const _waitLimit = Duration(seconds: 18);
  Timer? _stallTimer;

  /// The NetEase source that wait is for, null for any other and when the
  /// song has nothing else to go to.
  MusicSource? _replaceable;

  /// The keys of the sources that ran out of time since the song was opened.
  /// They come after the rest, and are waited for from then on.
  final _stalled = <String>{};

  /// How far past the position the player has audio, and whether that grew
  /// since the timer last looked.
  Duration _ahead = Duration.zero;
  bool _receiving = false;

  /// Completed with an error to give up on the source being opened.
  Completer<Duration?>? _opening;

  /// The load the player is still busy with, given up on or not.
  Future<Duration?>? _playerLoad;

  void _resetSource() {
    _levelRevision++;
    _peakTimer?.cancel();
    _windowsLevel.reset();
    _active = null;
    _tried = null;
    _seekingTo = null;
    _sources = const [];
    _stopWaiting();
    _abandonOpening();
  }

  void _stopWaiting() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _abandonOpening() {
    _replaceable = null;
    _opening?.completeError(audio.PlayerInterruptedException(null));
    _opening = null;
  }

  /// Whether the source that can be replaced should be heard now but has too
  /// little to play.
  bool get _waiting =>
      _replaceable != null &&
      (_loading ? _loadPlays && !_holdPlay : playing) &&
      switch (_player.processingState) {
        audio.ProcessingState.loading ||
        audio.ProcessingState.buffering => true,
        _ => false,
      };

  void _watchStall(audio.PlaybackEvent event) {
    var ahead = event.bufferedPosition - event.updatePosition;
    if (ahead.isNegative) ahead = Duration.zero;
    if (ahead > _ahead) _receiving = true;
    _ahead = ahead;
    if (!_waiting) return _stopWaiting();
    if (_stallTimer != null) return;
    _receiving = false;
    _stallTimer = Timer.periodic(_stallLimit, (timer) {
      if (_receiving && _stallLimit * timer.tick < _waitLimit) {
        _receiving = false;
        return;
      }
      _stopWaiting();
      // The sleep timer can hold a song back without the player saying so.
      if (!_waiting) return;
      _stalled.add(_replaceable!.key);
      if (_loading) {
        _abandonOpening();
      } else {
        unawaited(_recover(stalled: true));
      }
    });
  }

  /// The source the current song is playing from.
  MusicSourceKind? get source => _active?.kind;

  /// The same source by the name feedback gives it, or the last one to fail
  /// when none plays.
  String? get sourceKey => _active?.key ?? _tried;

  /// How long the open audio really is, unlike [duration], which prefers the
  /// catalogue. Null while none is open.
  Duration? get playerDuration => switch (_active) {
    null => null,
    MusicSource(:final parts, :final duration) when parts.isNotEmpty =>
      duration,
    _ => _engine?.duration,
  };

  /// Plays the current song from [kind] instead, from the same point.
  Future<void> useSource(MusicSourceKind kind) async {
    if (_loading || kind == source || !sources.contains(kind)) return;
    await _load(at: position, resume: playing, preferred: kind);
  }

  /// Where the playing audio's lyrics times come from: the lyrics source to
  /// ask for and how far into that audio the song starts. Null when no
  /// song is open.
  ({String? source, Duration start})? get lyricsTiming => _active?.lyricsTiming;

  /// For a replay crossing video parts, the parts in the order they play:
  /// each maps lyrics times into its stretch of the song, as [lyricsTiming]
  /// does for the first. Null for every other source.
  List<MusicSource>? get replayParts => switch (_active?.parts) {
    final parts? when parts.isNotEmpty => parts,
    _ => null,
  };

  /// When the sleep timer pauses playback, or, with [sleepAfterSong], the
  /// end of the current song. For this run only.
  DateTime? get sleepAt => _sleepAt;
  DateTime? _sleepAt;
  bool get sleepAfterSong => _sleepAfterSong;
  bool _sleepAfterSong = false;
  Timer? _sleepTimer;

  /// Pauses after [after], or at the end of this song with [afterSong];
  /// neither turns the timer off.
  void setSleepTimer(Duration? after, {bool afterSong = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = after == null ? null : DateTime.now().add(after);
    _sleepAfterSong = after == null && afterSong;
    if (after != null) {
      _sleepTimer = Timer(after, () {
        _sleepTimer = null;
        _sleepAt = null;
        if (_loading) _holdPlay = true;
        unawaited(pause());
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Duration get duration {
    if (_active?.duration case final length?) return length;
    final length = current?.duration ?? Duration.zero;
    return length > Duration.zero ? length : _engine?.duration ?? Duration.zero;
  }

  bool get loading => _loading;
  bool _loading = false;
  bool _recovering = false;
  bool _retried = false;
  bool _loudness = true;
  double _gain = 0;
  static const _levelling = MethodChannel('asasfans.next/music_loudness');
  double _volume = .6;
  int _generation = 0;
  bool _disposed = false;

  /// The latest notice for the user, and a serial that changes with each
  /// one, so the same words twice in a row still show twice.
  String? message;
  int messageSerial = 0;
  void _say(String text) {
    message = text;
    messageSerial++;
    notifyListeners();
  }

  /// Most songs a queue holds: the platform media session copies the whole
  /// queue across processes, and the catalogue has thousands.
  static const maxQueue = 200;
  MusicPlayMode _playMode = MusicPlayMode.list;
  MusicPlayMode get playMode => _playMode;
  MusicListEnd _listEnd = MusicListEnd.loop;
  MusicListEnd get listEnd => _listEnd;
  MusicSourcePreference _preference = MusicSourcePreference.lyrics;
  final _shuffleBag = <String>[];

  _Catalog? _catalog;
  int _catalogRequest = 0;

  Future<void> playCatalog(
    AsfmApi api,
    MusicSongQuery query, {
    MusicPlayMode? mode,
    String? start,
  }) async {
    final request = ++_catalogRequest;
    try {
      final ids = await api.songQueue(query);
      if (request != _catalogRequest) return;
      final chosen = mode ?? playMode;
      final order = _Catalog(api, ids, chosen, start: start);
      final items = await order.batch();
      if (request != _catalogRequest) return;
      if (items.isEmpty) {
        _say('当前筛选下没有可播放的曲目');
        return;
      }
      if (chosen != playMode) {
        _playMode = chosen;
        unawaited(onPlayModeRequest?.call(chosen));
      }
      final started = playTracks(items);
      _catalog = order;
      await started;
    } on Object {
      if (request == _catalogRequest) _say('曲库播放列表加载失败，请重试');
    }
  }

  Future<void> _refill(_Catalog order) => order.loading ??= () async {
    try {
      final items = await order.batch();
      if (_catalog != order) return;
      final offset = math.max(0, _index - 50);
      _tracks.removeRange(0, offset);
      _index -= offset;
      final present = _tracks.map((t) => t.id).toSet();
      _tracks.addAll(
        items.where((t) => present.add(t.id)).take(maxQueue - _tracks.length),
      );
      _publishQueue();
    } on Object {
      if (_catalog == order) _say('后续曲目加载失败，请重试');
    } finally {
      order.loading = null;
    }
  }();

  void _prefetchCatalog() {
    final order = _catalog;
    if (order != null &&
        order.pending.isNotEmpty &&
        _tracks.length - _index <= 10) {
      unawaited(_refill(order));
    }
  }

  void setPlayMode(MusicPlayMode mode) {
    if (mode == _playMode) return;
    final order = _catalog;
    final track = current;
    final reorder =
        (mode == MusicPlayMode.shuffle) != (_playMode == MusicPlayMode.shuffle);
    _playMode = mode;
    if (reorder && order != null && track != null) {
      _catalog = _Catalog(order.api, order.ids, mode, start: track.id)
        ..pending.remove(track.id);
      _tracks = [track];
      _index = 0;
      _publishQueue();
      _prefetchCatalog();
    } else {
      _publish();
    }
  }

  void setListEnd(MusicListEnd value) {
    _listEnd = value;
    _publish();
  }

  void setSourcePreference(MusicSourcePreference value) => _preference = value;

  bool get hasNext => tracks.length > 1 || (_catalog?.ids.length ?? 0) > 1;
  bool get hasPrevious => tracks.length > 1;

  int _nextIndex() {
    if (_catalog != null || playMode != MusicPlayMode.shuffle || !hasNext) {
      return (_index + 1) % _tracks.length;
    }
    final others = _tracks.map((t) => t.id).toSet()..remove(current!.id);
    _shuffleBag.removeWhere((id) => !others.contains(id));
    if (_shuffleBag.isEmpty) {
      _shuffleBag.addAll(others);
      _shuffleBag.shuffle();
    }
    final id = _shuffleBag.removeLast();
    return _tracks.indexWhere((t) => t.id == id);
  }

  Future<void> _initialize() async {
    _initFailed = false;
    try {
      if (_engine == null) {
        if (Platform.isWindows) {
          JustAudioMediaKit.ensureInitialized(linux: false, windows: true);
        }
        _engine = audio.AudioPlayer();
        _subscriptions.add(
          _player.playbackEventStream.listen((event) {
            // Android gives an older position with an error.
            if (event.errorCode != null &&
                event.processingState == audio.ProcessingState.idle) {
              _seekingTo ??= _position.value;
            }
            _watchStall(event);
            _publish();
          }),
        );
        _subscriptions.add(
          _player.playingStream.listen((playing) {
            final song = current;
            if (song != null &&
                !_loading &&
                _resumeAt == null &&
                _seekingTo == null) {
              if (!playing) {
                _heard(song, _tally.pause(song.id, position));
              } else if (_player.processingState ==
                  audio.ProcessingState.ready) {
                // Where playing starts counts from, not the next tick.
                _heard(song, _tally.progress(song.id, position));
              }
            }
            _publish();
          }),
        );
        _subscriptions.add(
          _player.positionStream.listen((_) {
            final at = position;
            _position.value = at;
            final song = current;
            if (song != null &&
                !_loading &&
                _resumeAt == null &&
                _seekingTo == null &&
                _player.playing &&
                _player.processingState == audio.ProcessingState.ready) {
              _heard(song, _tally.progress(song.id, at));
            }
          }),
        );
        _subscriptions.add(
          _player.processingStateStream.listen((state) {
            if (state == audio.ProcessingState.completed && !_loading) {
              unawaited(_completed());
            }
          }),
        );
        _subscriptions.add(
          _player.errorStream.listen((_) {
            // On Windows a load that fails says so here and never ends.
            if (_loading) {
              _abandonOpening();
            } else {
              unawaited(_recover());
            }
          }),
        );
      }
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      if (!Platform.isWindows) {
        await AudioService.init<MusicAudioHandler>(
          builder: () => this,
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'asasfans.music',
            androidNotificationChannelName: '电台播放',
            androidNotificationOngoing: false,
            androidStopForegroundOnPause: false,
          ),
        );
      }
      _subscriptions.add(
        session.becomingNoisyEventStream.listen((_) => unawaited(pause())),
      );
    } on Object {
      _initFailed = true;
      rethrow;
    }
  }

  bool _initFailed = false;

  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool shuffle = false,
    bool fromReplay = false,
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async {
    if (values.isEmpty) return;
    _catalogRequest++;
    _catalog = null;
    final ids = <String>{};
    final songs = values.where((song) => ids.add(song.id)).toList();
    final selected = values[start.clamp(0, values.length - 1)].id;
    if (shuffle) songs.shuffle();
    final from = shuffle ? 0 : songs.indexWhere((t) => t.id == selected);
    final window = songs.length <= maxQueue ? 0 : from;
    _tracks = songs.skip(window).take(maxQueue).toList();
    _index = from - window;
    _fromReplay = fromReplay;
    _shuffleBag.clear();
    _playedIds.clear();
    _resetSource();
    _tally.reset();
    failure = null;
    _publishQueue();
    await _load(at: at, preferred: source);
  }

  /// Puts back a queue from the last run, paused at [at]: no player, no
  /// stream and no media session until the user presses play. Does nothing
  /// once something has been queued in this run.
  void restore(
    List<MusicTrack> values, {
    required int index,
    List<String> played = const [],
    bool fromReplay = false,
    Duration at = Duration.zero,
  }) {
    // Any queue of this run, even one cleared since, wins over the file.
    if (queueRevision != 0 || values.isEmpty) return;
    final ids = <String>{};
    _tracks = values.where((t) => ids.add(t.id)).take(maxQueue).toList();
    _fromReplay = fromReplay;
    _playedIds.addAll(played.where(ids.contains).toSet());
    _index = _tracks.indexWhere(
      (t) => t.id == values[index.clamp(0, values.length - 1)].id,
    );
    if (_index < 0) _index = _tracks.length - 1;
    _resumeAt = at;
    mediaItem.add(_media(_tracks[_index]));
    _publishQueue();
  }

  /// Stops and empties the queue, which also puts the player away.
  Future<void> clear() async {
    _catalogRequest++;
    _catalog = null;
    _tracks = [];
    _shuffleBag.clear();
    _playedIds.clear();
    _tally.reset();
    failure = null;
    _index = -1;
    _resumeAt = null;
    await stop();
    mediaItem.add(null);
    _publishQueue();
  }

  /// Plays [track], skipping to it when queued and putting it after the
  /// current song otherwise; [at] and [source] start it from that point of
  /// that source, as 按这句换版本 does.
  Future<void> playPerformance(
    MusicTrack track, {
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async {
    if (_tracks.isEmpty) return playTracks([track], at: at, source: source);
    final index = _tracks.indexWhere((t) => t.id == track.id);
    if (index >= 0) return skipToQueueItem(index, at: at, source: source);
    if (_insert(track, _index + 1)) {
      await skipToQueueItem(_index + 1, at: at, source: source);
    }
  }

  Future<void> playNext(MusicTrack track) async {
    if (track.id == current?.id) return;
    final at = _tracks.indexWhere((t) => t.id == track.id);
    if (at >= 0) {
      moveInQueue(at, at < _index ? _index : _index + 1);
    } else {
      _insert(track, _index + 1);
    }
  }

  Future<void> addToQueue(MusicTrack track) async {
    if (!_tracks.any((t) => t.id == track.id)) _insert(track, _tracks.length);
  }

  bool _insert(MusicTrack track, int at) {
    if (_tracks.length >= maxQueue) {
      _say('队列已满（最多 $maxQueue 首）');
      return false;
    }
    _tracks.insert(at, track);
    if (_index < 0) {
      _index = 0;
      _resumeAt = Duration.zero;
      mediaItem.add(_media(track));
    }
    _publishQueue();
    return true;
  }

  void moveInQueue(int from, int to) {
    final count = _tracks.length;
    if (from == to || from < 0 || to < 0 || from >= count || to >= count) {
      return;
    }
    final selected = _tracks[_index];
    _tracks.insert(to, _tracks.removeAt(from));
    _index = _tracks.indexOf(selected);
    _publishQueue();
  }

  Future<void> removeTrack(int at) async {
    if (at < 0 || at >= _tracks.length) return;
    final wasCurrent = at == _index;
    // The song that takes over plays only if this one was playing, or
    // was about to once loaded.
    final resume = _loading ? _loadPlays && !_holdPlay : playing;
    final removed = _tracks.removeAt(at).id;
    _catalog?.ids.remove(removed);
    _playedIds.remove(removed);
    if (_tracks.isEmpty) {
      await clear();
      return;
    } else if (at < _index) {
      _index--;
    } else if (wasCurrent) {
      _index = math.min(at, _tracks.length - 1);
      failure = null;
      if (_resumeAt != null && !_loading) {
        // Nothing is open (a queue put back from the last run, or one
        // resting after the sleep timer): the next song waits the same way.
        _resumeAt = Duration.zero;
        mediaItem.add(_media(_tracks[_index]));
      } else {
        await _load(resume: resume);
      }
    }
    _publishQueue();
  }

  Future<void> retry() => _load();

  Future<void> _load({
    Duration at = Duration.zero,
    bool retry = false,
    bool resume = true,
    MusicSourceKind? preferred,
  }) async {
    final song = current;
    if (song == null) return;
    final generation = ++_generation;
    if (!retry) {
      _recovering = false;
      _retried = false;
      _stalled.clear();
    }
    failure = null;
    _resumeAt = null;
    _holdPlay = false;
    _loadPlays = resume;
    _resetSource();
    _seekingTo = at;
    _tally.jump();
    _loading = true;
    mediaItem.add(_media(song));
    _publish();
    final outcome = await _open(
      song,
      generation,
      preferred: preferred,
      at: at,
      resume: resume,
    );
    if (outcome == null || generation != _generation) return;
    _loading = false;
    if (outcome == _Open.playing) {
      _seekingTo = null;
      mediaItem.add(_media(song).copyWith(duration: duration));
      _holdPlay = false;
      _heard(song, _tally.progress(song.id, position));
    } else {
      failure = _initFailed
          ? '播放器初始化失败'
          : outcome == _Open.unavailable
          ? noSource
          : '音频加载失败，请重试或切换下一首';
      await _engine?.stop();
    }
    _publish();
  }

  /// Null when a newer load took over.
  Future<_Open?> _open(
    MusicTrack song,
    int generation, {
    required Duration at,
    required bool resume,
    required MusicSourceKind? preferred,
  }) async {
    bool stale() => generation != _generation || _disposed;
    try {
      _ready ??= _initialize();
      await _ready;
      if (stale()) return null;
      await _player.pause();
      await _downloadsReady;
    } on Object {
      if (_initFailed && !stale()) _ready = null;
      return stale() ? null : _Open.failed;
    }
    if (stale()) return null;

    Future<bool> open(
      Uri uri,
      double gain,
      MusicSource choice, {
      bool replaceable = false,
    }) async {
      audio.AudioSource clip(Uri uri, MusicSource part) =>
          part.start > Duration.zero || part.end != null
          ? audio.ClippingAudioSource(
              child: audio.AudioSource.uri(uri),
              start: part.start,
              end: part.end,
            )
          : audio.AudioSource.uri(uri);
      // A replay crossing video parts plays them in turn.
      final parts = choice.parts.isEmpty ? [choice] : choice.parts;
      final target = choice.locate(at);
      try {
        // just_audio holds a load back until the first one of its player ends.
        // One given up on or skipped is stopped with the player instead.
        if (_playerLoad != null) {
          await _player.stop();
          if (stale()) return false;
        }
        // just_audio_media_kit seeks to the clip start plus the position, but
        // opens a clip at the position alone.
        final seekAfterLoad =
            Platform.isWindows && parts[target.index].start > Duration.zero;
        _gain = gain.clamp(-14.0, 10.0);
        if (Platform.isAndroid) {
          // ExoPlayer decodes the first buffers during preparation.
          await _applyLoudness(choice);
          if (stale()) return false;
        }
        _stopWaiting();
        _replaceable = replaceable ? choice : null;
        final opening = _opening = Completer();
        late final Future<Duration?> load;
        load = _playerLoad = _player
            .setAudioSources(
              [
                for (final part in parts)
                  clip(choice.parts.isEmpty ? uri : part.uri!, part),
              ],
              initialIndex: target.index,
              initialPosition: seekAfterLoad ? null : target.local,
            )
            .whenComplete(() {
              if (_playerLoad == load) _playerLoad = null;
            });
        await Future.any([load, opening.future]);
        if (stale()) return false;
        if (seekAfterLoad && target.local > Duration.zero) {
          await _player.seek(target.local);
          if (stale()) return false;
        }
        await _applyLoudness(choice);
        if (stale()) return false;
        _active = choice;
        if (resume && !_holdPlay) {
          unawaited(
            _player.play().catchError((Object _) {
              if (!stale() && !_loading) unawaited(_recover());
            }),
          );
        }
        return true;
      } on Object {
        return false;
      }
    }

    final next = _tracks
        .skip(_index + 1)
        .take(2)
        .map((t) => t.id)
        .where((id) => _offline(id) == null)
        .toList();
    var failed = false;
    final saved = _offline(song.id);
    if (saved != null &&
        (preferred == null || preferred == saved.source.kind)) {
      _tried = saved.source.key;
      if (await open(Uri.file(saved.path), saved.gain, saved.source)) {
        _sources = List.unmodifiable({
          saved.source.kind,
          for (final s in _streams.seenSources(song.id)) s.kind,
        });
        if (next.isNotEmpty) unawaited(_prefetch(next));
        return _Open.playing;
      }
      if (stale()) return null;
      failed = true;
    }

    final List<MusicSource> choices;
    try {
      final pending = _streams.sources(song.id);
      if (next.isNotEmpty) unawaited(_prefetch(next));
      choices = await _streams.playbackSources(
        song.id,
        await pending,
        _preference,
        fromReplay: fromReplay,
      );
    } on Object {
      return stale() ? null : _Open.failed;
    }
    if (stale()) return null;
    _sources = List.unmodifiable({
      for (final s in choices) s.kind,
      ?saved?.source.kind,
    });
    final chosen = choices.where((s) => s.kind == preferred);
    final copies = choices.where(
      (s) => s.origin != null && s.origin!.kind == preferred,
    );
    final others = choices.where((s) => s.kind != preferred);
    bool fresh(MusicSource s) => s.relayed || !_stalled.contains(s.key);
    // Playback that broke off goes on from a recording's AS CDN copy, or from
    // another source when the copy broke; the broken one is tried last. So is
    // one that ran out of time.
    final moveOn =
        !chosen.every(fresh) ||
        _retried && (preferred == MusicSourceKind.cdn || copies.isNotEmpty);
    final ordered = {
      if (!moveOn) ...chosen,
      ...copies,
      ...chosen.where((s) => s.relayed),
      ...others.where(fresh),
      ...others,
      ...chosen,
    }.toList();
    for (var i = 0; i < ordered.length; i++) {
      final choice = ordered[i];
      _tried = choice.key;
      final replaceable =
          choice.neteaseId != null &&
          !choice.relayed &&
          fresh(choice) &&
          ordered.skip(i + 1).any(fresh);
      final MusicStream? stream;
      try {
        stream = await _streams.resolveSource(choice);
      } on Object {
        if (stale()) return null;
        failed = true;
        continue;
      }
      if (stale()) return null;
      if (stream == null) continue;
      final uri =
          choice.kind == MusicSourceKind.bilibili &&
              _sources.contains(MusicSourceKind.cdn)
          ? stream.uri.replace(
              queryParameters: {...stream.uri.queryParameters, 'origin': '1'},
            )
          : stream.uri;
      if (await open(uri, stream.gain, choice, replaceable: replaceable)) {
        return _Open.playing;
      }
      if (stale()) return null;
      failed = true;
      if (replaceable && !fresh(choice)) ordered.add(choice);
      if (choice.neteaseId case final key?) _streams.invalidate(key);
    }
    return failed ? _Open.failed : _Open.unavailable;
  }

  Future<void> _prefetch(List<String> ids) async {
    try {
      final upcoming = await Future.wait(ids.map(_streams.sources));
      await _streams.prefetch([
        for (final choices in upcoming) ?choices.firstOrNull?.neteaseId,
      ]);
    } on Object {
      // The current song can play independently of the next request.
    }
  }

  /// Goes on from the same point after playback broke off, or with another
  /// source when this one [stalled].
  Future<void> _recover({bool stalled = false}) async {
    if (_recovering || current == null || failure != null) return;
    _recovering = true;
    // NetEase breaking off again after a new address is as good as stalled.
    if (_active case final active?
        when _retried && active.neteaseId != null && !active.relayed) {
      stalled = _stalled.add(active.key) || stalled;
    }
    try {
      if (_retried && !stalled) {
        failure = '音频加载失败，请重试或切换下一首';
        await _engine?.stop();
      } else {
        // The source that takes over from a stalled one gets its own retry.
        _retried = !stalled;
        final at = position;
        final resume = _player.playing;
        if (_active?.neteaseId case final key?) _streams.invalidate(key);
        await _load(at: at, retry: true, resume: resume, preferred: source);
      }
    } finally {
      _recovering = false;
      _publish();
    }
  }

  void _heard(MusicTrack song, bool counted) {
    if (counted) onListened?.call(song.id);
  }

  /// Someone else listens now: the round under way starts over for them.
  void restartListening() => _tally.reset();

  Future<void> _completed() async {
    final song = current;
    if (song == null) return;
    _heard(
      song,
      _tally.finish(
        song.id,
        position,
        _active?.duration ?? _player.duration ?? song.duration,
      ),
    );
    final repeat = playMode == MusicPlayMode.one || !hasNext;
    final end =
        !repeat &&
        playMode == MusicPlayMode.list &&
        _index == _tracks.length - 1 &&
        (_catalog?.pending.isEmpty ?? true) &&
        listEnd == MusicListEnd.stop;
    if (_sleepAfterSong) {
      _sleepAfterSong = false;
      if (!repeat && !end) _index = _nextIndex();
      _resetSource();
      _resumeAt = Duration.zero;
      mediaItem.add(_media(current!));
      await _engine?.stop();
      _publish();
    } else if (repeat || end) {
      if (end) await pause();
      await seek(Duration.zero);
      if (repeat) await play();
    } else {
      await skipToNext();
    }
  }

  Future<void> setLoudnessEnabled(bool enabled) async {
    _loudness = enabled;
    await _applyLoudness();
  }

  Future<void> setVolume(double volume) async {
    _volume = volume;
    await _applyLoudness();
  }

  /// Silenced for this run only; the volume setting stays as it is.
  bool get muted => _muted;
  bool _muted = false;
  Future<void> setMuted(bool value) async {
    _muted = value;
    _publish();
    await _applyLoudness();
  }

  /// [_open] calls this with the source it opens, before it is [_active].
  Future<void> _applyLoudness([MusicSource? opening]) async {
    final choice = opening ?? _active;
    if (_engine == null || choice == null) return;
    final revision = ++_levelRevision;
    final range = !_loudness
        ? 0
        : choice.kind == MusicSourceKind.netease ||
              choice.kind == MusicSourceKind.studio
        ? 4
        : 10;
    final gain = _loudness ? _gain : 0.0;
    final volume = _muted ? 0.0 : _volume;
    final level = musicVolume(gain, volume: volume);
    if (Platform.isWindows) {
      _peakTimer?.cancel();
      if (!_loudness) _windowsLevel.reset();
      await _player.setVolume(_windowsLevel.volume(volume, gain));
      if (revision != _levelRevision || range == 0 || volume == 0) return;
      var reading = false;
      _peakTimer = Timer.periodic(const Duration(seconds: 1) ~/ 20, (_) async {
        if (!playing || _loading || reading) return;
        reading = true;
        try {
          final peak = await _levelling.invokeMethod<double>('peak');
          if (peak == null || revision != _levelRevision || !playing) return;
          final before = _windowsLevel.volume(volume, gain);
          _windowsLevel.sample(peak, volume, range);
          final next = _windowsLevel.volume(volume, gain);
          if (next != before) await _player.setVolume(next);
        } finally {
          reading = false;
        }
      });
      return;
    }
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      await _levelling.invokeMethod<void>('configure', {
        'gain': gain,
        'range': range,
        'boost': math.max(1.0, level),
        'generation': _generation,
      });
      if (revision != _levelRevision) return;
    }
    await _player.setVolume(Platform.isAndroid ? math.min(1.0, level) : level);
  }

  @override
  Future<void> play() async {
    if (current == null || _loading) return;
    if (failure != null) return retry();
    if (_engine == null ||
        _player.processingState == audio.ProcessingState.idle) {
      final at = _resumeAt ?? Duration.zero;
      _resumeAt = null;
      await _load(at: at);
      return;
    }
    if (_player.processingState == audio.ProcessingState.completed) {
      await seek(Duration.zero);
    }
    unawaited(
      _player.play().catchError((Object _) {
        if (!_loading) unawaited(_recover());
      }),
    );
  }

  @override
  Future<void> pause() async {
    await _engine?.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    _tally.jump();
    if (current != null && (_engine == null || _resumeAt != null)) {
      _resumeAt = position;
      _publish();
      return;
    }
    final active = _active;
    if (active == null || active.parts.isEmpty) {
      if (failure != null) _seekingTo = null;
      await _engine?.seek(position);
      return;
    }
    final target = active.locate(position);
    // just_audio reports the new time within the old part until the player
    // has moved to the new one.
    final at = active.songPosition(target.index, target.local);
    _seekingTo = at;
    _publish();
    try {
      await _player.seek(target.local, index: target.index);
    } finally {
      if (_active == active && _seekingTo == at) {
        _seekingTo = null;
        _publish();
      }
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_tracks.isEmpty) return;
    var order = _catalog;
    if (order != null && _index == _tracks.length - 1 && order.ids.length > 1) {
      final track = current!;
      if (order.pending.isEmpty) {
        order = _Catalog(order.api, order.ids, playMode);
        if (order.pending.first == track.id) {
          order.pending.add(order.pending.removeAt(0));
        }
        _catalog = order;
        _tracks = [track];
        _index = 0;
      }
      await _refill(order);
      if (_catalog != order ||
          current != track ||
          _index + 1 >= _tracks.length) {
        return;
      }
    }
    await skipToQueueItem(_nextIndex());
  }

  @override
  Future<void> skipToPrevious() async {
    if (_tracks.isNotEmpty) {
      await skipToQueueItem((_index - 1) % _tracks.length);
    }
  }

  @override
  Future<void> skipToQueueItem(
    int index, {
    Duration at = Duration.zero,
    MusicSourceKind? source,
  }) async {
    if (index < 0 || index >= _tracks.length) return;
    _index = index;
    _prefetchCatalog();
    _tally.reset();
    await _load(at: at, preferred: source);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    if (repeatMode == AudioServiceRepeatMode.one) {
      await onPlayModeRequest?.call(MusicPlayMode.one);
    } else if (playMode == MusicPlayMode.one &&
        (repeatMode == AudioServiceRepeatMode.none ||
            repeatMode == AudioServiceRepeatMode.all)) {
      await onPlayModeRequest?.call(MusicPlayMode.list);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    if (shuffleMode != AudioServiceShuffleMode.none) {
      await onPlayModeRequest?.call(MusicPlayMode.shuffle);
    } else if (playMode == MusicPlayMode.shuffle) {
      await onPlayModeRequest?.call(MusicPlayMode.list);
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    _resetSource();
    _loading = false;
    await _engine?.stop();
    await super.stop();
    _publish();
  }

  MediaItem _media(MusicTrack track) => MediaItem(
    id: track.id,
    title: track.title,
    artist: track.singers,
    album: track.dateLabel,
    artUri: switch (musicImageUrl(
      cover: track.cover,
      frame: track.frame,
      pixels: 600,
    )) {
      final url? => Uri.parse(url),
      null => null,
    },
    duration: track.duration,
    displaySubtitle: [
      track.singers,
      track.dateLabel,
    ].where((s) => s.isNotEmpty).join(' · '),
  );
  void _publishQueue() {
    queueRevision++;
    queue.add(_tracks.map(_media).toList());
    _publish();
  }

  void _publish() {
    if (_disposed) return;
    final id = current?.id;
    if (playing &&
        !_loading &&
        _active != null &&
        id != null &&
        _playedIds.firstOrNull != id) {
      _playedIds.remove(id);
      _playedIds.insert(0, id);
      queueRevision++;
    }
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.setShuffleMode,
          MediaAction.setRepeatMode,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _loading
            ? AudioProcessingState.loading
            : switch (_engine?.processingState ?? audio.ProcessingState.idle) {
                audio.ProcessingState.idle => AudioProcessingState.idle,
                audio.ProcessingState.loading => AudioProcessingState.loading,
                audio.ProcessingState.buffering =>
                  AudioProcessingState.buffering,
                audio.ProcessingState.ready => AudioProcessingState.ready,
                audio.ProcessingState.completed =>
                  AudioProcessingState.completed,
              },
        playing: playing,
        updatePosition: position,
        bufferedPosition: _songPosition(
          _engine?.bufferedPosition ?? Duration.zero,
        ),
        repeatMode: playMode == MusicPlayMode.one
            ? AudioServiceRepeatMode.one
            : AudioServiceRepeatMode.none,
        shuffleMode: playMode == MusicPlayMode.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        queueIndex: _index < 0 ? null : _index,
      ),
    );
    _position.value = position;
    // Engine events also report the position (on Windows each one does) and
    // how much is buffered; only a change to what listeners show is told.
    if (_shown != _told) notifyListeners();
  }

  /// What listeners show, apart from [message].
  Object get _shown => (
    current,
    _index,
    _tracks.length,
    queueRevision,
    playing,
    _loading,
    duration,
    source,
    lyricsTiming,
    replayParts,
    playMode,
    listEnd,
    failure,
    _sleepAt,
    _sleepAfterSong,
    _muted,
  );

  /// [_shown] as listeners were last told of it.
  Object? _told;

  @override
  void notifyListeners() {
    _told = _shown;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _catalogRequest++;
    _catalog = null;
    _generation++;
    _sleepTimer?.cancel();
    _stallTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _peakTimer?.cancel();
    _levelRevision++;
    unawaited(_engine?.dispose());
    _position.dispose();
    super.dispose();
  }
}

enum _Open { playing, unavailable, failed }
