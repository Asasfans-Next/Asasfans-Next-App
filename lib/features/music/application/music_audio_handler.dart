import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import '../data/asfm_api.dart';
import '../data/music_download_store.dart';
import '../data/music_stream_repository.dart';
import '../domain/music_track.dart';

/// A runtime-only queue. Signed stream URLs never enter media metadata or disk.
class MusicAudioHandler extends BaseAudioHandler with ChangeNotifier {
  MusicAudioHandler(
    this._streams, {
    MusicDownload? Function(String id)? offline,
    Future<void>? downloadsReady,
    this.onPlay,
  }) : _offline = offline ?? _none,
       _downloadsReady = downloadsReady;
  final Future<void>? _downloadsReady;
  final MusicStreamRepository _streams;

  /// Told of each song once a second of it has really played: once per
  /// load, not again for a reload after a fault, a pause or a seek. The
  /// engine says it is playing before the audio session is granted, so its
  /// position moving is the evidence, not that flag.
  final void Function(MusicTrack track)? onPlay;
  String? _playedId;

  /// The song the engine has open, from a load's success until the next
  /// load starts; [current] moves ahead of it while a new song opens.
  MusicTrack? _opened;

  /// Where [_opened] started, or was last moved to before it counted.
  Duration _openedFrom = Duration.zero;

  /// A saved copy of a song, played instead of its stream.
  final MusicDownload? Function(String id) _offline;
  static MusicDownload? _none(String _) => null;
  audio.AudioPlayer? _engine;
  audio.AudioPlayer get _player => _engine!;
  audio.AndroidLoudnessEnhancer? _enhancer;
  Future<void>? _ready;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  List<MusicTrack> _tracks = [];
  List<MusicTrack> get tracks => UnmodifiableListView(_tracks);
  int _index = -1;
  int get index => _index;
  MusicTrack? get current =>
      _index >= 0 && _index < _tracks.length ? _tracks[_index] : null;
  bool get playing => _engine?.playing ?? false;
  Duration get position => _resumeAt ?? _engine?.position ?? Duration.zero;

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

  void _resetSource() {
    _active = null;
    _sources = const [];
    _opened = null;
  }

  /// The source the current song is playing from.
  MusicSourceKind? get source => _active?.kind;

  /// Plays the current song from [kind] instead, from the same point.
  Future<void> useSource(MusicSourceKind kind) async {
    if (_loading || kind == source || !sources.contains(kind)) return;
    await _load(at: position, resume: playing, preferred: kind);
  }

