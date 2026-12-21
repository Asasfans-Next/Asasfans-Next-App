import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/platform/external_link_service.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/keyword_marks.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../library/application/library_providers.dart';
import '../../account/application/main_account_providers.dart';
import '../../library/presentation/library_common.dart';
import '../application/music_audio_handler.dart';
import '../application/music_browse.dart';
import '../application/music_downloads.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';
import 'music_cover.dart';
import 'music_personal_playlists.dart';
import 'music_session_page.dart';

Future<void> _openExternalLink(
  ExternalLinkService links,
  AppToastCallback toast,
  Uri link,
  String failureMessage,
) async {
  final opened = await links.open(link);
  if (!opened) {
    toast(failureMessage);
  }
}

/// Opens a song's video or replay outside the app and, once the system
/// takes it, pauses the radio, as the web radio does.
Future<void> openMusicWatch({
  required ExternalLinkService links,
  required MusicAudioHandler handler,
  required AppToastCallback toast,
  required Uri link,
  required String failure,
}) async {
  if (!await links.open(link)) {
    toast(failure);
  } else if (handler.playing) {
    await handler.pause();
  }
}

Future<void> _openMusicSearchWith(
  ExternalLinkService links,
  AppToastCallback toast,
  MusicTrack track, {
  required bool replay,
}) => _openExternalLink(
  links,
  toast,
  musicSearchLink(
    track,
    replay: replay,
    mobile: Platform.isAndroid || Platform.isIOS,
  ),
  '暂时无法打开 B 站搜索',
);

Future<void> _downloadMusicWith(
  AppToastCallback? toast,
  MusicDownloads downloads,
  MusicTrack track,
) async {
  final failure = await downloads.download(track);
  if (failure != null) {
    toast?.call(failure);
  }
}

/// Saves [track] on this device, saying so when it fails.
Future<void> downloadMusic(
  BuildContext context,
  MusicDownloads downloads,
  MusicTrack track,
) => _downloadMusicWith(
  // A card gone by now still has its song saved, without a word.
  context.mounted ? captureAppToast(context) : null,
  downloads,
  track,
);

/// Removes the saved copy of [track] after asking.
Future<void> deleteMusicDownload(
  BuildContext context,
  MusicDownloads downloads,
  MusicTrack track,
) async {
  if (!context.mounted) return;
  final toast = captureAppToast(context);
  final confirmed = await showAppConfirm(
    context,
    title: '删除「${track.title}」的下载？',
    confirmLabel: '删除',
    destructive: true,
  );
  if (!confirmed) return;
  final failure = await downloads.delete(track.id);
  if (failure != null) {
    toast(failure);
  }
}

/// Download, its progress (a tap cancels), or the saved state (a tap
/// offers to delete).
class MusicDownloadButton extends ConsumerWidget {
  const MusicDownloadButton({super.key, required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(musicDownloadsProvider);
    final progress = downloads.progressOf(track.id);
    final colors = Theme.of(context).colorScheme;
    if (progress != null) {
      return AppButton.icon(
        tooltip: '取消下载',
        onPressed: () => downloads.cancel(track.id),
        icon: AppLoading.inline(
          size: 22,
          value: progress == 0 ? null : progress,
        ),
      );
    }
    final saved = downloads.of(track.id) != null;
    return AppButton.icon(
      tooltip: saved ? '已下载，点按删除' : '下载到本机',
      onPressed: !downloads.loaded
          ? null
          : saved
          ? () => unawaited(deleteMusicDownload(context, downloads, track))
          : () => unawaited(downloadMusic(context, downloads, track)),
      icon: Icon(
        saved ? AppIcons.downloaded : AppIcons.download,
        color: saved ? colors.primary : null,
      ),
    );
  }
}

/// The heart beside a song: kept songs are listed under 我的收藏.
class MusicFavoriteButton extends ConsumerWidget {
  const MusicFavoriteButton({
    super.key,
    required this.track,
    this.confirm = false,
  });
  final MusicTrack track;

