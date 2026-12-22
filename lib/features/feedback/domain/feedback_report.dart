/// What can be wrong with one song of the radio. The names are sent as they
/// are.
enum MusicIssue {
  playback('播放不了'),
  audio('声音有问题'),
  clip('片段切错了'),
  info('歌曲信息不对'),
  lyrics('歌词不对'),
  other('其他');

  const MusicIssue(this.label);
  final String label;
}

final _bvid = RegExp('BV[0-9A-Za-z]{10}');
final _shortLink = RegExp(r'https://b23\.tv/[0-9A-Za-z]+');

/// The first video id in [text], which may be a whole share message.
String? pastedBvid(String text) => _bvid.firstMatch(text)?[0];

/// One message to the site's feedback queue. [detail] holds only what the
/// person wrote; what the app adds by itself goes in [context].
class FeedbackReport {
  FeedbackReport._({
    required this.targetType,
    required this.targetId,
    required this.reason,
    required String detail,
    this.kind,
    this.bvid,
    this.context = const {},
  }) : detail = detail.trim();

  /// Something wrong with the performance [id].
  FeedbackReport.song({
    required String id,
    required MusicIssue issue,
    required String detail,
    required Map<String, Object> context,
  }) : this._(
         targetType: 'fm',
         targetId: id,
         reason: 'content_issue',
         kind: issue.name,
         detail: detail,
         context: context,
       );

  /// A version the radio does not have. [video] is whatever was pasted: its
  /// video id or, without one, its b23.tv link is sent on its own; other
  /// words lead the [note].
  factory FeedbackReport.missing({
    required String video,
    required String note,
    required Map<String, Object> context,
  }) {
    final bvid = pastedBvid(video);
    final link = bvid == null ? _shortLink.firstMatch(video)?.group(0) : null;
    return FeedbackReport._(
      targetType: 'fm',
      targetId: 'fm-missing',
      reason: 'content_issue',
      kind: 'missing',
      bvid: bvid,
      detail: bvid == null && link == null ? '${video.trim()}\n$note' : note,
      context: {...context, 'link': ?link},
    );
  }

  /// Anything else about the radio.
  FeedbackReport.radio(String detail, {required Map<String, Object> context})
    : this._(
        targetType: 'fm',
        targetId: 'fm-general',
        reason: 'other',
        kind: 'other',
        detail: detail,
        context: context,
      );

  /// Anything about the app as a whole.
  FeedbackReport.app(String detail)
    : this._(
        targetType: 'dynamic',
        targetId: 'app-feedback',
        reason: 'other',
        detail: detail,
      );

  final String targetType;
  final String targetId;
  final String reason;
  final String? kind;
  final String? bvid;
  final String detail;
  final Map<String, Object> context;
}
