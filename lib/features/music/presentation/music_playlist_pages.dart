import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/library_models.dart';
import '../../library/presentation/library_common.dart';
import '../application/music_providers.dart';
import '../domain/music_track.dart';
import 'music_widgets.dart';

/// Asks for a name and makes a playlist of [tracks]; null when cancelled or
/// refused.
Future<String?> createMusicPlaylist(
  BuildContext context,
  WidgetRef ref, [
  List<MusicTrack> tracks = const [],
]) async {
  final repository = ref.read(libraryRepositoryProvider);
  final name = await requestLibraryName(
    context,
    title: '新建歌单',
    maxLength: MusicPlaylist.nameLimit,
  );
  if (name == null || !context.mounted) return null;
  String? id;
  await libraryAction(
    context,
    () async => id = await repository.createMusicPlaylist(name, tracks),
  );
  return id;
}

/// A playlist's cover: its first song's cover, or the plain one while
/// empty.
class _PlaylistCover extends StatelessWidget {
  const _PlaylistCover({required this.playlist, required this.size});
  final MusicPlaylist playlist;
  final double size;
  @override
  Widget build(BuildContext context) {
    final first = playlist.first;
    return MusicCover(
      members: first?.members ?? const [],
      cover: first?.cover,
      frame: first?.frame,
      trackId: first?.id,
      size: size,
      radius: AppTokens.smallRadius,
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.playlist,
    required this.onTap,
    this.trailing,
  });
  final MusicPlaylist playlist;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// Where a hairline between two rows starts: under the name.
  static const dividerIndent = 76.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppPressable(
      onTap: onTap,
      radius: AppTokens.controlRadius,
      pressScale: 0.985,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            _PlaylistCover(playlist: playlist, size: 44),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${playlist.count} 首',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ),
            ),
            trailing ??
                Icon(
                  AppIcons.disclosure,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
          ],
        ),
      ),
    );
  }
}

Widget _divided(int index, Widget row) => index == 0
    ? row
    : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(indent: _PlaylistRow.dividerIndent),
          row,
        ],
      );