  /// A list row says 已收藏 with 撤销 when it keeps a song; the players'
  /// hearts do not.
  final bool confirm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(musicFavoriteIdsProvider);
    final kept = ids.valueOrNull?.contains(track.id) ?? false;
    return AppButton.icon(
      tooltip: kept ? '取消收藏' : '收藏',
      onPressed: ids.hasValue
          ? () => unawaited(
              confirm && !kept
                  ? _keepWithUndo(
                      captureAppToast(context),
                      ProviderScope.containerOf(context, listen: false),
                      track,
                    )
                  : libraryAction(
                      context,
                      () => ref
                          .read(libraryRepositoryProvider)
                          .setMusicFavorite(track, !kept),
                    ),
            )
          : null,
      icon: Icon(
        kept ? AppIcons.favoriteOn : AppIcons.favorite,
        color: kept ? AppTheme.brand : null,
      ),
    );
  }
}

/// Keeps [track] and says 已收藏 with 撤销, which takes it back out unless
/// the signed-in account changed in between.
Future<void> _keepWithUndo(
  AppToastCallback toast,
  ProviderContainer container,
  MusicTrack track,
) async {
  final owner = container.read(collectionOwnerProvider);
  final kept = await libraryWrite(
    toast,
    () =>
        container.read(libraryRepositoryProvider).setMusicFavorite(track, true),
  );
  if (!kept) return;
  toast(
    '已收藏',
    actionLabel: '撤销',
    onAction: () {
      if (container.read(collectionOwnerProvider) != owner) {
        toast('登录状态已经变化，撤销没有执行');
        return;
      }
      unawaited(
        libraryWrite(
          toast,
          () => container
              .read(libraryRepositoryProvider)
              .setMusicFavorite(track, false),
        ),
      );
    },
  );
}

Future<void> copyMusicLink(Uri link, AppToastCallback toast) async {
  try {
    await Clipboard.setData(ClipboardData(text: link.toString()));
  } on PlatformException {
    toast('复制失败，请重试');
    return;
  }
  toast('已复制链接');
}

const musicVersionTypes = {
  'live_clip': ('直播切片', AppIcons.play),
  'studio_remix': ('录音室精修', AppIcons.vocalStudio),
  'official_cover': ('官方翻唱投稿', AppIcons.music),
  'official_mv': ('官方 MV', AppIcons.video),
  'live_replay': ('录播中截取', AppIcons.recordings),
  'original_recording': ('原创曲录音', AppIcons.followOn),
};

String musicTrackTag(
  String? type, {
  required bool original,
  bool versionOnly = false,
}) {
  if (original && !versionOnly) return '原创';
  return switch (type) {
    'studio_remix' || 'original_recording' => '录音室',
    'official_cover' => '官方翻唱',
    'official_mv' => 'MV',
    _ => '',
  };
}

/// The page a song row is listed on. A session's songs and a work's
/// versions leave out the menu's way back to that page, and a work's
/// versions name their singers first, as every row shares the title.
enum MusicSongPlace { list, session, work }

/// A song as a row: its cover, the title and who sang it, and on a wide row
/// the day and the length in columns of their own, then the heart and the
/// menu button. A tap anywhere plays from it; the cover of the song that is
/// on pauses and resumes it. A long press or a right click opens its menu.
/// Rows sit in one card with hairlines between them: [musicSongGroup], or
/// [musicSongDivided] in a lazy list.
class MusicSongTile extends ConsumerWidget {
  const MusicSongTile({
    super.key,
    required this.track,
    required this.onPlay,
    this.selected = false,
    this.keyword,
    this.availableWidth,
    this.place = MusicSongPlace.list,
    this.note,
    this.menu = const [],
  });
  final MusicTrack track;
  final VoidCallback onPlay;
  final bool selected;
  final MusicSongPlace place;

  /// Words after the date and version, such as where the song starts in the
  /// replay or the session a version was sung in.
  final String? note;

  /// This page's own menu items, after the usual ones, such as 从最近播放中删除.
  final List<AppMenuEntry> menu;

  /// What a search found this by, marked in the title.
  final String? keyword;

  /// Explicit tile width when laid out inside a multi-column card (such as
  /// Today's right column) rather than spanning the full window width.
  final double? availableWidth;

  /// Where a hairline between two rows starts: under the title, past the
  /// cover.
  static const dividerIndent = 64.0;

  /// From this width the day and the length stand in columns.
  static const columnsWidth = AppTokens.medium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved = ref.watch(
      musicDownloadsProvider.select((d) => d.of(track.id) != null),
    );
    final playable = musicTrackPlayable(ref, track);
    // The song that is on pauses and resumes; one that cannot play does
    // nothing.
    void tap() {
      final handler = ref.read(musicAudioHandlerProvider);
      if (handler.current?.id == track.id) {
        unawaited(handler.playing ? handler.pause() : handler.play());
      } else if (playable) {
        onPlay();
      }
    }

