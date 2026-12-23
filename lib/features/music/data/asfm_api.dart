import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../domain/music_track.dart';

/// The radio's read-only catalogue API. A build can point it elsewhere,
/// such as a local server, with `--dart-define=ASFM_API_BASE=<url>`.
final asfmApiRoot = () {
  const base = String.fromEnvironment(
    'ASFM_API_BASE',
    defaultValue: 'https://len5010.top/fm/api/',
  );
  return Uri.parse(base.endsWith('/') ? base : '$base/');
}();

/// The radio's web pages.
final asfmWebPage = Uri.https('len5010.top', '/fm');

/// Web radio pages to copy as links, built as the web radio builds them:
/// colons stay readable in session ids, and a track opens at its row on
/// its session page, else on its work page.
Uri asfmSessionPage(String id) => Uri.parse(
  '$asfmWebPage/sessions/${Uri.encodeComponent(id).replaceAll('%3A', ':')}',
);
Uri asfmWorkPage(String id) =>
    Uri.parse('$asfmWebPage/works/${Uri.encodeComponent(id)}');
Uri asfmPlaylistPage(String id) =>
    Uri.parse('$asfmWebPage/playlists/${Uri.encodeComponent(id)}');
Uri? asfmTrackPage({
  required String id,
  required String? sessionId,
  required String? workId,
}) {
  if (sessionId != null) {
    return asfmSessionPage(
      sessionId,
    ).replace(fragment: 'fm-track-${Uri.encodeComponent(id)}');
  }
  return workId == null ? null : asfmWorkPage(workId);
}

/// The members the radio filters by, in its order.
const asfmMembers = ['嘉然', '贝拉', '乃琳', '心宜', '思诺'];

final _biliImage = RegExp(r'(^|\.)(hdslb\.com|biliimg\.com)$');
final _neteaseImage = RegExp(r'(^|\.)music\.126\.net$');
final _neteasePlaceholder = RegExp(
  r'(?:109951169484091680|5639395138885805|109951165350051624)\.(?:jpg|jpeg|png|webp)$',
);

/// The image to show for [cover] / [frame] at about [pixels] device pixels
/// wide: a replay still when there is one, else the cover asked of its CDN
/// at a matching size. Null when there is nothing to show.
String? musicImageUrl({String? cover, String? frame, required double pixels}) {
  if (frame != null) {
    final width = pixels <= 640 ? 640 : 1280;
    return 'https://dl.len5010.top/fm/frames/$frame-$width.webp';
  }
  if (cover == null) return null;
  var uri = Uri.tryParse(cover.startsWith('//') ? 'https:$cover' : cover);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme == 'http') uri = uri.replace(scheme: 'https');
  if (uri.scheme != 'https') return null;
  if (_biliImage.hasMatch(uri.host) && uri.path.startsWith('/bfs/')) {
    final width = switch (pixels) {
      <= 160 => 160,
      <= 320 => 320,
      <= 480 => 480,
      _ => 960,
    };
    final path = uri.path.replaceFirst(RegExp(r'@[^/]*$'), '');
    return uri.replace(path: '$path@${width}w.webp').toString();
  }
  if (_neteaseImage.hasMatch(uri.host)) {
    if (_neteasePlaceholder.hasMatch(uri.path)) return null;
    final width = switch (pixels) {
      <= 200 => 200,
      <= 400 => 400,
      _ => 800,
    };
    return uri
        .replace(
          queryParameters: {...uri.queryParameters, 'param': '${width}y$width'},
        )
        .toString();
  }
  return uri.toString();
}

/// A B 站 video page, at part [page] and [seconds] in when given.
Uri biliVideoLink(String bvid, {int page = 1, int seconds = 0}) => Uri.https(
  'www.bilibili.com',
  '/video/$bvid',
  {if (page > 1) 'p': '$page', if (seconds > 0) 't': '$seconds'},
);

// ---------------------------------------------------------------------------
// Responses. Only the fields the app shows or plays from are read.

class FmPage<T> {
  const FmPage(
    this.items,
    this.total,
    this.nextCursor, {
    this.sessions = const {},
  });
  final Map<String, FmSession> sessions;
  final List<T> items;
  final int total;
  final String? nextCursor;
}

/// Where in a replay a performance was found.
class FmReplayAnchor {
  const FmReplayAnchor({
    required this.kind,
    required this.bvid,
    required this.page,
    required this.seq,
    required this.sourceKind,
    required this.sourceStart,
    required this.sourceEnd,
    required this.start,
    required this.end,
    required this.alternate,
    this.confidence = 0,
  });
  final double confidence;

  /// official_replay, erchuang_replay, erchuang_legacy_replay,
  /// fan_archive_replay or bili_clip; the first is the most trusted.
  final String kind;
  final String bvid;
  final int page;
  final int seq;

  /// Which audio [sourceStart]..[sourceEnd] measure: netease, bilibili or
  /// null.
  final String? sourceKind;
  final Duration sourceStart;
  final Duration sourceEnd;

  /// Where the song is in the replay part.
  final Duration start;
  final Duration end;
  final bool alternate;
}

/// Where a performance's information came from.
class FmSourceRecord {
  const FmSourceRecord(this.kind, this.url, this.title, this.author);
  final String kind;
  final Uri? url;
  final String title;
  final String? author;
}