/// Every playlist of the owner, the newest made first.
class MusicPlaylistsPage extends ConsumerWidget {
  const MusicPlaylistsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(musicPlaylistsProvider);
    final theme = Theme.of(context);
    void create() => unawaited(createMusicPlaylist(context, ref));
    Widget content(BuildContext context) {
      final items = playlists.valueOrNull;
      if (items == null) {
        return playlists.hasError
            ? Center(child: Text('歌单读取失败', style: theme.textTheme.titleMedium))
            : SingleChildScrollView(
                padding: pageInsets(context, top: 8),
                child: const AppLoading.list(),
              );
      }
      if (items.isEmpty) {
        return AppEmpty(
          icon: AppIcons.playlists,
          title: '还没有歌单',
          actionLabel: '新建歌单',
          onAction: create,
        );
      }
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: pageInsets(context, top: 8),
            sliver: DecoratedSliver(
              decoration: AppCard.decorationOf(context, lift: false),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, index) => _divided(
                  index,
                  Material(
                    type: MaterialType.transparency,
                    child: _PlaylistRow(
                      playlist: items[index],
                      onTap: () =>
                          context.go('/music/playlists/${items[index].id}'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: const Text('歌单'),
        actions: [
          if (playlists.valueOrNull?.isNotEmpty ?? false)
            AppButton.withIcon(
              tonal: true,
              onPressed: create,
              icon: const Icon(AppIcons.add),
              label: const Text('新建'),
            ),
        ],
      ),
      body: Builder(builder: content),
    );
  }
}

/// One playlist: a header to play it all or shuffled, then its songs in
/// its own order. 整理 turns the rows into ones that drag and leave.
class MusicPlaylistPage extends ConsumerStatefulWidget {
  const MusicPlaylistPage({super.key, required this.id});
  final String id;
  @override
  ConsumerState<MusicPlaylistPage> createState() => _MusicPlaylistPageState();
}

class _MusicPlaylistPageState extends ConsumerState<MusicPlaylistPage> {
  /// The songs as arranged so far while 整理 is on, ahead of the store.
  List<MusicTrack>? _arranging;

  Future<void> _store(Future<void> Function() write) =>
      libraryAction(context, write);

  void _move(int from, int to) {
    final songs = _arranging!;
    setState(() => songs.insert(to, songs.removeAt(from)));
    final order = [for (final song in songs) song.id];
    final repository = ref.read(libraryRepositoryProvider);
    unawaited(_store(() => repository.orderMusicPlaylist(widget.id, order)));
  }

  void _remove(MusicTrack track) {
    if (_arranging != null) {
      setState(() => _arranging!.remove(track));
    }
    final repository = ref.read(libraryRepositoryProvider);
    unawaited(
      _store(() => repository.removeFromMusicPlaylist(widget.id, track.id)),
    );
  }

  Future<void> _rename(MusicPlaylist playlist) async {
    if (!mounted) return;
    final repository = ref.read(libraryRepositoryProvider);
    final name = await requestLibraryName(
      context,
      initial: playlist.name,
      title: '重命名歌单',
      maxLength: MusicPlaylist.nameLimit,
    );
    if (name == null || !mounted) return;
    await _store(() => repository.renameMusicPlaylist(widget.id, name));
  }

  Future<void> _delete(MusicPlaylist playlist) async {
    if (!mounted) return;
    final repository = ref.read(libraryRepositoryProvider);
    final router = GoRouter.of(context);
    if (!await confirmLibraryAction(
          context,
          '删除歌单「${playlist.name}」？',
          body: '歌单里的歌不会从收藏和下载里移除。',
          confirmLabel: '删除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    if (await libraryAction(
      context,
      () => repository.deleteMusicPlaylist(widget.id),
    )) {
      router.go('/music/playlists');
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(musicPlaylistsProvider);
    final playlist = playlists.valueOrNull
        ?.where((item) => item.id == widget.id)
        .firstOrNull;
    final stored = ref.watch(musicPlaylistTracksProvider(widget.id));
    final currentId = ref.watch(
      musicAudioHandlerProvider.select((h) => h.current?.id),
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tracks = _arranging ?? stored.valueOrNull ?? const <MusicTrack>[];
    void play({int start = 0, bool shuffle = false}) => unawaited(
      ref
          .read(musicAudioHandlerProvider)
          .playTracks(tracks, start: start, shuffle: shuffle),
    );

    Widget content(BuildContext context) {
      if (playlist == null || !stored.hasValue) {
        return playlists.isLoading || stored.isLoading
            ? SingleChildScrollView(
                padding: pageInsets(context, top: 8),
                child: const AppLoading.list(),
              )
            : Center(
                child: Text(
                  playlist == null ? '这个歌单已经删除' : '歌单读取失败',
                  style: theme.textTheme.titleMedium,
                ),
              );
      }
      final insets = pageInsets(context, top: 8);
      final arranging = _arranging != null;
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: insets.copyWith(bottom: 12),
            sliver: SliverToBoxAdapter(
              child: AppCard(
                child: Row(
                  children: [
                    _PlaylistCover(playlist: playlist, size: 56),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${tracks.length} 首',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTheme.tabular,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              AppButton.withIcon(
                                primary: true,
                                onPressed: tracks.isEmpty
                                    ? null
                                    : () => play(shuffle: false),
                                icon: const Icon(AppIcons.play),
                                label: const Text('播放全部'),
                              ),
                              AppButton.withIcon(
                                tonal: true,
                                onPressed: tracks.isEmpty
                                    ? null
                                    : () => play(shuffle: true),
                                icon: const Icon(AppIcons.shuffle),
                                label: const Text('随机播放'),
                              ),
                              AppButton.withIcon(
                                tonal: !arranging,
                                selected: arranging,
                                onPressed: tracks.isEmpty && !arranging
                                    ? null
                                    : () => setState(
                                        () => _arranging = arranging
                                            ? null
                                            : [...tracks],
                                      ),
                                icon: Icon(
                                  arranging ? AppIcons.check : AppIcons.reorder,
                                ),
                                label: Text(arranging ? '完成' : '整理'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (tracks.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    '在歌曲的菜单里选「加入歌单」',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                insets.left,
                0,
                insets.right,
                insets.bottom,
              ),
              sliver: DecoratedSliver(
                decoration: AppCard.decorationOf(context, lift: false),
                sliver: arranging
                    ? SliverReorderableList(
                        itemCount: tracks.length,
                        onReorderItem: _move,
                        itemBuilder: (context, index) => _ArrangeRow(
                          key: ValueKey(tracks[index].id),
                          track: tracks[index],
                          index: index,
                          onRemove: () => _remove(tracks[index]),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: tracks.length,
                        itemBuilder: (context, index) {
                          final track = tracks[index];
                          return musicSongDivided(
                            index,
                            AppSwipeActions(
                              key: ValueKey(track.id),
                              actions: [
                                AppSwipeAction(
                                  label: '移出',
                                  icon: AppIcons.delete,
                                  destructive: true,
                                  onTrigger: () => _remove(track),
                                ),
                              ],
                              child: MusicSongTile(
                                track: track,
                                selected: track.id == currentId,
                                onPlay: () => play(start: index),
                              ),
                            ),
                            count: tracks.length,
                          );
                        },
                      ),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: Text(playlist?.name ?? '歌单'),
        actions: [
          if (playlist != null)
            AppMenu(
              tooltip: '歌单操作',
              icon: AppIcons.more,
              items: [
                AppMenuItem(
                  icon: AppIcons.edit,
                  label: '重命名',
                  onSelected: () => unawaited(_rename(playlist)),
                ),
                AppMenuItem(
                  icon: AppIcons.delete,
                  label: '删除歌单',
                  destructive: true,
                  onSelected: () => unawaited(_delete(playlist)),
                ),
              ],
            ),
        ],
      ),
      body: Builder(builder: content),
    );
  }
}

/// A song while its playlist is being arranged: it leaves by the cross
/// and moves by the handle.
class _ArrangeRow extends StatelessWidget {
  const _ArrangeRow({
    super.key,
    required this.track,
    required this.index,
    required this.onRemove,
  });
  final MusicTrack track;
  final int index;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            MusicCover(
              members: track.members,
              cover: track.cover,
              frame: track.frame,
              trackId: track.id,
              size: 40,
              radius: AppTokens.smallRadius,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    [
                      if (track.singers.isNotEmpty) track.singers,
                      if (track.dateLabel.isNotEmpty) track.dateLabel,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ),
            ),
            AppButton.icon(
              tooltip: '移出歌单',
              onPressed: onRemove,
              icon: const Icon(AppIcons.close, size: 18),
            ),
            ReorderableDragStartListener(
              index: index,
              child: Tooltip(
                message: '拖动调整顺序',
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    AppIcons.dragHandle,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Offers the owner's playlists, and a new one, to put [track] into.
Future<void> showMusicPlaylistPicker(BuildContext context, MusicTrack track) =>
    showAppPanel<void>(
      context: context,
      maxWidth: 480,
      heightFactor: .6,
      builder: (_) =>
          _PlaylistPicker(track: track, toast: captureAppToast(context)),
    );

class _PlaylistPicker extends ConsumerWidget {
  const _PlaylistPicker({required this.track, required this.toast});
  final MusicTrack track;

  /// Captures the toast host from the caller, which outlives the panel.
  final AppToastCallback toast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(musicPlaylistsProvider).valueOrNull ?? const [];
    final holding = ref.watch(musicPlaylistsWithProvider(track.id)).valueOrNull;
    final theme = Theme.of(context);
    void done(String name) {
      Navigator.of(context).pop();
      toast('已加入歌单 $name');
    }

    Future<void> add(MusicPlaylist playlist) async {
      final repository = ref.read(libraryRepositoryProvider);
      if (await libraryAction(
            context,
            () => repository.addToMusicPlaylist(playlist.id, [track]),
          ) &&
          context.mounted) {
        done(playlist.name);
      }
    }

    Future<void> create() async {
      final repository = ref.read(libraryRepositoryProvider);
      final name = await requestLibraryName(
        context,
        title: '新建歌单',
        maxLength: MusicPlaylist.nameLimit,
      );
      if (name == null || !context.mounted) return;
      if (await libraryAction(
            context,
            () => repository.createMusicPlaylist(name, [track]),
          ) &&
          context.mounted) {
        done(name);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(child: Text('加入歌单', style: theme.textTheme.titleLarge)),
              AppButton.withIcon(
                tonal: true,
                onPressed: () => unawaited(create()),
                icon: const Icon(AppIcons.add),
                label: const Text('新建歌单'),
              ),
            ],
          ),
        ),
        Expanded(
          child: playlists.isEmpty
              ? Center(
                  child: Text(
                    '还没有歌单',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Material(
                  type: MaterialType.transparency,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      final held = holding?.contains(playlist.id) ?? false;
                      return _divided(
                        index,
                        _PlaylistRow(
                          playlist: playlist,
                          onTap: held || holding == null
                              ? null
                              : () => unawaited(add(playlist)),
                          trailing: held
                              ? Text(
                                  '已在歌单中',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

/// Puts the song into a playlist, beside its heart in the player.
class MusicPlaylistButton extends StatelessWidget {
  const MusicPlaylistButton({super.key, required this.track});
  final MusicTrack track;
  @override
  Widget build(BuildContext context) => AppButton.icon(
    tooltip: '加入歌单',
    onPressed: () => unawaited(showMusicPlaylistPicker(context, track)),
    icon: const Icon(AppIcons.addToPlaylist),
  );
}