    Future<void> openMenu(Offset position) async {
      // Capture every dependency before awaiting so menu actions keep working
      // even if this row unmounts while the menu is open.
      final container = ProviderScope.containerOf(context, listen: false);
      final handler = ref.read(musicAudioHandlerProvider);
      final links = ref.read(externalLinkServiceProvider);
      final downloads = ref.read(musicDownloadsProvider);
      final lookup = ref.read(musicLookupProvider);
      final visibleMonth = ref.read(visibleMonthProvider.notifier);
      final selectedDay = ref.read(selectedCalendarDayProvider.notifier);
      final rootNavigator = Navigator.of(context, rootNavigator: true);
      final router = GoRouter.maybeOf(context);
      final toast = captureAppToast(context);

      // A record not cached yet is asked for at most two seconds, so the menu
      // still opens offline; without one the song has no source to download.
      FmPerformance? current;
      try {
        current = await lookup
            .current(track.id)
            .timeout(const Duration(seconds: 2));
      } on Object {
        current = null;
      }

      final progress = downloads.progressOf(track.id);
      final isSaved = downloads.of(track.id) != null;
      final kept =
          container
              .read(musicFavoriteIdsProvider)
              .valueOrNull
              ?.contains(track.id) ??
          false;
      final canDownload =
          progress != null ||
          isSaved ||
          (current != null &&
              await downloads
                  .canDownload(track)
                  .catchError((Object _) => false));

      if (!context.mounted) return;
      await showAppContextMenu(
        context,
        position: position,
        items: [
          ..._songMenuItems(
            context: context,
            container: container,
            track: track,
            current: current,
            canDownload: canDownload,
            playable: isSaved || (current?.hasAudio ?? true),
            kept: kept,
            place: place,
            handler: handler,
            links: links,
            downloads: downloads,
            visibleMonth: visibleMonth,
            selectedDay: selectedDay,
            rootNavigator: rootNavigator,
            router: router,
            toast: toast,
          ),
          ...menu,
        ],
      );
    }