class FmPerformance {
  const FmPerformance({
    required this.id,
    required this.workId,
    required this.sessionId,
    required this.title,
    required this.canonicalTitle,
    required this.chineseTitle,
    required this.originalArtist,
    required this.language,
    required this.genre,
    required this.isOriginal,
    required this.date,
    required this.members,
    required this.graduated,
    required this.duration,
    required this.status,
    required this.versionType,
    required this.studio,
    required this.neteaseId,
    required this.studioNeteaseId,
    required this.biliBvid,
    required this.biliPage,
    required this.biliStart,
    required this.biliEnd,
    required this.videoBvid,
    required this.neteaseStart,
    required this.neteaseEnd,
    required this.replayBvid,
    required this.replayTitle,
    required this.cover,
    required this.frame,
    required this.hasAudio,
    required this.hasLyrics,
    required this.audioHealth,
    this.audioCdn,
    required this.trackOrder,
    required this.versions,
    required this.anchors,
    this.siblings = const [],
    this.records = const [],
    this.artistConfidence,
    this.verificationState,
    this.sources = const [],
    this.year = 0,
    this.popularityScore = 0,
  });
  final String? artistConfidence;
  final String? verificationState;
  final List<String> sources;
  final int year;
  final double popularityScore;

  final String id;
  final String workId;
  final String? sessionId;
  final String title;
  final String canonicalTitle;
  final String? chineseTitle;
  final String? originalArtist;
  final String language;
  final String genre;
  final bool isOriginal;
  final DateTime? date;
  final List<String> members;
  final bool graduated;
  final Duration duration;
  final String status;
  final String versionType;
  final bool studio;

  /// NetEase song ids: the live version and a studio-mastered one.
  final String? neteaseId;
  final String? studioNeteaseId;

  /// The B 站 clip the song can be played from, and where in its part.
  final String? biliBvid;
  final int biliPage;
  final Duration biliStart;
  final Duration? biliEnd;

  /// The video to open for 看视频, null for none.
  final String? videoBvid;

  /// The part of the NetEase audio that is the song; zero and null mean all
  /// of it.
  final Duration neteaseStart;
  final Duration? neteaseEnd;
  final String? replayBvid;
  final String? replayTitle;
  final String? cover;
  final String? frame;
  final bool hasAudio;
  final bool hasLyrics;

  /// Which sources were last found playable: 1 NetEase, 2 NetEase studio,
  /// 4 B 站 clip, 8 replay anchor.
  final int audioHealth;
  final ({String file, String sourceId, int page, int startMs, int? endMs})?
  audioCdn;

  /// Its place in its session, when verified.
  final int? trackOrder;

  /// How many versions its work has.
  final int versions;
  final List<FmReplayAnchor> anchors;

  /// Other versions of the same work, newest first (detail only).
  final List<FmPerformance> siblings;

  /// Where its information came from (detail only).
  final List<FmSourceRecord> records;

  MusicTrack get track => MusicTrack(
    id: id,
    date: date,
    title: title,
    members: members,
    duration: duration,
    status: status,
    workId: workId,
    sessionId: sessionId,
    versionType: versionType,
    cover: cover,
    frame: frame,
  );

  /// The anchor to open the replay at: the most trusted kind, a main range
  /// before an alternate one.
  FmReplayAnchor? get replayAnchor {
    const rank = {
      'official_replay': 0,
      'erchuang_replay': 1,
      'erchuang_legacy_replay': 2,
      'fan_archive_replay': 3,
    };
    FmReplayAnchor? best;
    for (final anchor in anchors) {
      final order = rank[anchor.kind];
      if (order == null) continue;
      if (best == null ||
          order < rank[best.kind]! ||
          (order == rank[best.kind]! && best.alternate && !anchor.alternate)) {
        best = anchor;
      }
    }
    return best;
  }

  /// The replay at the moment this song starts, else the whole replay.
  Uri? get replayLink => switch (replayAnchor) {
    final anchor? => biliVideoLink(
      anchor.bvid,
      page: anchor.page,
      seconds: anchor.start.inSeconds,
    ),
    null => replayBvid == null ? null : biliVideoLink(replayBvid!),
  };

  /// The clip or video of just this song.
  Uri? get videoLink => switch (videoBvid) {
    final bvid? => biliVideoLink(
      bvid,
      page: bvid == biliBvid ? biliPage : 1,
      seconds: bvid == biliBvid ? biliStart.inSeconds : 0,
    ),
    null => null,
  };
}

/// A performance the radio removed, and why.
class FmRemoval {
  const FmRemoval(this.id, this.title, this.reason, {this.date});
  final String id;
  final String title;
  final String reason;
  final DateTime? date;
}

class FmLookup {
  const FmLookup(this.performances, this.removed);

  /// By the id asked for; the value's id is the current one.
  final Map<String, FmPerformance> performances;
  final Map<String, FmRemoval> removed;
}

/// The performances and sessions one video gave.
typedef FmVideoMatches = ({
  List<FmPerformance> performances,
  List<({String id, DateTime date, String title})> sessions,
});

/// A song (work) and, from its detail, every version of it.
class FmWork {
  const FmWork({
    required this.id,
    required this.title,
    required this.chineseTitle,
    required this.originalArtist,
    required this.aliases,
    required this.language,
    required this.genre,
    required this.mood,
    required this.isOriginal,
    required this.count,
    required this.firstDate,
    required this.lastDate,
    required this.members,
    required this.hasStudio,
    required this.hasLyrics,
    required this.latestPerformanceId,
    required this.cover,
    required this.frame,
    this.memberCount,
    this.performances = const [],
    this.adaptedFromArtist,
    this.artistConfidence,
    this.hasAudio = false,
    this.memberLatestPerformanceId,
    this.memberPreferredPerformanceId,
  });
  final String? artistConfidence;
  final bool hasAudio;
  final String? memberLatestPerformanceId;

  /// The version of the member's to play first, by how well its lyrics
  /// follow it.
  final String? memberPreferredPerformanceId;

  final String id;
  final String title;
  final String? chineseTitle;
  final String? originalArtist;
  final List<String> aliases;
  final String language;
  final String genre;
  final String mood;
  final bool isOriginal;

  /// How many times it was sung.
  final int count;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final List<String> members;
  final bool hasStudio;
  final bool hasLyrics;
  final String? latestPerformanceId;
  final String? cover;
  final String? frame;

  /// How many times one member sang it, in a member's top works.
  final int? memberCount;

