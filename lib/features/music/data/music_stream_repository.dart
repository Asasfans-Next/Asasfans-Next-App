import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../domain/music_track.dart';
import 'asfm_api.dart';

class MusicSource {
  const MusicSource(
    this.kind, {
    this.neteaseId,
    this.uri,
    this.start = Duration.zero,
    this.end,
    this.anchor,
    this.origin,
    this.relayed = false,
    this.parts = const [],
  });

  /// A replay of [anchors], one for each video part it crosses, in the
  /// order they play.
  factory MusicSource.replay(List<FmReplayAnchor> anchors, AsfmApi api) {
    final parts = [
      for (final anchor in anchors)
        MusicSource(
          MusicSourceKind.replay,
          uri: api.biliAudio(anchor.bvid, anchor.page),
          start: anchor.start,
          end: anchor.end,
          anchor: anchor,
        ),
    ];
    final first = parts.first;
    if (parts.length == 1) return first;
    return MusicSource(
      MusicSourceKind.replay,
      uri: first.uri,
      start: first.start,
      end: first.end,
      anchor: first.anchor,
      parts: List.unmodifiable(parts),
    );
  }

  final MusicSourceKind kind;
  final String? neteaseId;
  final Uri? uri;
  final Duration start;
  final Duration? end;
  final FmReplayAnchor? anchor;
  // CDN clips start at zero. Lyrics retain the original recording's clock.
  final MusicSource? origin;

  /// Whether the radio passes this NetEase audio on, for when NetEase itself
  /// cannot be reached.
  final bool relayed;

  MusicSource get _relay => MusicSource(
    kind,
    neteaseId: neteaseId,
    start: start,
    end: end,
    relayed: true,
  );

  /// The one-part replays a replay crossing video parts plays in turn;
  /// empty for every other source. The source itself describes the first.
  final List<MusicSource> parts;

  /// The parts in turn, or this source alone, for mapping lyric times.
  List<MusicSource> get segments => parts.isEmpty ? [this] : parts;

  /// How long the clipped audio plays; null when it runs to the file's end.
  Duration? get duration {
    if (parts.isNotEmpty) {
      return parts.fold<Duration>(Duration.zero, (sum, p) => sum + p.duration!);
    }
    return end == null ? null : end! - start;
  }

  /// The part playing at [position] of the song, and the time within it. A
  /// boundary belongs to the next part; past the end stays just inside the
  /// last part, so the seek still lands on audio.
  ({int index, Duration local}) locate(Duration position) {
    if (parts.isEmpty) return (index: 0, local: position);
    var index = 0;
    var local = position.isNegative ? Duration.zero : position;
    while (index < parts.length - 1 && local >= parts[index].duration!) {
      local -= parts[index].duration!;
      index++;
    }
    const margin = Duration(microseconds: 100000);
    final length = parts[index].duration!;
    final last = length > margin ? length - margin : Duration.zero;
    if (index == parts.length - 1 && local > last) local = last;
    return (index: index, local: local);
  }

  /// [local], a time within part [index], as a position in the whole song.
  Duration songPosition(int index, Duration local) {
    if (parts.isEmpty) return local;
    var offset = Duration.zero;
    for (final part in parts.take(index)) {
      offset += part.duration!;
    }
    final length = parts[index].duration!;
    if (local.isNegative) return offset;
    return offset + (local > length ? length : local);
  }

  /// Names this source in feedback, with the video and part for B 站 audio
  /// that is not a saved copy.
  String get key => switch (kind) {
    MusicSourceKind.cdn => 'cdn',
    MusicSourceKind.studio => 'netease_studio',
    MusicSourceKind.netease => 'netease',
    MusicSourceKind.bilibili || MusicSourceKind.replay => switch (uri) {
      final uri? =>
        '${kind.name}:${uri.pathSegments[uri.pathSegments.length - 2]}'
            ':p${uri.queryParameters['page'] ?? 1}',
      null => kind.name,
    },
  };

  /// A replay anchor without a source kind syncs only with lyrics timed for
  /// any source, as on the web radio.
  ({String? source, Duration start}) get lyricsTiming =>
      origin?.lyricsTiming ??
      (
        source: switch (kind) {
          MusicSourceKind.cdn => null,
          MusicSourceKind.studio => 'netease_studio',
          MusicSourceKind.netease => 'netease',
          MusicSourceKind.bilibili => 'bilibili',
          MusicSourceKind.replay =>
            anchor == null ? 'bilibili' : anchor!.sourceKind,
        },
        start: anchor?.sourceStart ?? start,
      );
}