    final windowWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowWidth =
        availableWidth ?? (windowWidth - AppTokens.gutter(windowWidth) * 2);
    // Keep multi-column mode only when title, date, and duration all have room.
    final columns =
        rowWidth >= columnsWidth && rowWidth >= 380 * textScale.clamp(1.0, 1.8);
    final showMenu = columns || rowWidth >= 300;
    final effectiveSpan =
        (availableWidth ?? windowWidth) - (showMenu && !columns ? 48 : 0);
    // On narrow phones, narrow cards, or enlarged text, split singers and
    // date/duration onto two lines so singers are not squeezed out by the date.
    final twoLineSubtitle = !columns && effectiveSpan < 180 * textScale + 150;
    final columnWidthScale = textScale.clamp(1.0, 1.5);
    final dateColumnWidth = 96.0 * columnWidthScale;
    final durationColumnWidth = 48.0 * columnWidthScale;

    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );
    final byWork = place == MusicSongPlace.work;
    final title = byWork
        ? (track.singers.isEmpty ? 'A-SOUL' : track.singers)
        : track.title;
    final singers = byWork ? '' : track.singers;
    final date = track.dateLabel;
    final record =
        ref.read(asfmApiProvider).seen(track.id) ??
        (saved ? ref.watch(musicCurrentProvider(track.id)).valueOrNull : null);
    final version = musicTrackTag(
      record?.versionType ?? track.versionType,
      original: record?.isOriginal ?? false,
      versionOnly: byWork,
    );
    final duration = track.duration > Duration.zero
        ? musicDuration(track.duration)
        : '';
    final tail = [
      if (!columns && date.isNotEmpty) date,
      if (note case final note? when note.isNotEmpty) note,
    ].join(' · ');
    final columnStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
      fontFeatures: AppTheme.tabular,
    );

    final Widget subtitle = twoLineSubtitle
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (singers.isNotEmpty)
                Text(
                  singers,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: detailStyle,
                ),
              if (saved || date.isNotEmpty || duration.isNotEmpty) ...[
                if (singers.isNotEmpty) const SizedBox(height: 1),
                Wrap(
                  spacing: 8,
                  runSpacing: 1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (saved || date.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (saved) ...[
                            Icon(
                              AppIcons.downloaded,
                              size: 14,
                              color: colors.primary,
                              semanticLabel: '已下载',
                            ),
                            if (date.isNotEmpty) const SizedBox(width: 3),
                          ],
                          if (date.isNotEmpty)
                            Flexible(
                              child: Text(
                                date,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: detailStyle,
                              ),
                            ),
                        ],
                      ),
                    if (duration.isNotEmpty)
                      Text(duration, maxLines: 1, style: detailStyle),
                  ],
                ),
              ],
            ],
          )
        : Row(
            children: [
              if (saved) ...[
                Icon(
                  AppIcons.downloaded,
                  size: 14,
                  color: colors.primary,
                  semanticLabel: '已下载',
                ),
                const SizedBox(width: 3),
              ],
              if (singers.isNotEmpty)
                Flexible(
                  child: Text(
                    singers,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // As wide as what is shown, with no gap before the day once
                    // it is cut.
                    textWidthBasis: TextWidthBasis.longestLine,
                    style: detailStyle,
                  ),
                ),
              if (tail.isNotEmpty)
                singers.isEmpty
                    ? Flexible(
                        child: Text(
                          tail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: detailStyle,
                        ),
                      )
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.max(
                            80.0,
                            (effectiveSpan - 164.0) * .75,
                          ),
                        ),
                        child: Text(
                          ' · $tail',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: detailStyle,
                        ),
                      ),
            ],
          );

    return Padding(
      // The highlight and the press sit inside the card's edge.
      padding: const EdgeInsets.all(4),
      child: AppPressable(
        onTap: tap,
        onLongPressAt: (position) => unawaited(openMenu(position)),
        onSecondaryTapAt: (position) => unawaited(openMenu(position)),
        radius: AppTokens.controlRadius,
        pressScale: 0.985,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer.withValues(alpha: .55)
                : null,
            borderRadius: BorderRadius.circular(AppTokens.controlRadius),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            child: Row(
              children: [
                _SongCover(track: track, selected: selected, onPlay: tap),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text.rich(
                              keywordMarks(
                                title,
                                keyword,
                                TextStyle(color: colors.primary),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? colors.primary
                                    : playable
                                    ? null
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (version.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(
                              version,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1),
                      subtitle,
                    ],
                  ),
                ),
                if (columns) ...[
                  const SizedBox(width: 16),
                  SizedBox(
                    width: dateColumnWidth,
                    child: Text(date, maxLines: 1, style: columnStyle),
                  ),
                  SizedBox(
                    width: durationColumnWidth,
                    child: Text(
                      duration,
                      maxLines: 1,
                      textAlign: TextAlign.end,
                      style: columnStyle,
                    ),
                  ),
                  const SizedBox(width: 16),
                ] else
                  const SizedBox(width: 4),
                MusicFavoriteButton(track: track, confirm: true),
                if (showMenu)
                  Builder(
                    builder: (button) => AppButton.icon(
                      tooltip: '曲目操作',
                      onPressed: () {
                        final box = button.findRenderObject()! as RenderBox;
                        unawaited(
                          openMenu(
                            box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                          ),
                        );
                      },
                      icon: Icon(AppIcons.more, color: colors.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of a song list card, under a hairline unless it is the first;
/// for lazy lists inside a DecoratedSliver with [AppCard.decorationOf].
/// When [count] is provided, clips outer card corners at the first/last rows
/// so swipe trays stay inside the card radius.
Widget musicSongDivided(int index, Widget row, {int? count}) {
  var item = row;
  if (count != null && (index == 0 || index == count - 1)) {
    item = ClipRRect(
      borderRadius: BorderRadius.vertical(
        top: index == 0
            ? const Radius.circular(AppTokens.cardRadius)
            : Radius.zero,
        bottom: index == count - 1
            ? const Radius.circular(AppTokens.cardRadius)
            : Radius.zero,
      ),
      child: row,
    );
  }
  return index == 0
      ? item
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(indent: MusicSongTile.dividerIndent),
            item,
          ],
        );
}

/// Song rows in one card, a hairline between each two, as the settings and
/// library lists are drawn.
Widget musicSongGroup(List<Widget> rows) => AppCard(
  padding: EdgeInsets.zero,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, row) in rows.indexed) ...[
        if (index > 0) const Divider(indent: MusicSongTile.dividerIndent),
        row,
      ],
    ],
  ),
);

/// A song's cover, which is also its play button: a tap plays from it, or,
/// for the song that is on, pauses and resumes it.
class _SongCover extends ConsumerWidget {
  const _SongCover({
    required this.track,
    required this.selected,
    required this.onPlay,
  });
  final MusicTrack track;
  final bool selected;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!selected) {
      return MusicCoverButton(
        members: track.members,
        cover: track.cover,
        frame: track.frame,
        trackId: track.id,
        label: '播放',
        onTap: onPlay,
      );
    }
    // Rebuilt for play and pause only, not every tick of the position.
    final (playing, loading) = ref.watch(
      musicAudioHandlerProvider.select((h) => (h.playing, h.loading)),
    );
    final handler = ref.read(musicAudioHandlerProvider);
    return MusicCoverButton(
      members: track.members,
      cover: track.cover,
      frame: track.frame,
      trackId: track.id,
      label: playing ? '暂停' : '继续播放',
      mark: playing ? AppIcons.pause : AppIcons.play,
      loading: loading,
      onTap: loading ? null : (playing ? handler.pause : handler.play),
    );
  }
}