  /// Every version, newest first (detail only).
  final List<FmPerformance> performances;
  final String? adaptedFromArtist;
}

/// One replay video of a session.
class FmReplaySource {
  const FmReplaySource({
    required this.bvid,
    required this.page,
    required this.partTitle,
    required this.uploader,
    required this.tier,
    required this.primary,
    required this.title,
    required this.duration,
    required this.cover,
    required this.url,
    this.startMs = 0,
    this.endMs,
    this.alignedOffsetMs,
    this.pageCount = 1,
    this.alignedIntervals = const [],
  });
  final int startMs;
  final int? endMs;
  final int? alignedOffsetMs;
  final int pageCount;
  final List<({int sourceStartMs, int sourceEndMs, int offsetMs})>
  alignedIntervals;

  final String bvid;
  final int page;
  final String? partTitle;
  final String uploader;

  /// official, erchuang, erchuang_legacy or fan_archive.
  final String tier;
  final bool primary;
  final String title;
  final Duration duration;
  final String? cover;
  final Uri url;
}

/// A stretch of a replay where someone sang a song not yet identified.
class FmSegment {
  const FmSegment({
    required this.id,
    required this.bvid,
    required this.page,
    required this.start,
    required this.end,
    required this.guess,
    required this.members,
  });
  final String id;
  final String bvid;
  final int page;
  final Duration start;
  final Duration end;
  final String? guess;
  final List<String> members;
  Uri get link => biliVideoLink(bvid, page: page, seconds: start.inSeconds);
}

/// A live session and, from its detail, what was sung and where to watch.
class FmSession {
  const FmSession({
    required this.id,
    required this.date,
    required this.title,
    required this.host,
    required this.members,
    required this.replayUrl,
    required this.replayCover,
    required this.frame,
    required this.replayDuration,
    required this.eventTag,
    required this.songCount,
    this.performances = const [],
    this.replays = const [],
    this.segments = const [],
    this.replayBvid,
    this.previewSongs = const [],
  });
  final String? replayBvid;
  final List<({String title, bool hasAudio})> previewSongs;

  final String id;
  final DateTime date;
  final String title;
  final String? host;
  final List<String> members;
  final Uri? replayUrl;
  final String? replayCover;
  final String? frame;
  final Duration? replayDuration;
  final String eventTag;
  final int songCount;

  /// In the order they were sung (detail only).
  final List<FmPerformance> performances;

  /// The main replay first (detail only).
  final List<FmReplaySource> replays;

  /// Songs heard but not identified (detail only).
  final List<FmSegment> segments;
}

class FmMember {
  const FmMember({
    required this.name,
    required this.englishName,
    required this.avatar,
    required this.performances,
    required this.works,
    required this.sessions,
    required this.solos,
    required this.firstDate,
    required this.lastDate,
    this.byYear = const [],
    this.topWorks = const [],
    this.partners = const [],
    this.recentSessions = const [],
    this.originalWorks = const [],
  });
  final String name;
  final String englishName;
  final String? avatar;
  final int performances;
  final int works;
  final int sessions;
  final int solos;
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// Detail only, from here on.
  final List<({int year, int count})> byYear;
  final List<FmWork> topWorks;
  final List<({String name, int count})> partners;
  final List<FmSession> recentSessions;
  final List<FmWork> originalWorks;
}

/// A playlist the radio curates.
class FmCatalogPlaylist {
  const FmCatalogPlaylist({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.cover,
    required this.songCount,
    required this.duration,
    this.items = const [],
  });
  final String id;
  final String title;
  final String description;
  final String category;
  final String? cover;
  final int songCount;
  final Duration duration;

  /// Detail only.
  final List<FmPerformance> items;
}

class FmOnThisDay {
  const FmOnThisDay(
    this.monthDay,
    this.total,
    this.items, {
    this.sessionFrames = const {},
  });
  final Map<String, String> sessionFrames;
  final String monthDay;
  final int total;
  final List<FmPerformance> items;
}

class FmFacets {
  const FmFacets(
    this.total,
    this.byYear,
    this.byMember, {
    this.playableTotal = 0,
    this.studioTotal = 0,
    this.biliTotal = 0,
    this.lyricsTotal = 0,
    this.worksTotal = 0,
    this.sessionsTotal = 0,
    this.byLanguage = const {},
    this.byGenre = const {},
    this.byMood = const {},
    this.byVersionType = const {},
    this.bySource = const {},
  });
  final int playableTotal;
  final int studioTotal;
  final int biliTotal;
  final int lyricsTotal;
  final int worksTotal;
  final int sessionsTotal;
  final Map<String, int> byLanguage;
  final Map<String, int> byGenre;
  final Map<String, int> byMood;
  final Map<String, int> byVersionType;
  final Map<String, int> bySource;

  final int total;
  final List<({int year, int count})> byYear;
  final Map<String, int> byMember;
}

class FmPicks {
  const FmPicks({
    required this.date,
    required this.batch,
    required this.items,
    required this.sessions,
  });
  final DateTime date;
  final int batch;
  final List<FmPerformance> items;
  final Map<String, FmSession> sessions;
}

class FmStats {
  const FmStats({
    required this.generatedAt,
    required this.totals,
    required this.byYear,
    required this.byLanguage,
    required this.byMember,
    required this.topWorks,
    required this.topCollaborations,
  });
  final DateTime? generatedAt;
  final ({
    int performances,
    int works,
    int sessions,
    int playableAudio,
    int lyricsCount,
  })
  totals;
  final List<({int year, int performances, int sessions, int works})> byYear;
  final List<({String name, int count})> byLanguage;
  final List<({String member, int total, int solo, int chorus})> byMember;
  final List<FmWork> topWorks;
  final List<({String pair, List<String> members, int count})>
  topCollaborations;
}

class FmLyrics {
  final Map<int, List<MusicWord>> wordTimings;
  const FmLyrics({
    this.wordTimings = const {},
    required this.text,
    required this.audioSource,
    required this.live,
    required this.offsets,
  });