/// The replays of [song], one list of anchors each: one for every video
/// part the song crosses, in the order they play. Pages covering the same
/// range of the song are alternatives; the primary one plays.
List<List<FmReplayAnchor>> _replayGroups(FmPerformance song) {
  const kinds = [
    'official_replay',
    'erchuang_replay',
    'erchuang_legacy_replay',
    'fan_archive_replay',
  ];
  final groups = <(String, String), List<FmReplayAnchor>>{};
  for (final a in song.anchors) {
    if (a.bvid.isEmpty ||
        !kinds.contains(a.kind) ||
        a.start.isNegative ||
        a.end <= a.start) {
      continue;
    }
    (groups[(a.kind, a.bvid)] ??= []).add(a);
  }
  final result = <List<FmReplayAnchor>>[];
  for (final group in groups.values) {
    group.sort((a, b) {
      var order = a.seq.compareTo(b.seq);
      if (order == 0) order = a.sourceStart.compareTo(b.sourceStart);
      if (order == 0) order = a.page.compareTo(b.page);
      return order == 0 ? a.start.compareTo(b.start) : order;
    });
    final ranges = <(Duration, Duration), FmReplayAnchor>{};
    FmReplayAnchor? previous;
    for (final anchor in group) {
      final key = (anchor.sourceStart, anchor.sourceEnd);
      final existing = ranges[key];
      if (existing != null) {
        if (existing.alternate && !anchor.alternate) ranges[key] = anchor;
      } else if (previous == null ||
          (anchor.sourceStart >= previous.sourceStart &&
              anchor.sourceEnd > previous.sourceEnd)) {
        ranges[key] = anchor;
        previous = anchor;
      }
    }
    result.add(ranges.values.toList());
  }
  return result..sort((left, right) {
    final a = left.first;
    final b = right.first;
    final rank = kinds.indexOf(a.kind).compareTo(kinds.indexOf(b.kind));
    if (rank != 0) return rank;
    if (a.seq != b.seq) return a.seq.compareTo(b.seq);
    final match = (a.bvid == song.replayBvid ? 0 : 1).compareTo(
      b.bvid == song.replayBvid ? 0 : 1,
    );
    return match != 0 ? match : b.confidence.compareTo(a.confidence);
  });
}

class MusicStream {
  const MusicStream(
    this.uri,
    this.gain,
    this.expiresAt, {
    this.type = 'mp3',
    this.source = const MusicSource(MusicSourceKind.netease),
  });
  final MusicSource source;
  final Uri uri;
  final double gain;
  final DateTime expiresAt;

  /// The file format, as an extension: AVPlayer picks its decoder by it.
  final String type;
}

class MusicStreamRepository {
  MusicStreamRepository(
    this.dio, {
    AsfmApi? api,
    Future<FmPerformance?> Function(String)? lookup,
  }) : _api = api ?? AsfmApi(dio),
       _lookup = lookup;
  final AsfmApi _api;
  final Future<FmPerformance?> Function(String)? _lookup;

  List<MusicSource> seenSources(String id) => _sources(_api.seen(id));

  Future<List<MusicSource>> sources(String id) async {
    final seen = _api.seen(id);
    if (seen != null) return _sources(seen);
    final lookup = _lookup;
    return _sources(
      lookup == null
          ? (await _api.lookup([id])).performances[id]
          : await lookup(id),
    );
  }

  List<MusicSource> _sources(FmPerformance? song) {
    if (song == null) return const [];
    bool healthy(int bit) => song.audioHealth & bit != 0;
    final originals = [
      if (song.studioNeteaseId case final id? when healthy(2))
        MusicSource(MusicSourceKind.studio, neteaseId: id),
      if (song.neteaseId case final id? when healthy(1))
        MusicSource(
          MusicSourceKind.netease,
          neteaseId: id,
          start: song.neteaseStart,
          end: song.neteaseEnd,
        ),
      if (song.biliBvid case final bvid? when healthy(4))
        MusicSource(
          MusicSourceKind.bilibili,
          uri: _api.biliAudio(bvid, song.biliPage),
          start: song.biliStart,
          end: song.biliEnd,
        ),
      if (healthy(8))
        for (final group in _replayGroups(song))
          MusicSource.replay(group, _api),
    ];
    final cdn = song.audioCdn;
    if (cdn == null) return originals;
    final origin = originals.where((s) {
      if (s.parts.isNotEmpty ||
          s.start.inMilliseconds != cdn.startMs ||
          s.end?.inMilliseconds != cdn.endMs) {
        return false;
      }
      if (s.neteaseId != null) return s.neteaseId == cdn.sourceId;
      return (s.anchor?.bvid ?? song.biliBvid) == cdn.sourceId &&
          (s.anchor?.page ?? song.biliPage) == cdn.page;
    }).firstOrNull;
    if (origin == null &&
        !(song.id.startsWith('qq:') && cdn.sourceId == song.id)) {
      return originals;
    }
    return [
      ...originals,
      MusicSource(
        MusicSourceKind.cdn,
        origin: origin,
        uri: Uri.https('dl.len5010.top', '/fm/audio/${cdn.file}'),
      ),
    ];
  }

  final _lyricsDecisions = <String, Future<String?>>{};