AppMenuItem musicFeedbackItem(
  ProviderContainer container,
  AppToastCallback toast,
  MusicTrack track,
  String id,
) => AppMenuItem(
  icon: AppIcons.feedback,
  label: '反馈播放异常',
  onSelected: () async {
    try {
      await reportMusicTrack(container, track, id);
      toast('已反馈《${track.title}》的播放问题');
    } catch (_) {
      toast('反馈失败，请稍后重试');
    }
  },
);

/// Builds song menu items from already-captured dependencies so actions run
/// safely after the menu closes, even if the originating row has unmounted.
List<AppMenuEntry> _songMenuItems({
  required BuildContext context,
  required ProviderContainer container,
  required MusicTrack track,
  required FmPerformance? current,
  required bool canDownload,
  required bool playable,
  required bool kept,
  required MusicSongPlace place,
  required MusicAudioHandler handler,
  required ExternalLinkService links,
  required MusicDownloads downloads,
  required StateController<DateTime> visibleMonth,
  required StateController<DateTime?> selectedDay,
  required NavigatorState rootNavigator,
  required GoRouter? router,
  required AppToastCallback toast,
}) {
  final workId = place == MusicSongPlace.work
      ? null
      : track.workId ?? current?.workId;
  final sessionId = place == MusicSongPlace.session
      ? null
      : track.sessionId ?? current?.sessionId;
  // On a session page the replay is the source picked there.
  final replayLink =
      (place == MusicSongPlace.session
          ? MusicSessionPage.replayLinkOf(context, track.id)
          : null) ??
      current?.replayLink;
  final videoLink = current?.videoLink;

  BuildContext? liveContext() {
    if (context.mounted) return context;
    final overlayContext = rootNavigator.overlay?.context;
    return overlayContext != null && overlayContext.mounted
        ? overlayContext
        : null;
  }

  final progress = downloads.progressOf(track.id);
  final saved = downloads.of(track.id) != null;

  return [
    // A song kept under an old id is anchored by its current one.
    if (asfmTrackPage(
          id: current?.id ?? track.id,
          sessionId: current?.sessionId ?? track.sessionId,
          workId: current?.workId ?? track.workId,
        )
        case final link?)
      AppMenuItem(
        icon: AppIcons.link,
        label: '复制链接',
        onSelected: () => copyMusicLink(link, toast),
      ),
    if (playable) ...[
      AppMenuItem(
        icon: AppIcons.playNext,
        label: '下一首播放',
        onSelected: () => unawaited(handler.playNext(track)),
      ),
      AppMenuItem(
        icon: AppIcons.enqueue,
        label: '加入队列',
        onSelected: () => unawaited(handler.addToQueue(track)),
      ),
    ],
    AppMenuItem(
      icon: kept ? AppIcons.favoriteOn : AppIcons.favorite,
      label: kept ? '取消收藏' : '收藏',
      onSelected: kept
          ? () => unawaited(
              libraryWrite(
                toast,
                () => container
                    .read(libraryRepositoryProvider)
                    .setMusicFavorite(track, false),
              ),
            )
          : () => unawaited(_keepWithUndo(toast, container, track)),
    ),
    AppMenuItem(
      icon: AppIcons.enqueue,
      label: '加入歌单',
      onSelected: () {
        final caller = liveContext();
        if (caller != null) {
          unawaited(addToMusicPlaylist(caller, [current?.id ?? track.id]));
        }
      },
    ),
    musicFeedbackItem(container, toast, track, current?.id ?? track.id),
    if (workId != null)
      AppMenuItem(
        icon: AppIcons.music,
        label: '去作品页',
        onSelected: () {
          rootNavigator.popUntil((route) => route is! PopupRoute);
          unawaited(router?.push(musicWorkPath(workId)));
        },
      ),
    if (sessionId != null)
      AppMenuItem(
        icon: AppIcons.bilibiliChannel,
        label: '去场次页',
        onSelected: () {
          rootNavigator.popUntil((route) => route is! PopupRoute);
          unawaited(router?.push(musicSessionPath(sessionId)));
        },
      ),
    if (videoLink != null)
      AppMenuItem(
        icon: AppIcons.watchExternal,
        label: '看视频',
        onSelected: () => unawaited(
          openMusicWatch(
            links: links,
            handler: handler,
            toast: toast,
            link: videoLink,
            failure: '暂时无法打开 B 站视频',
          ),
        ),
      ),
    if (replayLink != null)
      AppMenuItem(
        icon: AppIcons.recordings,
        label: '看录播',
        onSelected: () => unawaited(
          openMusicWatch(
            links: links,
            handler: handler,
            toast: toast,
            link: replayLink,
            failure: '暂时无法打开 B 站录播',
          ),
        ),
      )
    else if (videoLink == null)
      AppMenuItem(
        icon: AppIcons.recordings,
        label: '去 B 站搜录播',
        onSelected: () =>
            unawaited(_openMusicSearchWith(links, toast, track, replay: true)),
      ),
    if (track.date case final date?)
      AppMenuItem(
        icon: AppIcons.daySchedule,
        label: '看这天的日程',
        onSelected: () {
          final day = musicLocalDay(date);
          visibleMonth.state = DateTime.utc(day.year, day.month);
          selectedDay.state = day;
          rootNavigator.popUntil((route) => route is! PopupRoute);
          router?.go('/calendar');
        },
      ),
    if (progress != null)
      AppMenuItem(
        icon: AppIcons.close,
        label: '取消下载 ${(progress * 100).round()}%',
        onSelected: () => downloads.cancel(track.id),
      )
    else if (saved || canDownload)
      AppMenuItem(
        icon: saved ? AppIcons.delete : AppIcons.download,
        label: saved ? '删除下载' : '下载到本机',
        destructive: saved,
        enabled: downloads.loaded,
        onSelected: !downloads.loaded
            ? null
            : saved
            ? () {
                final target = liveContext();
                if (target != null) {
                  unawaited(deleteMusicDownload(target, downloads, track));
                }
              }
            : () => unawaited(_downloadMusicWith(toast, downloads, track)),
      ),
  ];
}