  /// LRC, or plain text without times; null when there are none.
  final String? text;

  /// The source the times were aligned to: netease, netease_studio,
  /// bilibili or any.
  final String? audioSource;

  /// The times follow this live performance, not a studio recording.
  final bool live;

  /// Seconds to add to a lyric time to get the time in each source's audio.
  final Map<String, double> offsets;
}

// ---------------------------------------------------------------------------
// Queries. Records compare by value, so they key providers directly.

/// [members] is a comma-joined list in [asfmMembers] order, empty for
/// anyone. [allMembers] requires every listed member. [sort] is newest, oldest,
/// hot or duration. [graduated] includes songs a member who has left sang
/// in. [sungOnly] leaves out original recordings, as a member's count of
/// performances does.
typedef MusicSongQuery = ({
  String q,
  String scope,
  bool allMembers,
  String members,
  String? year,
  String sort,
  bool graduated,
  String? versionType,
  String? language,
  String? genre,
  String? mood,
  String? singing,
  String? source,
  bool playableOnly,
  bool biliOnly,
  bool lyricsOnly,
  bool studioOnly,
  bool sungOnly,
});

const musicSongQuery = (
  q: '',
  members: '',
  year: null,
  sort: 'newest',
  scope: 'all',
  allMembers: false,
  graduated: true,
  mood: null,
  singing: null,
  source: null,
  playableOnly: false,
  biliOnly: false,
  versionType: null,
  language: null,
  genre: null,
  lyricsOnly: false,
  studioOnly: false,
  sungOnly: false,
);

/// [sort] is count, latest or title.
typedef MusicWorkQuery = ({
  String q,
  String members,
  String? language,
  String? genre,
  bool originalOnly,
  bool studioOnly,
  String sort,
});

/// [sort] is newest, oldest or songs.
typedef MusicSessionQuery = ({
  String q,
  String members,
  String? year,
  bool songsOnly,
  String sort,
});

// ---------------------------------------------------------------------------

String? musicSearchTerm(String raw) {
  final term = raw.trim();
  if (term.contains('\u0000') ||
      term.runes.length > 200 ||
      term.split(RegExp(r'\s+')).length > 16) {
    return null;
  }
  return term;
}

class MusicSessionTitle {
  const MusicSessionTitle(this.name, this.tags, this.hour);
  final String name;
  final List<String> tags;
  final int? hour;
}

