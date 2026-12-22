import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/page_heading.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import 'music_browse_views.dart';
import 'music_feedback_panel.dart';
import 'music_playlists_view.dart';
import 'music_radio_view.dart';
import 'music_review_view.dart';
import 'music_sessions_view.dart';
import 'music_songs_view.dart';
import 'music_works_view.dart';

/// The 电台 tab: the root title over six sections, each its own scrolling
/// page. The section is the route's `tab` query, so the sidebar and links
/// can open one directly.
class MusicPage extends StatelessWidget {
  const MusicPage({super.key, this.section = MusicSection.radio});
  final MusicSection section;

  @override
  Widget build(BuildContext context) {
    final header = _MusicHeading(section: section);
    return Scaffold(
      // The shell's backdrop shows through the main pages.
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar.root(title: const Text('电台')),
      body: switch (section) {
        MusicSection.radio => MusicRadioView(header: header),
        MusicSection.songs => MusicSongsView(header: header),
        MusicSection.sessions => MusicSessionsView(header: header),
        MusicSection.works => MusicWorksView(header: header),
        MusicSection.playlists => MusicPlaylistsView(header: header),
        MusicSection.review => MusicReviewView(header: header),
      },
    );
  }
}

class _MusicHeading extends ConsumerWidget {
  const _MusicHeading({required this.section});
  final MusicSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final gutter = AppTokens.gutter(constraints.maxWidth);
      final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
      final segments = AppSegments<MusicSection>(
        values: MusicSection.values,
        labelOf: (section) => section.label,
        selected: section,
        onChanged: (next) => context.go(musicSectionPath(next)),
      );
      final width = 56 * MusicSection.values.length * scale;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          gutter,
          MediaQuery.paddingOf(context).top + 8,
          gutter,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RootHeading(
              title: '电台',
              fadeOutOnScroll: true,
              actions: [
                AppButton.withIcon(
                  tonal: true,
                  icon: const Icon(AppIcons.feedback),
                  label: const Text('反馈'),
                  onPressed: () => unawaited(
                    showMusicFeedback(
                      context,
                      track: ref.read(musicAudioHandlerProvider).current,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Six segments keep a usable width each: past the page's width
            // they slide sideways rather than squeeze.
            if (constraints.maxWidth - gutter * 2 >= width)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(width: width, child: segments),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: SizedBox(width: width, child: segments),
              ),
          ],
        ),
      );
    },
  );
}
