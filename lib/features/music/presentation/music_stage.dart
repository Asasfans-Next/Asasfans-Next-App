import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/time/local_date_provider.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/page_heading.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';

/// The music page's head: a dark stage with the newest day's record on it,
/// in the dark theme's colours whichever theme the page is in. Edge to edge
/// and up under the status bar on a window without a sidebar, where the
/// library's cards rise over its lower edge; a banner beside the sidebar.
class MusicStage extends ConsumerWidget {
  const MusicStage({required this.session, required this.banner, super.key});

  /// The newest day in the catalogue; null until the catalogue is read.
  final MusicSession? session;
  final bool banner;

  /// How far the cards after an edge-to-edge stage rise over it.
  static const overlap = 28.0;

  /// The stage's height: its words at the reader's text size, and on a
  /// phone the bars above them.
  static double extent(BuildContext context, {required bool banner}) {
    final scaler = MediaQuery.textScalerOf(context);
    final words =
        // The page title, which grows less than body text does.
        math.min(scaler.scale(32), 32 * 1.4) * 1.18 +
        28 +
        scaler.scale(12) * 1.3 +
        2 +
        scaler.scale(20) * 1.3 +
        2 +
        scaler.scale(12) * 1.35 +
        12 +
        math.max(40.0, scaler.scale(14) * 1.4 + 24);
    return banner
        ? 20 + words + 20
        : MediaQuery.paddingOf(context).top + 8 + words + 16 + overlap;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final light = Theme.of(context).brightness == Brightness.light;
    final gutter = banner
        ? 24.0
        : AppTokens.gutter(MediaQuery.sizeOf(context).width);
    final top = banner ? 20.0 : MediaQuery.paddingOf(context).top + 8;
    final session = this.session;
    final today = ref.watch(localDateProvider);
    final stage = Theme(
      data: AppTheme.resolve(
        Brightness.dark,
        boldText: MediaQuery.boldTextOf(context),
        highContrast: MediaQuery.highContrastOf(context),
      ),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return ColoredBox(
            color: light ? AppTokens.pageDark : AppTokens.contentDark,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // The record is as tall as the stage and half off its edge;
                // the words keep the rest of the width.
                final disc = (constraints.maxHeight * .92).clamp(180.0, 300.0);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    PositionedDirectional(
                      end: -disc * .34,
                      bottom: -disc * .12,
                      child: RepaintBoundary(
                        child: MusicCover(
                          members: session?.members ?? const [],
                          size: disc,
                          radius: disc / 2,
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsetsDirectional.fromSTEB(
                        gutter,
                        top,
                        gutter + disc * .58,
                        banner ? 20 : overlap + 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const RootHeading(
                            title: '音乐',
                            actions: [],
                            fadeOutOnScroll: true,
                          ),
                          const Spacer(),
                          if (session != null) ...[
                            Text(
                              '最新歌回',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              session.date.year != today.year
                                  ? '${session.date.year}年${session.date.month}月${session.date.day}日'
                                  : '${session.date.month}月${session.date.day}日 星期${'一二三四五六日'[session.date.weekday - 1]}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${session.members.join('、')} · ${session.tracks.length} 首',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                            const SizedBox(height: 12),
                            AppButton.withIcon(
                              primary: true,
                              onPressed: () => unawaited(
                                ref
                                    .read(musicAudioHandlerProvider)
                                    .playTracks(session.tracks),
                              ),
                              icon: const Icon(AppIcons.play),
                              label: const Text('播放这天'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
    if (banner) return AppShape.clip(AppTokens.cardRadius, stage);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: stage,
    );
  }
}