  /// Where the playing audio's lyrics times come from: the lyrics source to
  /// ask for and how far into that audio the song starts. Null when no
  /// song is open.
  ({String source, Duration start})? get lyricsTiming => _active?.lyricsTiming;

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
    final clip = _active;
    if (clip != null && clip.end != null) return clip.end! - clip.start;
    final length = current?.duration ?? Duration.zero;
    return length > Duration.zero ? length : _engine?.duration ?? Duration.zero;
  }

  bool get loading => _loading;
  bool _loading = false;
  bool _recovering = false;
  bool _retried = false;
  bool _loudness = true;
  double _gain = 0;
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
  AudioServiceRepeatMode _repeat = AudioServiceRepeatMode.none;
  AudioServiceRepeatMode get repeat => _repeat;
  bool _shuffled = false;
  bool get shuffled => _shuffled;
  List<int> _order = [];
  List<int> get playOrder => _shuffled
      ? List.unmodifiable(_order)
      : List.generate(tracks.length, (i) => i);

  void _shuffleOrder() {
    _order = List.generate(_tracks.length, (i) => i)..remove(_index);
    _order.shuffle();
    if (_index >= 0) _order.insert(0, _index);
  }

  /// Whether [skipToNext] has a song to go to.
  bool get hasNext {
    final order = playOrder;
    final at = order.indexOf(index);
    return (at >= 0 && at + 1 < order.length) ||
        (repeat == AudioServiceRepeatMode.all && tracks.isNotEmpty);
  }

  int? get _nextIndex {
    final order = playOrder;
    final at = order.indexOf(_index) + 1;
    return at < order.length ? order[at] : null;
  }

  Future<void> _initialize() async {
    try {
      if (Platform.isWindows) {
        JustAudioMediaKit.ensureInitialized(linux: false, windows: true);
      }
      _enhancer = Platform.isAndroid ? audio.AndroidLoudnessEnhancer() : null;
      _engine = audio.AudioPlayer(
        audioPipeline: audio.AudioPipeline(androidAudioEffects: [?_enhancer]),
      );
      _subscriptions.add(_player.playbackEventStream.listen((_) => _publish()));
      _subscriptions.add(_player.playingStream.listen((_) => _publish()));
      _subscriptions.add(
        _player.positionStream.listen((position) {
          _notePlayed(position);
          _position.value = this.position;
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
          if (!_loading) unawaited(_recover());
        }),
      );
      if (!Platform.isWindows) {
        await AudioService.init<MusicAudioHandler>(
          builder: () => this,
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'asasfans.music',
            androidNotificationChannelName: '歌回播放',
            androidNotificationOngoing: false,
            androidStopForegroundOnPause: false,
          ),
        );
      }
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _subscriptions.add(
        session.becomingNoisyEventStream.listen((_) => unawaited(pause())),
      );
    } on Object {
      _initFailed = true;
      rethrow;
    }
  }

  bool _initFailed = false;

  /// Plays [values] from [start]. A short list such as a day is queued
  /// whole, so 上一首 reaches the songs before; a long one is cut to the next
  /// [maxQueue] songs from the one chosen. Explicit [shuffle] samples the
  /// whole list; otherwise the current shuffle mode stays in effect.
  Future<void> playTracks(
    List<MusicTrack> values, {
    int start = 0,
    bool? shuffle,
  }) async {
    if (values.isEmpty) return;
    if (shuffle != null) _shuffled = shuffle;
    if (shuffle == true) {
      // Sample the whole filtered list before applying the queue limit.
      final candidates = List.generate(values.length, (i) => i)..shuffle();
      final chosen = candidates.take(maxQueue).toList();
      final first = chosen.first;
      chosen.sort();
      _tracks = [for (final i in chosen) values[i]];
      _index = chosen.indexOf(first);
    } else {
      final from = start.clamp(0, values.length - 1);
      final window = values.length <= maxQueue ? 0 : from;
      _tracks = values.skip(window).take(maxQueue).toList();
      _index = from - window;
    }
    if (_shuffled) _shuffleOrder();
    _publishQueue();
    await _load();
  }

  /// Puts back a queue from the last run, paused at [at]: no player, no
  /// stream and no media session until the user presses play. Does nothing
  /// once something has been queued in this run.
  void restore(
    List<MusicTrack> values, {
    required int index,
    Duration at = Duration.zero,
  }) {
    // Any queue of this run, even one cleared since, wins over the file.
    if (queueRevision != 0 || values.isEmpty) return;
    _tracks = values.take(maxQueue).toList();
    _index = index.clamp(0, _tracks.length - 1);
    _resumeAt = at;
    mediaItem.add(_media(_tracks[_index]));
    _publishQueue();
  }

  /// Stops and empties the queue, which also puts the player away.
  Future<void> clear() async {
    _tracks = [];
    _order = [];
    _index = -1;
    _resumeAt = null;
    await stop();
    mediaItem.add(null);
    _publishQueue();
  }

  Future<void> enqueue(MusicTrack track, {bool next = false}) async {
    if (_tracks.length >= maxQueue) {
      _say('队列已满（最多 $maxQueue 首）');
      return;
    }
    if (_tracks.isEmpty) {
      await playTracks([track]);
      return;
    }
    final insert = next ? _index + 1 : _tracks.length;
    _tracks.insert(insert, track);
    if (_shuffled) {
      _order = [for (final i in _order) i >= insert ? i + 1 : i];
      _order.insert(next ? _order.indexOf(_index) + 1 : _order.length, insert);
    }
    _publishQueue();
    _say(next ? '已设为下一首' : '已加入队列');
  }

  /// Moves the song at [from] in the play order to [to], the place it ends
  /// up at. With shuffle on, only the shuffled order changes, so turning it
  /// off still gives back the queue as it was.
  void moveInQueue(int from, int to) {
    final count = _tracks.length;
    if (from == to || from < 0 || to < 0 || from >= count || to >= count) {
      return;
    }
    if (_shuffled) {
      _order.insert(to, _order.removeAt(from));
    } else {
      _tracks.insert(to, _tracks.removeAt(from));
      if (_index == from) {
        _index = to;
      } else if (from < _index && to >= _index) {
        _index--;
      } else if (from > _index && to <= _index) {
        _index++;
      }
    }
    _publishQueue();
  }

  Future<void> removeTrack(int at) async {
    if (at < 0 || at >= _tracks.length) return;
    final wasCurrent = at == _index;
    // The song that takes over plays only if this one was playing, or
    // was about to once loaded.
    final resume = _loading ? _loadPlays && !_holdPlay : playing;
    final order = playOrder;
    final position = order.indexOf(at);
    final successor = wasCurrent && order.length > 1
        ? order[position + 1 < order.length ? position + 1 : position - 1]
        : _index;
    _tracks.removeAt(at);
    if (_shuffled) {
      _order = [
        for (final i in _order)
          if (i != at) i > at ? i - 1 : i,
      ];
    }
    if (_tracks.isEmpty) {
      _index = -1;
      await stop();
      mediaItem.add(null);
    } else if (at < _index) {
      _index--;
    } else if (wasCurrent) {
      _index = successor > at ? successor - 1 : successor;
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

  /// Opens the current song and, unless [resume] is false, plays it. A song
  /// the service will not serve is skipped, at most twice in a row; a request
  /// that fails outright stops instead, so an offline queue is not walked.
  Future<void> _load({
    Duration at = Duration.zero,
    bool retry = false,
    bool resume = true,
    MusicSourceKind? preferred,
  }) async {
    final generation = ++_generation;
    if (!retry && preferred == null) {
      _retried = false;
      _playedId = null;
    }
    _resumeAt = null;
    _holdPlay = false;
    _loadPlays = resume;
    for (var skipped = 0; ; skipped++) {
      final song = current;
      if (song == null) return;
      _resetSource();
      _loading = true;
      mediaItem.add(_media(song));
      _publish();
      final outcome = await _open(
        song,
        generation,
        preferred: skipped == 0 ? preferred : null,
        at: skipped == 0 ? at : Duration.zero,
        resume: resume,
      );
      if (outcome == null || generation != _generation) return;
      _loading = false;
      switch (outcome) {
        case _Open.playing:
          _opened = song;
          mediaItem.add(_media(song).copyWith(duration: duration));
          _openedFrom = skipped == 0 ? at : Duration.zero;
          _holdPlay = false;
          _publish();
          return;
        case _Open.failed:
          await _engine?.stop();
          _publish();
          _say(_initFailed ? '音乐播放初始化失败' : '网络连接失败，「${song.title}」暂时无法播放');
          return;
        case _Open.unavailable:
          if (skipped >= 2 || _nextIndex == null) {
            await _engine?.stop();
            _publish();
            _say('「${song.title}」暂时无法播放');
            return;
          }
          _say('「${song.title}」暂时无法播放，已跳到下一首');
          _index = _nextIndex!;
      }
    }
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
      return stale() ? null : _Open.failed;
    }
    if (stale()) return null;

    Future<bool> open(Uri uri, double gain, MusicSource choice) async {
      final child = audio.AudioSource.uri(uri);
      final source = choice.start > Duration.zero || choice.end != null
          ? audio.ClippingAudioSource(
              child: child,
              start: choice.start,
              end: choice.end,
            )
          : child;
      try {
        await _player.setAudioSource(source, initialPosition: at);
        if (stale()) return false;
        _gain = gain;
        await _applyLoudness();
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

    final order = playOrder;
    final next = order
        .skip(order.indexOf(_index) + 1)
        .take(2)
        .map((i) => _tracks[i].id)
        .where((id) => _offline(id) == null)
        .toList();
    final saved = _offline(song.id);
    if (saved != null &&
        (preferred == null || preferred == saved.source.kind)) {
      if (await open(Uri.file(saved.path), saved.gain, saved.source)) {
        _sources = List.unmodifiable({
          saved.source.kind,
          for (final s in _streams.seenSources(song.id)) s.kind,
        });
        if (next.isNotEmpty) unawaited(_prefetch(next));
        return _Open.playing;
      }
      if (stale()) return null;
    }

    final List<MusicSource> choices;
    try {
      final pending = _streams.sources(song.id);
      if (next.isNotEmpty) unawaited(_prefetch(next));
      choices = await pending;
    } on Object {
      return stale() ? null : _Open.failed;
    }
    if (stale()) return null;
    _sources = List.unmodifiable({
      for (final s in choices) s.kind,
      ?saved?.source.kind,
    });
    final ordered = [
      ...choices.where((s) => s.kind == preferred),
      ...choices.where((s) => s.kind != preferred),
    ];
    var failed = false;
    for (final choice in ordered) {
      // A lone signed URL can expire before the cache does.
      final attempts = ordered.length == 1 && choice.neteaseId != null ? 2 : 1;
      for (var attempt = 0; attempt < attempts; attempt++) {
        final MusicStream? stream;
        try {
          stream = await _streams.resolveSource(choice);
        } on Object {
          if (stale()) return null;
          failed = true;
          continue;
        }
        if (stale()) return null;
        if (stream == null) break;
        if (await open(stream.uri, stream.gain, choice)) return _Open.playing;
        if (stale()) return null;
        if (choice.neteaseId case final key?) _streams.invalidate(key);
      }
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

  Future<void> _recover() async {
    if (_recovering || current == null) return;
    _recovering = true;
    try {
      if (_retried) {
        final title = current!.title;
        if (_nextIndex != null) {
          _say('「$title」播放中断，已跳到下一首');
          _index = _nextIndex!;
          await _load();
        } else {
          await _engine?.stop();
          _say('「$title」播放中断');
        }
      } else {
        _retried = true;
        final position = _player.position;
        final resume = _player.playing;
        if (_active?.neteaseId case final key?) _streams.invalidate(key);
        await _load(
          at: position,
          retry: true,
          resume: resume,
          preferred: source,
        );
      }
    } finally {
      _recovering = false;
      _publish();
    }
  }

  Future<void> _completed() async {
    if (_sleepAfterSong) {
      // Rests on the next song, so 播放 goes on from there.
      _sleepAfterSong = false;
      final next = _nextIndex;
      if (next != null) {
        _index = next;
        _resetSource();
        _resumeAt = Duration.zero;
        mediaItem.add(_media(_tracks[next]));
      }
      await _engine?.stop();
      _publish();
      return;
    }
    if (_repeat == AudioServiceRepeatMode.one) {
      await seek(Duration.zero);
      await play();
    } else if (_nextIndex != null) {
      await skipToNext();
    } else if (_repeat == AudioServiceRepeatMode.all && _tracks.isNotEmpty) {
      await skipToQueueItem(playOrder.first);
    } else {
      await pause();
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

  Future<void> _applyLoudness() async {
    if (_engine == null) return;
    final gain = _loudness ? _gain : 0.0;
    if (_enhancer != null) {
      final level = musicVolume(gain, volume: _volume);
      // ExoPlayer's volume stops at 1. Positive gain goes through its DSP.
      await _player.setVolume(level.clamp(0.0, 1.0));
      await _enhancer!.setEnabled(level > 1);
      if (level > 1) {
        await _enhancer!.setTargetGain(20 * math.log(level) / math.ln10);
      }
    } else {
      await _player.setVolume(musicVolume(gain, volume: _volume));
    }
  }

  @override
  Future<void> play() async {
    if (current == null || _loading) return;
    if (_engine == null ||
        _player.processingState == audio.ProcessingState.idle) {
      final at = _resumeAt ?? Duration.zero;
      _resumeAt = null;
      await _load(at: at);
      return;
    }
    if (_player.processingState == audio.ProcessingState.completed) {
      await _player.seek(Duration.zero);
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
    if (current != null && (_engine == null || _resumeAt != null)) {
      _resumeAt = position;
      _publish();
      return;
    }
    // A jump is not listening: the second that counts starts from here.
    if (_playedId != _opened?.id) _openedFrom = position;
    await _engine?.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (_nextIndex case final next?) {
      await skipToQueueItem(next);
    } else if (_repeat == AudioServiceRepeatMode.all && _tracks.isNotEmpty) {
      await skipToQueueItem(playOrder.first);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
    } else {
      final order = playOrder;
      final at = order.indexOf(_index);
      if (at > 0) {
        await skipToQueueItem(order[at - 1]);
      } else if (_repeat == AudioServiceRepeatMode.all && order.isNotEmpty) {
        // As 下一首 goes round to the first song, this goes to the last.
        await skipToQueueItem(order.last);
      }
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    _index = index;
    await _load();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _repeat = repeatMode;
    _publish();
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    if (_shuffled == enabled) return;
    _shuffled = enabled;
    if (enabled) _shuffleOrder();
    _publish();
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

  void _notePlayed(Duration position) {
    final song = _opened;
    if (song == null ||
        _loading ||
        _playedId == song.id ||
        !playing ||
        position - _openedFrom < const Duration(seconds: 1)) {
      return;
    }
    _playedId = song.id;
    onPlay?.call(song);
  }

  void _publish() {
    if (_disposed) return;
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
        bufferedPosition: _engine?.bufferedPosition ?? Duration.zero,
        repeatMode: _repeat,
        shuffleMode: _shuffled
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
    _repeat,
    _shuffled,
    _sleepAt,
    _sleepAfterSong,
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
    _generation++;
    _sleepTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_engine?.dispose());
    _position.dispose();
    super.dispose();
  }
}

enum _Open { playing, unavailable, failed }