MusicSessionTitle musicSessionTitle(String raw) {
  const members = {...asfmMembers, '向晚', '珈乐'};
  final tags = <String>{};
  int? hour;
  var text = raw.replaceAllMapped(RegExp(r'【([^】]*)】'), (match) {
    final tag = match[1]!
        .trim()
        .replaceFirst(RegExp(r'(?:直播回放|直播录像|录播回放|直播录屏|直播剪辑)$'), '')
        .trim();
    if (tag.isNotEmpty && tag != 'A-SOUL') {
      final parts = tag
          .split(RegExp(r'[&、/·]'))
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList();
      final rest = parts.where((part) => !members.contains(part)).toList();
      if (rest.isNotEmpty) {
        tags.add(rest.length == parts.length ? tag : rest.join(' '));
      }
    }
    return ' ';
  });
  text = text.replaceAllMapped(
    RegExp(r'\d{4}年\d{1,2}月\d{1,2}日(?:(\d{1,2})点场)?'),
    (match) {
      if (match[1] != null) hour = int.parse(match[1]!);
      return ' ';
    },
  );
  text = text
      .replaceAll(RegExp(r'(?<!\d)\d{4}[.\-/]\d{1,2}[.\-/]\d{1,2}(?!\d)'), ' ')
      .replaceAll(
        RegExp(r'(?<!\d)20\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])(?!\d)'),
        ' ',
      )
      .replaceAll(RegExp(r'(?<=^|\s)\d{2}\.\d{1,2}\.\d{1,2}(?=\s|$)'), ' ')
      .replaceAll(RegExp(r'直播录屏完整版|录屏完整版|完整录屏|直播录屏|直播录像|直播回放'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final quoted = RegExp(r'^『([^』]*)』$').firstMatch(text);
  if (quoted != null) text = quoted[1]!.trim();
  return MusicSessionTitle(text.isEmpty ? raw : text, tags.toList(), hour);
}

/// Reads the radio's catalogue. Every performance read is kept briefly by
/// id, so playing one just listed needs no second request.
class AsfmApi {
  AsfmApi(this._dio, {Uri? root}) : _root = root ?? asfmApiRoot;
  final Dio _dio;
  final Uri _root;
  final _seen = <String, FmPerformance>{};

  /// A performance read in this run, by its id.
  FmPerformance? seen(String id) => _seen[id];

  /// The proxied audio of B 站 video [bvid] part [page], which accepts
  /// ranges.
  Uri biliAudio(String bvid, int page) => _root.resolveUri(
    Uri(
      path: 'stream/bilibili/${Uri.encodeComponent(bvid)}/audio',
      queryParameters: page > 1 ? {'page': '$page'} : null,
    ),
  );

  /// NetEase song [id] passed on by the radio, which accepts ranges.
  Uri neteaseAudio(String id) => _root.resolve('stream/netease/$id/audio');

  /// The loudness gain and file format of what [neteaseAudio] serves.
  Future<({double gain, String type})> neteaseStream(String id) async {
    final body = _map(await _get('stream/netease/$id'));
    return (
      gain: (body['gain'] as num).toDouble(),
      type: _string(body['type']),
    );
  }

  Future<FmPage<FmPerformance>> songs(
    MusicSongQuery query, {
    String? cursor,
    int limit = 40,
  }) async {
    final body = _map(
      await _get('songs', {
        ..._songFilters(query),
        'sort': query.sort,
        'limit': '$limit',
        'cursor': ?cursor,
      }),
    );
    return _page(body, _performance, sessions: _sessions(body['sessions']));
  }

  Future<List<String>> songQueue(MusicSongQuery query) async {
    final body = _map(
      await _get('songs/queue', {..._songFilters(query), 'sort': query.sort}),
    );
    return _list(body['ids'], _string);
  }

  Future<List<MusicTrack>> queueTracks(List<String> ids) async {
    final found = await lookup(ids);
    return [
      for (final id in ids)
        if (found.performances[id] case final item? when item.hasAudio)
          item.track,
    ];
  }

  String? _search(String raw) {
    final term = musicSearchTerm(raw) ?? (throw ArgumentError.value(raw, 'q'));
    return term.isEmpty ? null : term;
  }

  Map<String, String> _songFilters(MusicSongQuery query) => {
    'q': ?_search(query.q),
    if (query.scope != 'all') 'scope': query.scope,
    if (query.members.isNotEmpty) 'members': query.members,
    if (query.allMembers && query.members.contains(',')) 'memberMode': 'all',
    'year': ?query.year,
    if (!query.graduated) 'includeGraduated': 'false',
    'versionType': ?query.versionType,
    'language': ?query.language,
    'genre': ?query.genre,
    'mood': ?query.mood,
    'source': ?query.source,
    if (query.singing == 'solo') 'soloOnly': 'true',
    if (query.singing == 'chorus') 'chorusOnly': 'true',
    if (query.lyricsOnly) 'hasLyricsOnly': 'true',
    if (query.studioOnly) 'studioOnly': 'true',
    if (query.playableOnly) 'playableOnly': 'true',
    if (query.biliOnly) 'hasBiliOnly': 'true',
    if (query.sungOnly) 'performancesOnly': 'true',
  };

  Map<String, FmSession> _sessions(Object? raw) => _map(
    raw ?? const <String, Object?>{},
  ).map((key, value) => MapEntry(key, _session(value)));

  Future<FmFacets> facets(MusicSongQuery query) async {
    final body = _map(await _get('songs/facets', _songFilters(query)));
    Map<String, int> distribution(String key) => _map(
      body[key] ?? const <String, Object?>{},
    ).map((name, count) => MapEntry(name, _int(count)));
    return FmFacets(
      _int(body['total']),
      _counts(body['byYear'] ?? const [], 'year'),
      distribution('byMember'),
      playableTotal: _int(body['playableTotal']),
      studioTotal: _int(body['studioTotal']),
      biliTotal: _int(body['biliLinkedTotal']),
      lyricsTotal: _int(body['lyricsTotal']),
      worksTotal: _int(body['worksTotal']),
      sessionsTotal: _int(body['sessionsTotal']),
      byLanguage: distribution('byLanguage'),
      byGenre: distribution('byGenre'),
      byMood: distribution('byMood'),
      byVersionType: distribution('byVersionType'),
      bySource: distribution('bySource'),
    );
  }

  Future<FmPicks> picks({
    String? mood,
    String? genre,
    int batch = 0,
    int limit = 12,
  }) async {
    if (mood != null && genre != null) {
      throw ArgumentError('Choose either mood or genre');
    }
    final body = _map(
      await _get('songs/picks', {
        'mood': ?mood,
        'genre': ?genre,
        'batch': '$batch',
        'limit': '$limit',
      }),
    );
    return FmPicks(
      date: _date(body['date']) ?? (throw _invalid),
      batch: _int(body['batch']),
      items: _list(body['items'] ?? const [], _performance),
      sessions: _sessions(body['sessions']),
    );
  }

  Future<FmStats> stats({int? year}) async {
    final body = _map(await _get('stats', {'year': ?year?.toString()}));
    final totals = _map(body['totals']);
    return FmStats(
      generatedAt: DateTime.tryParse(_optional(body['generatedAt']) ?? ''),
      totals: (
        performances: _int(totals['performances']),
        works: _int(totals['works']),
        sessions: _int(totals['sessions']),
        playableAudio: _int(totals['playableAudio']),
        lyricsCount: _int(totals['lyricsCount']),
      ),
      byYear: _list(body['byYear'] ?? const [], (raw) {
        final row = _map(raw);
        return (
          year: _int(row['year']),
          performances: _int(row['performances']),
          sessions: _int(row['sessions']),
          works: _int(row['uniqueWorks']),
        );
      }),
      byLanguage: _list(body['byLanguage'] ?? const [], (raw) {
        final row = _map(raw);
        return (name: _string(row['language']), count: _int(row['count']));
      }),
      byMember: _list(body['byMember'] ?? const [], (raw) {
        final row = _map(raw);
        return (
          member: _string(row['member']),
          total: _int(row['total']),
          solo: _int(row['solo']),
          chorus: _int(row['chorus']),
        );
      }),
      topWorks: _list(body['topWorks'] ?? const [], _work),
      topCollaborations: _list(body['topCollaborations'] ?? const [], (raw) {
        final row = _map(raw);
        return (
          pair: _string(row['pair']),
          members: _strings(row['members']),
          count: _int(row['count']),
        );
      }),
    );
  }

  /// Current performances for saved ids, 500 at most per call.
  Future<FmLookup> lookup(Iterable<String> ids) async {
    final asked = ids.toSet().toList();
    if (asked.isEmpty) return const FmLookup({}, {});
    if (asked.length > 500) {
      throw const ApiFailure(ApiFailureKind.invalidRequest);
    }
    final body = _map(await _get('songs/lookup', {'ids': asked}));
    return FmLookup(
      {
        for (final MapEntry(:key, :value) in _map(body['performances']).entries)
          key: _performance(value),
      },
      {
        for (final MapEntry(:key, :value) in _map(body['removed']).entries)
          key: _removal(value),
      },
    );
  }

  /// What the radio has of the video [bvid]: performances that are clips or
  /// uploads of it, or the sessions it is a replay of.
  Future<FmVideoMatches> byBvid(String bvid) async {
    final body = _map(await _get('songs/by-bvid/$bvid'));
    return (
      performances: _list(body['performances'], _performance),
      sessions: _list(body['sessions'], (raw) {
        final row = _map(raw);
        return (
          id: _string(row['id']),
          date: _date(row['date']) ?? (throw _invalid),
          title: _optional(row['title']) ?? '',
        );
      }),
    );
  }

  /// One performance with its other versions and sources. A removed one
  /// fails as [ApiFailureKind.notFound] with code `removed`.
  Future<FmPerformance> song(String id) async =>
      _performance(await _get('songs/${Uri.encodeComponent(id)}'));

  Future<FmOnThisDay> onThisDay(String monthDay, {int limit = 12}) async {
    final body = _map(
      await _get('on-this-day', {'monthDay': monthDay, 'limit': '$limit'}),
    );
    return FmOnThisDay(
      _string(body['monthDay']),
      _int(body['total']),
      _list(body['items'], _performance),
      sessionFrames: _map(
        body['sessionFrames'] ?? const <String, Object?>{},
      ).map((key, value) => MapEntry(key, _string(value))),
    );
  }

  Future<FmPage<FmWork>> works(
    MusicWorkQuery query, {
    String? cursor,
    int limit = 40,
  }) async => _page(
    await _get('works', {
      'language': ?query.language,
      'genre': ?query.genre,
      if (query.originalOnly) 'original': 'true',
      if (query.studioOnly) 'studio': 'true',
      'q': ?_search(query.q),
      if (query.members.isNotEmpty) 'members': query.members,
      'sort': query.sort,
      'limit': '$limit',
      'cursor': ?cursor,
    }),
    _work,
  );

  Future<FmWork> work(String id) async =>
      _work(await _get('works/${Uri.encodeComponent(id)}'));

  Future<FmPage<FmSession>> sessions(
    MusicSessionQuery query, {
    String? cursor,
    int limit = 30,
  }) async => _page(
    await _get('sessions', {
      'q': ?_search(query.q),
      if (query.members.isNotEmpty) 'members': query.members,
      'year': ?query.year,
      if (query.songsOnly) 'hasSongs': 'true',
      'sort': query.sort,
      'limit': '$limit',
      'cursor': ?cursor,
    }),
    _session,
  );

  /// A session by id or by `YYYY-MM-DD` (the day's longest).
  Future<FmSession> session(String idOrDate) async =>
      _session(await _get('sessions/${Uri.encodeComponent(idOrDate)}'));

  Future<List<FmMember>> members() async =>
      _list(await _get('members'), _member);

  Future<FmMember> member(String name) async =>
      _member(await _get('members/${Uri.encodeComponent(name)}'));

  Future<List<FmCatalogPlaylist>> playlists() async =>
      _list(await _get('playlists'), _playlist);

  Future<FmCatalogPlaylist> playlist(String id) async =>
      _playlist(await _get('playlists/${Uri.encodeComponent(id)}'));

  /// Lyrics for performance [id], timed to [source] (an audio source kind)
  /// when given.
  Future<FmLyrics> lyrics(String id, {String? source}) async {
    final body = _map(
      await _get('lyrics/${Uri.encodeComponent(id)}', {'source': ?source}),
    );
    return FmLyrics(
      text: _optional(body['lrcText']),
      wordTimings: {
        for (final entry in _map(
          body['wordTimings'] ?? const <String, Object?>{},
        ).entries)
          int.parse(entry.key): [
            for (final word in _map(entry.value)['words'] as List)
              if (word case [
                final String part,
                final int start,
                final int duration,
              ])
                (text: part, startMs: start, durationMs: duration),
          ],
      },
      audioSource: _optional(body['audioSourceKind']),
      live: body['hasLiveTimeline'] == true,
      offsets: {
        for (final MapEntry(:key, :value) in _map(
          body['sourceOffsets'] ?? const <String, Object?>{},
        ).entries)
          if (value is num) key: value.toDouble(),
      },
    );
  }

  // -------------------------------------------------------------------------

  Future<Object?> _get(String path, [Map<String, Object?>? query]) async {
    try {
      final response = await _dio.getUri<Object?>(
        _root.resolveUri(Uri(path: path, queryParameters: query)),
      );
      return response.data;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        throw const ApiFailure(ApiFailureKind.timeout);
      }
      final status = error.response?.statusCode;
      throw switch (status) {
        null => const ApiFailure(ApiFailureKind.offline),
        404 => const ApiFailure(ApiFailureKind.notFound),
        410 => const ApiFailure(ApiFailureKind.notFound, code: 'removed'),
        429 => const ApiFailure(ApiFailureKind.rateLimited),
        >= 500 => const ApiFailure(ApiFailureKind.unavailable),
        >= 400 => const ApiFailure(ApiFailureKind.invalidRequest),
        _ => const ApiFailure(ApiFailureKind.invalidResponse),
      };
    }
  }

  FmPage<T> _page<T>(
    Object? raw,
    T Function(Object?) item, {
    Map<String, FmSession> sessions = const {},
  }) {
    final body = _map(raw);
    return FmPage(
      _list(body['items'], item),
      _int(body['total']),
      _optional(body['nextCursor']),
      sessions: sessions,
    );
  }

  FmPerformance _performance(Object? raw) {
    final body = _map(raw);
    final anchors = body['replayAnchors'];
    final performance = FmPerformance(
      artistConfidence: _optional(body['artistConfidence']),
      verificationState: _optional(body['verificationState']),
      sources: _strings(body['sources']),
      year: _int(body['year']),
      popularityScore: (body['popularityScore'] as num?)?.toDouble() ?? 0,
      id: _string(body['id']),
      workId: _string(body['workId']),
      sessionId: _optional(body['sessionId']),
      title: _string(body['title']),
      canonicalTitle: _optional(body['canonicalTitle']) ?? '',
      chineseTitle: _optional(body['chineseTitle']),
      originalArtist: _optional(body['originalArtist']),
      language: _optional(body['language']) ?? '',
      genre: _optional(body['genre']) ?? '',
      isOriginal: body['isOriginal'] == true,
      date: _date(body['date']),
      members: _strings(body['members']),
      graduated: body['hasGraduatedMember'] == true,
      duration: Duration(milliseconds: _int(body['durationMs'])),
      status: _optional(body['status']) ?? '',
      versionType: _string(body['versionType']),
      studio: body['isStudioMastered'] == true,
      neteaseId: _optional(body['neteaseSongId']),
      studioNeteaseId: _optional(body['studioNeteaseSongId']),
      biliBvid: _optional(body['biliBvid']),
      biliPage: _positive(body['biliPage']),
      biliStart: _seconds(body['biliStartSec']) ?? Duration.zero,
      biliEnd: _seconds(body['biliEndSec']),
      videoBvid: body.containsKey('videoBvid')
          ? _optional(body['videoBvid'])
          : _optional(body['biliBvid']),
      neteaseStart: _seconds(body['neteaseStartSec']) ?? Duration.zero,
      neteaseEnd: _seconds(body['neteaseEndSec']),
      replayBvid: _optional(body['replayBvid']),
      replayTitle: _optional(body['replayTitle']),
      cover: _optional(body['coverUrl']),
      frame: _optional(body['frame']),
      hasAudio: body['hasAudio'] == true,
      hasLyrics: body['hasLyrics'] == true,
      audioCdn: switch (body['audioCdn']) {
        {
          'file': final String file,
          'sourceId': final String sourceId,
          'page': final int page,
          'startMs': final int startMs,
          'endMs': final int? endMs,
        }
            when RegExp(r'^[a-f0-9]{24}\.(mp3|m4a)$').hasMatch(file) =>
          (
            file: file,
            sourceId: sourceId,
            page: page,
            startMs: startMs,
            endMs: endMs,
          ),
        _ => null,
      },
      audioHealth: body['audioHealthMask'] is int
          ? body['audioHealthMask'] as int
          : 15,
      trackOrder: body['sessionTrackOrder'] is int
          ? body['sessionTrackOrder'] as int
          : null,
      versions: body['workPerformanceCount'] is int
          ? body['workPerformanceCount'] as int
          : 1,
      anchors: anchors == null ? const [] : _list(anchors, _anchor),
      siblings: body['siblingPerformances'] == null
          ? const []
          : _list(body['siblingPerformances'], _performance),
      records: body['sourceRecords'] == null
          ? const []
          : _list(body['sourceRecords'], (raw) {
              final record = _map(raw);
              return FmSourceRecord(
                _string(record['sourceKind']),
                Uri.tryParse(_optional(record['url']) ?? ''),
                _optional(record['title']) ?? '',
                _optional(record['author']),
              );
            }),
    );
    _seen.remove(performance.id);
    _seen[performance.id] = performance;
    if (_seen.length > 2000) _seen.remove(_seen.keys.first);
    return performance;
  }

  FmReplayAnchor _anchor(Object? raw) {
    final body = _map(raw);
    return FmReplayAnchor(
      confidence: (body['confidence'] as num?)?.toDouble() ?? 0,
      kind: _string(body['targetKind']),
      bvid: _string(body['targetBvid']),
      page: _positive(body['targetPage']),
      seq: _int(body['seq']),
      sourceKind: _optional(body['sourceKind']),
      sourceStart: Duration(milliseconds: _int(body['sourceStartMs'])),
      sourceEnd: Duration(milliseconds: _int(body['sourceEndMs'])),
      start: Duration(milliseconds: _int(body['targetStartMs'])),
      end: Duration(milliseconds: _int(body['targetEndMs'])),
      alternate: body['alternateSourceRange'] == true,
    );
  }

  FmRemoval _removal(Object? raw) {
    final body = _map(raw);
    return FmRemoval(
      _string(body['id']),
      _optional(body['title']) ?? '',
      _optional(body['reason']) ?? '',
      date: _date(body['date']),
    );
  }

  FmWork _work(Object? raw) {
    final body = _map(raw);
    return FmWork(
      artistConfidence: _optional(body['artistConfidence']),
      hasAudio: body['hasAudio'] == true,
      memberLatestPerformanceId: _optional(body['memberLatestPerformanceId']),
      memberPreferredPerformanceId: _optional(
        body['memberPreferredPerformanceId'],
      ),
      id: _string(body['id']),
      title: _string(body['canonicalTitle']),
      chineseTitle: _optional(body['chineseTitle']),
      originalArtist: _optional(body['originalArtist']),
      aliases: _strings(body['aliases']),
      language: _optional(body['language']) ?? '',
      genre: _optional(body['genre']) ?? '',
      mood: _optional(body['mood']) ?? '',
      isOriginal: body['isOriginal'] == true,
      count: _int(body['performanceCount']),
      firstDate: _date(body['firstDate']),
      lastDate: _date(body['lastDate']),
      members: _strings(body['members']),
      hasStudio: body['hasStudio'] == true,
      hasLyrics: body['hasLyrics'] == true,
      latestPerformanceId: _optional(body['latestPerformanceId']),
      cover: _optional(body['coverUrl']),
      frame: _optional(body['frame']),
      memberCount: body['memberPerformanceCount'] is int
          ? body['memberPerformanceCount'] as int
          : null,
      performances: body['performances'] == null
          ? const []
          : _list(body['performances'], _performance),
      adaptedFromArtist: _optional(body['adaptedFromArtist']),
    );
  }

  FmSession _session(Object? raw) {
    final body = _map(raw);
    final duration = body['replayDurationSec'];
    return FmSession(
      replayBvid: _optional(body['replayBvid']),
      previewSongs: _list(body['previewSongs'] ?? const [], (raw) {
        final song = _map(raw);
        return (
          title: _string(song['title']),
          hasAudio: song['hasAudio'] == true,
        );
      }),
      id: _string(body['id']),
      date: _date(body['date']) ?? (throw _invalid),
      title: _optional(body['title']) ?? '',
      host: _optional(body['hostMember']),
      members: _strings(body['members']),
      replayUrl: switch (_optional(body['replayUrl'])) {
        final url? => Uri.tryParse(url),
        null => null,
      },
      replayCover: _optional(body['replayCover']),
      frame: _optional(body['frame']),
      replayDuration: duration is num
          ? Duration(seconds: duration.round())
          : null,
      eventTag: _optional(body['eventTag']) ?? '',
      songCount: _int(body['songCount']),
      performances: body['performances'] == null
          ? const []
          : _list(body['performances'], _performance),
      replays: body['replaySources'] == null
          ? const []
          : _list(body['replaySources'], _replay),
      segments: body['unidentifiedSegments'] == null
          ? const []
          : _list(body['unidentifiedSegments'], _segment),
    );
  }

  FmReplaySource _replay(Object? raw) {
    final body = _map(raw);
    return FmReplaySource(
      startMs: _int(body['startMs']),
      endMs: body['endMs'] == null ? null : _int(body['endMs']),
      alignedOffsetMs: body['alignedOffsetMs'] == null
          ? null
          : _int(body['alignedOffsetMs']),
      pageCount: _positive(body['pageCount']),
      alignedIntervals: _list(body['alignedIntervals'] ?? const [], (raw) {
        final interval = _map(raw);
        return (
          sourceStartMs: _int(interval['sourceStartMs']),
          sourceEndMs: _int(interval['sourceEndMs']),
          offsetMs: _int(interval['offsetMs']),
        );
      }),
      bvid: _string(body['bvid']),
      page: _positive(body['page']),
      partTitle: _optional(body['partTitle']),
      uploader: _optional(body['uploaderName']) ?? '',
      tier: _optional(body['tier']) ?? '',
      primary: body['isPrimary'] == true,
      title: _optional(body['title']) ?? '',
      duration: _seconds(body['durationSec']) ?? Duration.zero,
      cover: _optional(body['coverUrl']),
      url:
          Uri.tryParse(_optional(body['url']) ?? '') ??
          biliVideoLink(_string(body['bvid'])),
    );
  }

  FmSegment _segment(Object? raw) {
    final body = _map(raw);
    return FmSegment(
      id: _string(body['id']),
      bvid: _string(body['bvid']),
      page: _positive(body['page']),
      start: Duration(milliseconds: _int(body['startMs'])),
      end: Duration(milliseconds: _int(body['endMs'])),
      guess: _optional(body['bestGuessTitle']),
      members: _strings(body['members']),
    );
  }

  FmMember _member(Object? raw) {
    final body = _map(raw);
    return FmMember(
      name: _string(body['name']),
      englishName: _optional(body['englishName']) ?? '',
      avatar: _optional(body['avatarUrl']),
      performances: _int(body['performanceCount']),
      works: _int(body['workCount']),
      sessions: _int(body['sessionCount']),
      solos: _int(body['soloCount']),
      firstDate: _date(body['firstDate']),
      lastDate: _date(body['lastDate']),
      byYear: body['byYear'] == null
          ? const []
          : _counts(body['byYear'], 'year'),
      topWorks: body['topWorks'] == null
          ? const []
          : _list(body['topWorks'], _work),
      partners: body['collaborations'] == null
          ? const []
          : _list(body['collaborations'], (raw) {
              final item = _map(raw);
              return (name: _string(item['name']), count: _int(item['count']));
            }),
      recentSessions: body['recentSessions'] == null
          ? const []
          : _list(body['recentSessions'], _session),
      originalWorks: body['originalWorks'] == null
          ? const []
          : _list(body['originalWorks'], _work),
    );
  }

  FmCatalogPlaylist _playlist(Object? raw) {
    final body = _map(raw);
    return FmCatalogPlaylist(
      id: _string(body['id']),
      title: _string(body['title']),
      description: _optional(body['description']) ?? '',
      category: _optional(body['category']) ?? '',
      cover: _optional(body['coverUrl']),
      songCount: _int(body['songCount']),
      duration: Duration(milliseconds: _int(body['totalDurationMs'])),
      items: body['items'] == null
          ? const []
          : _list(body['items'], _performance),
    );
  }

  static const _invalid = ApiFailure(ApiFailureKind.invalidResponse);

  static Map<String, Object?> _map(Object? raw) =>
      raw is Map<String, Object?> ? raw : throw _invalid;

  static List<T> _list<T>(Object? raw, T Function(Object?) item) =>
      raw is List<Object?> ? List.unmodifiable(raw.map(item)) : throw _invalid;

  static String _string(Object? raw) =>
      raw is String && raw.isNotEmpty ? raw : throw _invalid;

  static String? _optional(Object? raw) =>
      raw is String && raw.isNotEmpty ? raw : null;

  static List<String> _strings(Object? raw) => raw == null
      ? const []
      : _list(raw, (item) => item is String ? item : throw _invalid);

  static int _int(Object? raw) => switch (raw) {
    final int value => value,
    final double value when value.isFinite => value.round(),
    _ => 0,
  };

  static int _positive(Object? raw) => raw is int && raw > 0 ? raw : 1;

  static Duration? _seconds(Object? raw) => raw is num && raw.isFinite
      ? Duration(milliseconds: (raw * 1000).round())
      : null;

  static DateTime? _date(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (match == null) return null;
    final [year, month, day] = [
      for (var i = 1; i <= 3; i++) int.parse(match.group(i)!),
    ];
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  static List<({int year, int count})> _counts(Object? raw, String key) =>
      _list(raw, (item) {
        final body = _map(item);
        return (year: _int(body[key]), count: _int(body['count']));
      });
}
