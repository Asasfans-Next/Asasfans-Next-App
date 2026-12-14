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
import '../../../shared/widgets/media_image_policy.dart';
import '../../../shared/widgets/page_heading.dart';
import '../application/music_browse.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_cover.dart';

/// The music page's head: a dark stage with the newest session on it,
/// in the dark theme's colours whichever theme the page is in. Edge to edge
/// and up under the status bar on a window without a sidebar, where the
/// library's cards rise over its lower edge; a banner beside the sidebar.
class MusicStage extends ConsumerWidget {
  const MusicStage({required this.session, required this.banner, super.key});

  /// The newest session from the radio; null until loaded.
  final FmSession? session;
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
    final more = ref.watch(musicMoreMembersProvider);
    final tracks = session == null
        ? const <MusicTrack>[]
        : musicVisible(
            [for (final performance in session.performances) performance.track],
            more: more,
          );
    final songCount = session == null
        ? 0
        : (session.performances.isNotEmpty ? tracks.length : session.songCount);
    final members = session == null
        ? const <String>[]
        : (session.members.isNotEmpty
              ? session.members
              : [
                  ...{for (final track in tracks) ...track.members},
                ]);
    final detail = [
      if (members.isNotEmpty) members.join('、'),
      '$songCount 首',
    ].join(' · ');
    final bg = light ? AppTokens.pageDark : AppTokens.contentDark;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    final stage = Theme(
      data: AppTheme.resolve(
        Brightness.dark,
        boldText: MediaQuery.boldTextOf(context),
        highContrast: MediaQuery.highContrastOf(context),
      ),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          return ColoredBox(
            color: bg,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final disc = (constraints.maxHeight * .92).clamp(180.0, 300.0);
                final stillHeight = math.max(
                  0.0,
                  constraints.maxHeight - top - 28 - 20,
                );
                final stillWidth = banner
                    ? math.min(
                        stillHeight * 16 / 9,
                        constraints.maxWidth * .44,
                      )
                    : constraints.maxWidth;
                final stillUrl = session == null
                    ? null
                    : musicImageUrl(
                        cover: session.replayCover,
                        frame: session.frame,
                        pixels: stillWidth * dpr,
                      );

                Widget vinylBackdrop() => PositionedDirectional(
                  end: -disc * .34,
                  bottom: -disc * .12,
                  child: RepaintBoundary(
                    child: MusicCover(
                      members: members,
                      size: disc,
                      radius: disc / 2,
                    ),
                  ),
                );

                final infoColumn = Column(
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
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _sessionDateLabel(session.date, today),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppButton.withIcon(
                        primary: true,
                        onPressed: tracks.isEmpty
                            ? null
                            : () => unawaited(
                                ref
                                    .read(musicAudioHandlerProvider)
                                    .playTracks(tracks),
                              ),
                        icon: const Icon(AppIcons.play),
                        label: const Text('播放这天'),
                      ),
                    ],
                  ],
                );

                if (banner && stillUrl != null && stillWidth >= 160) {
                  final decodeW = MediaImagePolicy.decodeWidth(stillWidth, dpr);
                  final decodeH = MediaImagePolicy.decodeWidth(
                    stillWidth * 9 / 16,
                    dpr,
                  );
                  final frameFallback = ColoredBox(
                    color: colors.surfaceContainerHigh,
                    child: Center(
                      child: Icon(
                        AppIcons.music,
                        size: 32,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  );
                  return Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      gutter,
                      top,
                      gutter,
                      20,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: infoColumn),
                        const SizedBox(width: 24),
                        // Sit clear of the floating 电台 button in the top-right.
                        Padding(
                          padding: const EdgeInsets.only(top: 28),
                          child: Align(
                            alignment: AlignmentDirectional.bottomEnd,
                            child: SizedBox(
                              width: stillWidth,
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: DecoratedBox(
                                  position: DecorationPosition.foreground,
                                  decoration: ShapeDecoration(
                                    shape: AppShape.border(
                                      AppTokens.controlRadius,
                                      side: BorderSide(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                  ),
                                  child: AppShape.clip(
                                    AppTokens.controlRadius,
                                    Image(
                                      image: CoverDecodeImage(
                                        MediaImagePolicy.previewSource(
                                          stillUrl,
                                        ),
                                        width: decodeW,
                                        height: decodeH,
                                      ),
                                      fit: BoxFit.cover,
                                      alignment: Alignment.center,
                                      gaplessPlayback: true,
                                      frameBuilder:
                                          (
                                            _,
                                            child,
                                            imageFrame,
                                            wasSynchronouslyLoaded,
                                          ) =>
                                              wasSynchronouslyLoaded ||
                                                  imageFrame != null
                                              ? child
                                              : frameFallback,
                                      errorBuilder: (_, _, _) => frameFallback,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final hasFullBleedStill = !banner && stillUrl != null;
                final decodeW = MediaImagePolicy.decodeWidth(
                  constraints.maxWidth,
                  dpr,
                );
                final decodeH = MediaImagePolicy.decodeWidth(
                  constraints.maxHeight,
                  dpr,
                );

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasFullBleedStill)
                      Image(
                        image: CoverDecodeImage(
                          MediaImagePolicy.previewSource(stillUrl),
                          width: decodeW,
                          height: decodeH,
                        ),
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        gaplessPlayback: true,
                        frameBuilder:
                            (_, child, imageFrame, wasSynchronouslyLoaded) {
                              if (!wasSynchronouslyLoaded &&
                                  imageFrame == null) {
                                return Stack(
                                  fit: StackFit.expand,
                                  children: [vinylBackdrop()],
                                );
                              }
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  child,
                                  // Neutral dark scrim so typography and the
                                  // top bar stay legible with no colour wash.
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: AlignmentDirectional.centerStart,
                                        end: AlignmentDirectional.centerEnd,
                                        colors: [
                                          bg.withValues(alpha: .90),
                                          bg.withValues(alpha: .68),
                                          bg.withValues(alpha: .46),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                        errorBuilder: (_, _, _) => Stack(
                          fit: StackFit.expand,
                          children: [vinylBackdrop()],
                        ),
                      )
                    else
                      vinylBackdrop(),
                    Padding(
                      padding: EdgeInsetsDirectional.fromSTEB(
                        gutter,
                        top,
                        hasFullBleedStill ? gutter : gutter + disc * .58,
                        banner ? 20 : overlap + 16,
                      ),
                      child: infoColumn,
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

  static String _sessionDateLabel(DateTime date, DateTime today) {
    final weekday = '一二三四五六日'[date.weekday - 1];
    return date.year != today.year
        ? '${date.year}年${date.month}月${date.day}日 星期$weekday'
        : '${date.month}月${date.day}日 星期$weekday';
  }
}
