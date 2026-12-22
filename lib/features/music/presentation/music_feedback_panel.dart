import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../feedback/application/feedback_providers.dart';
import '../../feedback/domain/feedback_report.dart';
import '../application/music_browse.dart';
import '../application/music_feedback.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_player_surfaces.dart';

enum _Topic {
  song('歌曲问题'),
  missing('缺少版本'),
  other('其他问题');

  const _Topic(this.label);
  final String label;
}

/// 电台反馈. With [track] it opens on what is wrong with that song, with
/// [issue] already picked; without one, on a version the radio lacks.
/// [page] is what the page it was opened from adds to the report, and [note]
/// starts the words about the missing version.
Future<void> showMusicFeedback(
  BuildContext context, {
  MusicTrack? track,
  MusicIssue? issue,
  Map<String, Object> page = const {},
  String note = '',
}) {
  // Tall enough for its longest topic, whatever the window's height.
  final height =
      560 *
      MediaQuery.textScalerOf(context).scale(1) /
      MediaQuery.sizeOf(context).height;
  final toast = captureAppToast(context);
  return showAppSheet<void>(
    context,
    detents: [height.clamp(.3, .86)],
    maxWidth: 520,
    builder: (_) => _FeedbackPanel(
      track: track,
      issue: issue,
      page: page,
      note: note,
      toast: toast,
    ),
  );
}

/// 补充缺少的版本, under a list that may lack one.
class MusicMissingButton extends StatelessWidget {
  const MusicMissingButton({super.key, this.page = const {}, this.note = ''});
  final Map<String, Object> page;
  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Center(
      child: AppButton.withIcon(
        tonal: true,
        icon: const Icon(AppIcons.add),
        label: const Text('补充缺少的版本'),
        onPressed: () =>
            unawaited(showMusicFeedback(context, page: page, note: note)),
      ),
    ),
  );
}

class _FeedbackPanel extends ConsumerStatefulWidget {
  const _FeedbackPanel({
    required this.track,
    required this.issue,
    required this.page,
    required this.note,
    required this.toast,
  });
  final MusicTrack? track;
  final MusicIssue? issue;
  final Map<String, Object> page;
  final String note;
  final AppToastCallback toast;

  @override
  ConsumerState<_FeedbackPanel> createState() => _FeedbackPanelState();
}

class _FeedbackPanelState extends ConsumerState<_FeedbackPanel> {
  late var _topic = widget.track == null ? _Topic.missing : _Topic.song;
  late var _issue = widget.issue;
  final _songNote = TextEditingController();
  final _video = TextEditingController();
  late final _missingNote = TextEditingController(text: widget.note);
  final _other = TextEditingController();

  /// How the song was playing as the panel opened, not when it is sent.
  late final Map<String, Object> _songContext;