  /// [choices] in the order to try them, as on the web radio: NetEase first,
  /// where [preference] picks between its studio and live versions, then the
  /// AS CDN copy, then B 站. The copy moves up to right behind the recording
  /// it was cut from. Without a copy, each NetEase version is followed by the
  /// radio passing it on.
  Future<List<MusicSource>> playbackSources(
    String id,
    List<MusicSource> choices,
    MusicSourcePreference preference, {
    required bool fromReplay,
  }) async {
    final netease = {
      for (final s in choices)
        if (s.kind == MusicSourceKind.studio ||
            s.kind == MusicSourceKind.netease)
          s.lyricsTiming.source!: s.kind,
    };
    String? synced;
    if (preference == MusicSourcePreference.lyrics &&
        netease.length > 1 &&
        _api.seen(id)?.hasLyrics == true) {
      synced = await (_lyricsDecisions[id] ??= _pickLyricsSource(
        id,
        netease.keys.toSet(),
      ).timeout(const Duration(microseconds: 2500000), onTimeout: () => null));
    }
    final order = {
      if (fromReplay) MusicSourceKind.replay,
      ?netease[synced],
      if (preference != MusicSourcePreference.live) MusicSourceKind.studio,
      MusicSourceKind.netease,
      MusicSourceKind.bilibili,
      MusicSourceKind.replay,
      MusicSourceKind.studio,
    };
    final copies = choices.where((s) => s.kind == MusicSourceKind.cdn);
    return {
      for (final kind in order) ...[
        if (kind == MusicSourceKind.bilibili) ...copies,
        for (final s in choices.where((s) => s.kind == kind)) ...[
          s,
          if (copies.isEmpty && s.neteaseId != null) s._relay,
        ],
        ...copies.where((s) => s.origin?.kind == kind),
      ],
    }.toList();
  }

  Future<String?> _pickLyricsSource(String id, Set<String> available) async {
    final results = await Future.wait(
      available.map((source) async {
        try {
          final lyrics = await _api.lyrics(id, source: source);
          if (lyrics.live &&
              (lyrics.audioSource == 'any' ||
                  lyrics.audioSource == source ||
                  lyrics.offsets.containsKey(source)) &&
              parseLyrics(lyrics.text ?? '').timed) {
            return source;
          }
        } on Object {
          // Another source can still have a matching timeline.
        }
        return null;
      }),
    );
    return results.nonNulls.firstOrNull;
  }

  final Dio dio;
  final _cache = <String, MusicStream>{};

  void invalidate(String id) => _cache.remove(id);
  Future<void> prefetch(Iterable<String> ids) async {
    final now = DateTime.now();
    _cache.removeWhere((_, item) => !item.expiresAt.isAfter(now));
    final missing = ids.where((id) => !_cache.containsKey(id)).toSet().toList();
    if (missing.isEmpty) return;
    // The answer is JSON served as text/plain, so it is decoded here rather
    // than left to the client's content-type sniffing. Without appver the
    // service reports every gain as 0 and loudness matching does nothing.
    final response = await dio.get<String>(
      'https://music.163.com/api/song/enhance/player/url',
      queryParameters: {'ids': '[${missing.join(',')}]', 'br': 320000},
      options: Options(
        responseType: ResponseType.plain,
        headers: {'Cookie': 'os=pc; appver=2.10.13'},
      ),
    );
    final body = jsonDecode(response.data ?? '');
    final data = body is Map<String, dynamic> ? body['data'] : null;
    if (data is! List<dynamic>) throw const FormatException('无法读取播放地址');
    for (final value in data) {
      if (value is! Map<String, dynamic> ||
          value['code'] != 200 ||
          value['url'] is! String) {
        continue;
      }
      var uri = Uri.tryParse(value['url'] as String);
      if (uri == null ||
          uri.host.isEmpty ||
          (uri.scheme != 'http' && uri.scheme != 'https')) {
        continue;
      }
      uri = uri.replace(scheme: 'https');
      _cache['${value['id']}'] = MusicStream(
        uri,
        (value['gain'] as num?)?.toDouble() ?? 0,
        now.add(const Duration(minutes: 20)),
        type: switch ('${value['type'] ?? ''}'.toLowerCase()) {
          final type when RegExp(r'^[a-z0-9]{2,5}$').hasMatch(type) => type,
          _ => 'mp3',
        },
      );
    }
  }

  Future<MusicStream?> resolveSource(MusicSource source) async {
    final id = source.neteaseId;
    if (id == null) {
      return MusicStream(
        source.uri!,
        0,
        DateTime.now(),
        type: source.uri!.path.endsWith('.mp3') ? 'mp3' : 'm4a',
        source: source,
      );
    }
    if (source.relayed) {
      try {
        final (:gain, :type) = await _api.neteaseStream(id);
        return MusicStream(
          _api.neteaseAudio(id),
          gain,
          DateTime.now(),
          type: type,
          source: source,
        );
      } on ApiFailure catch (failure) {
        if (failure.kind == ApiFailureKind.notFound) return null;
        rethrow;
      }
    }
    await prefetch([id]);
    final stream = _cache[id];
    if (stream == null) return null;
    return MusicStream(
      stream.uri,
      stream.gain,
      stream.expiresAt,
      type: stream.type,
      source: source,
    );
  }

  /// The first choice for a download, excluding whole replays.
  Future<MusicStream?> resolve(String id) async {
    final first = (await sources(id)).firstOrNull;
    if (first == null || first.kind == MusicSourceKind.replay) return null;
    return resolveSource(first);
  }
}