/// Every version of a song in a panel, newest first: one plays from there
/// on, or all of them.
Future<void> showMusicVersions(
  BuildContext context,
  String title,
  List<MusicTrack> versions,
) => showAppPanel<void>(
  context: context,
  maxWidth: 560,
  builder: (_) => _MusicVersionsPanel(title: title, versions: versions),
);

class _MusicVersionsPanel extends ConsumerWidget {
  const _MusicVersionsPanel({required this.title, required this.versions});
  final String title;
  final List<MusicTrack> versions;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(
      musicAudioHandlerProvider.select((handler) => handler.current?.id),
    );
    final handler = ref.read(musicAudioHandlerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  '$title · ${versions.length} 次',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              AppButton.withIcon(
                tonal: true,
                onPressed: versions.isEmpty
                    ? null
                    : () => unawaited(handler.playTracks(versions)),
                icon: const Icon(AppIcons.play),
                label: const Text('播放全部'),
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                sliver: DecoratedSliver(
                  decoration: AppCard.decorationOf(context, lift: false),
                  sliver: SliverList.builder(
                    itemCount: versions.length,
                    itemBuilder: (context, index) => musicSongDivided(
                      index,
                      MusicSongTile(
                        track: versions[index],
                        selected: versions[index].id == current,
                        onPlay: () =>
                            unawaited(handler.playPerformance(versions[index])),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