  /// The video looked up, a moment after it is pasted.
  String? _bvid;
  Timer? _lookup;
  bool _sending = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    _songContext = switch (widget.track) {
      final track? => musicFeedbackContext(
        track,
        ref.read(musicAudioHandlerProvider),
      ),
      null => const {},
    };
  }

  @override
  void dispose() {
    _lookup?.cancel();
    _songNote.dispose();
    _video.dispose();
    _missingNote.dispose();
    _other.dispose();
    super.dispose();
  }

  void _videoChanged(String text) {
    final bvid = pastedBvid(text);
    _lookup?.cancel();
    setState(() {
      if (bvid != _bvid) _bvid = null;
    });
    if (bvid == null || bvid == _bvid) return;
    _lookup = Timer(
      AppTokens.emphasisMotion,
      () => setState(() => _bvid = bvid),
    );
  }

  bool get _ready => switch (_topic) {
    _Topic.song =>
      _issue != null &&
          (_issue != MusicIssue.other || _songNote.text.trim().isNotEmpty),
    _Topic.missing =>
      _video.text.trim().isNotEmpty || _missingNote.text.trim().isNotEmpty,
    _Topic.other => _other.text.trim().isNotEmpty,
  };

  FeedbackReport _report() {
    switch (_topic) {
      case _Topic.song:
        final id = widget.track!.id;
        return FeedbackReport.song(
          // A song kept under an old id is reported by its current one.
          id: ref.read(musicCurrentProvider(id)).valueOrNull?.id ?? id,
          issue: _issue!,
          detail: _songNote.text,
          context: _songContext,
        );
      case _Topic.missing:
        return FeedbackReport.missing(
          video: _video.text,
          note: _missingNote.text,
          context: widget.page,
        );
      case _Topic.other:
        return FeedbackReport.radio(_other.text, context: widget.page);
    }
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _failure = null;
    });
    try {
      await ref.read(feedbackRepositoryProvider).submit(_report());
      widget.toast('已收到反馈');
      // It may have been put away meanwhile.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    } on ApiFailure catch (failure) {
      final message = feedbackFailure(failure);
      if (mounted) {
        setState(() {
          _sending = false;
          _failure = message;
        });
      } else {
        widget.toast(message);
      }
    }
  }

  void _listen(FmPerformance song) {
    if (!song.hasAudio) return _leave(musicWorkPath(song.workId));
    unawaited(ref.read(musicAudioHandlerProvider).playPerformance(song.track));
    Navigator.of(context).pop();
  }

  /// Opens [path] in place of the panels, and of the player if that is on
  /// top.
  void _leave(String path) {
    final router = GoRouter.of(context);
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route is! PopupRoute);
    if (router.state.uri.path == '/music/player') {
      router
        ..pop()
        ..go(path);
    } else {
      unawaited(router.push(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    // Kept read while open, for the id to send.
    if (track != null) ref.watch(musicCurrentProvider(track.id));
    final fields = switch (_topic) {
      _Topic.song => [
        MusicNowPlaying(track: track!, cover: 44),
        const SizedBox(height: 16),
        AppChoiceWrap<MusicIssue?>(
          values: MusicIssue.values,
          labelOf: (issue) => issue!.label,
          selected: _issue,
          onChanged: (issue) => setState(() => _issue = issue),
        ),
        const SizedBox(height: 16),
        _field(
          _songNote,
          // 其他 says nothing without words.
          _issue == MusicIssue.other ? '遇到的问题或建议' : '补充说明（选填）',
        ),
      ],
      _Topic.missing => [
        TextField(
          controller: _video,
          enabled: !_sending,
          maxLength: 300,
          onChanged: _videoChanged,
          decoration: const InputDecoration(
            hintText: 'BV 号或 B 站链接',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        // Room for a pasted line without a video in front of it.
        _field(_missingNote, '歌名、日期、谁唱的', maxLength: 699),
        if (_bvid case final bvid?) _matches(bvid),
      ],
      _Topic.other => [_field(_other, '遇到的问题或建议')],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppPanelHeader(title: '电台反馈'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: AppSegments<_Topic>(
            values: [
              for (final topic in _Topic.values)
                if (topic != _Topic.song || track != null) topic,
            ],
            labelOf: (topic) => topic.label,
            selected: _topic,
            onChanged: _sending
                ? null
                : (topic) => setState(() {
                    _topic = topic;
                    _failure = null;
                  }),
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(_topic),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            children: fields,
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (_failure case final failure?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      failure,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                AppButton(
                  primary: true,
                  onPressed: _ready && !_sending ? _send : null,
                  child: Text(_sending ? '发送中' : '发送'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint, {
    int maxLength = 1000,
  }) => TextField(
    controller: controller,
    enabled: !_sending,
    minLines: 3,
    maxLines: 6,
    maxLength: maxLength,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(hintText: hint, counterText: ''),
  );

  /// What the radio already has of the video, to listen to or open.
  Widget _matches(String bvid) {
    final found = ref.watch(musicVideoProvider(bvid)).valueOrNull;
    if (found == null ||
        (found.performances.isEmpty && found.sessions.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppSection(
        children: [
          for (final song in found.performances)
            AppRow(
              leading: const Icon(AppIcons.play),
              title: const Text('这个视频已收录'),
              subtitle: Text(
                [
                  song.title,
                  if (song.track.dateLabel.isNotEmpty) song.track.dateLabel,
                ].join(' · '),
              ),
              onTap: () => _listen(song),
            ),
          for (final session in found.sessions)
            AppRow(
              leading: const Icon(AppIcons.recordings),
              title: Text(
                '这是 ${musicSessionDate(session.date).split(' ').first} '
                '${musicSessionTitle(session.title).name} 的录播',
              ),
              showChevron: true,
              onTap: () => _leave(musicSessionPath(session.id)),
            ),
        ],
      ),
    );
  }
}
