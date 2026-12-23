import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/music_providers.dart';
import '../data/asfm_api.dart';
import '../domain/music_track.dart';
import 'music_browse_views.dart';
import 'music_personal_playlists.dart';
import 'music_cards.dart';
import 'music_song_tile.dart';

// The pieces the session, work, member and playlist pages share.

Widget musicDetailPage<T>(
  WidgetRef ref,
  String title,
  AutoDisposeFutureProvider<T> provider,
  List<Widget> Function(T data) slivers,
) {
  final body = ref
      .watch(provider)
      .when<Widget>(
        loading: () => const SliverToBoxAdapter(child: AppLoading.list()),
        error: (error, _) => SliverFillRemaining(
          hasScrollBody: false,
          child: musicBrowseError(error, title, () => ref.invalidate(provider)),
        ),
        data: (data) => SliverMainAxisGroup(slivers: slivers(data)),
      );
  return Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppPageBar(title: Text(title)),
    body: Builder(
      builder: (context) => CustomScrollView(
        slivers: [SliverPadding(padding: pageInsets(context), sliver: body)],
      ),
    ),
  );
}

List<MusicTrack> musicDetailTracks(WidgetRef ref, List<FmPerformance> items) =>
    [for (final item in items) item.track];

Widget musicHeading(
  BuildContext context,
  Widget Function(double size) leading,
  String title,
  List<String> lines,
) {
  final theme = Theme.of(context);
  final info = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      Text(title, style: theme.textTheme.titleLarge),
      for (final line in lines)
        Text(
          line,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: AppTheme.tabular,
          ),
        ),
    ],
  );
  return LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 280 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.5) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Center(child: leading(box.maxWidth.clamp(0.0, 200.0))),
            info,
          ],
        );
      }
      return Row(
        spacing: 16,
        children: [
          leading((box.maxWidth * .3).clamp(84.0, 200.0)),
          Expanded(child: info),
        ],
      );
    },
  );
}

/// 播放全部 and 随机播放 over the playable tracks of [tracks]; both are off
/// while none can play. 加入歌单 and the page's own [trailing] follow as icons.
class MusicPlayActions extends ConsumerWidget {
  const MusicPlayActions({
    super.key,
    required this.tracks,
    this.fromReplay = false,
    this.allowAdd = true,
    this.playSemantics,
    this.trailing = const [],
  });
  final List<MusicTrack> tracks;

  /// Queues that start from a session play from its replay where they can.
  final bool fromReplay;
  final bool allowAdd;

  /// What a screen reader says for 播放全部, such as 播放本场 12 首曲目.
  final String? playSemantics;

  /// The page's own icon buttons, after 加入歌单.
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playable = musicPlayableTracks(ref, tracks).isNotEmpty;
    void play(bool shuffle) =>
        playMusicAll(ref, tracks, shuffle: shuffle, fromReplay: fromReplay);

    final playAll = Semantics(
      label: playSemantics,
      excludeSemantics: playSemantics != null,
      button: true,
      child: AppButton.withIcon(
        primary: true,
        icon: const Icon(AppIcons.play),
        label: const Text('播放全部'),
        onPressed: playable ? () => play(false) : null,
      ),
    );
    final shuffle = playable ? () => play(true) : null;
    final icons = [
      if (allowAdd && tracks.isNotEmpty)
        AppButton.icon(
          tonal: true,
          tooltip: '加入歌单',
          icon: const Icon(AppIcons.enqueue),
          onPressed: () => addToMusicPlaylist(context, tracks.map((v) => v.id)),
        ),
      ...trailing,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // One line on a phone: 随机播放 keeps its words while they fit.
        final words =
            108 * MediaQuery.textScalerOf(context).scale(14) / 14 * 2 +
            12 +
            48 * icons.length;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: playAll),
            const SizedBox(width: 8),
            if (box.maxWidth >= words)
              AppButton.withIcon(
                tonal: true,
                icon: const Icon(AppIcons.shuffle),
                label: const Text('随机播放'),
                onPressed: shuffle,
              )
            else
              AppButton.icon(
                tonal: true,
                tooltip: '随机播放',
                icon: const Icon(AppIcons.shuffle),
                onPressed: shuffle,
              ),
            const SizedBox(width: 4),
            ...icons,
          ],
        );
      },
    );
  }
}

/// [count] tracks of [tracks] from [start] as one song card, under an
/// optional [heading]. A row plays the whole of [tracks] from itself.
Widget musicDetailSongs(
  BuildContext context,
  List<MusicTrack> tracks, {
  int start = 0,
  int? count,
  String? heading,
  String empty = '暂无歌曲',
  MusicSongPlace place = MusicSongPlace.list,
  String? Function(MusicTrack track)? noteOf,
  bool fromReplay = false,
}) {
  final length = count ?? tracks.length;
  if (length == 0) {
    return SliverToBoxAdapter(child: AppEmpty(title: empty, compact: true));
  }
  return SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(
            top: heading == null ? 12 : 20,
            bottom: heading == null ? 0 : 8,
          ),
          child: heading == null
              ? null
              : Text(heading, style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
      DecoratedSliver(
        decoration: AppCard.decorationOf(context, lift: false),
        sliver: SliverList.builder(
          itemCount: length,
          itemBuilder: (context, index) {
            final track = tracks[start + index];
            return musicSongDivided(
              index,
              Consumer(
                builder: (context, ref, _) => MusicSongTile(
                  track: track,
                  place: place,
                  note: noteOf?.call(track),
                  selected: ref.watch(
                    musicAudioHandlerProvider.select(
                      (handler) => handler.current?.id == track.id,
                    ),
                  ),
                  onPlay: () => playMusicList(
                    ref,
                    tracks,
                    start + index,
                    fromReplay: fromReplay,
                  ),
                ),
              ),
              count: length,
            );
          },
        ),
      ),
    ],
  );
}
