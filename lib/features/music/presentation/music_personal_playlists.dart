import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../account/domain/main_account.dart';
import '../application/music_providers.dart';
import '../application/personal_playlists.dart';
import '../data/asfm_api.dart';
import '../domain/personal_playlist.dart';
import 'music_cards.dart';
import 'music_cover.dart';
import 'music_detail_views.dart';
import 'music_song_tile.dart';

String _message(Object? error) =>
    error is MainAccountFailure ? error.message : '歌单加载失败，请重试';

Future<String?> _input(
  BuildContext context,
  String title,
  String hint, {
  String initial = '',
}) {
  var value = initial;
  return showAppSheet<String>(
    context,
    detents: const [0.46, 0.85],
    builder: (context) {
      void accept() {
        if (value.trim().isNotEmpty) Navigator.of(context).pop(value.trim());
      }

      return AppToastKeepout(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: initial,
              autofocus: true,
              decoration: InputDecoration(hintText: hint),
              onChanged: (text) => value = text,
              onFieldSubmitted: (_) => accept(),
            ),
            const SizedBox(height: 16),
            AppButton(
              primary: true,
              onPressed: accept,
              child: const Text('确定'),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _openLink(BuildContext context) async {
  final text = await _input(context, '打开歌单', '粘贴歌单链接');
  if (!context.mounted || text == null) return;
  final key = parsePlaylistLink(text);
  if (key == null) {
    showAppToast(context, '请输入有效的 FM 歌单链接');
    return;
  }
  if (key.shared) {
    await context.push('/music/share', extra: key.id);
  } else {
    await context.push('/music/catalog/${Uri.encodeComponent(key.id)}');
  }
}

Future<void> addToMusicPlaylist(
  BuildContext context,
  Iterable<String> selection, {
  String scope = '已选演唱',
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final session = container.read(playlistSessionProvider);
  if (session == null) {
    await context.push('/mine/account');
    return;
  }
  final ids = selection.toSet().toList();
  final toast = captureAppToast(context);
  final router = GoRouter.maybeOf(context);
  final library = container.read(personalPlaylistsProvider)!;
  if (ids.length > 500) {
    toast('每张歌单最多 500 首');
    return;
  }
  final target = ids.isEmpty
      ? ''
      : await showAppSheet<String>(
          context,
          builder: (sheet) => Consumer(
            builder: (context, ref, _) {
              if (ref.watch(playlistSessionProvider)?.token != session.token) {
                return const AppEmpty(title: '请重新选择账号');
              }
              final lists = ref.watch(playlistShelfProvider);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('加入歌单', style: Theme.of(context).textTheme.titleLarge),
                  Text(
                    '$scope · ${ids.length} 首',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  AppButton.withIcon(
                    icon: const Icon(AppIcons.add),
                    label: const Text('新建歌单'),
                    tonal: true,
                    onPressed: () => Navigator.pop(sheet, ''),
                  ),
                  const SizedBox(height: 12),
                  lists.when(
                    loading: () => const AppLoading(),
                    error: (e, _) => AppError(
                      message: _message(e),
                      onRetry: () => ref.invalidate(playlistShelfProvider),
                    ),
                    data: (entries) => Column(
                      children: [
                        for (final e in entries)
                          AppRow(
                            title: Text(e.name),
                            value: Text('${e.count} 首'),
                            onTap: () => Navigator.pop(sheet, e.id),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
  if (target == null ||
      !context.mounted ||
      session.token != container.read(playlistSessionProvider)?.token) {
    return;
  }
  final name = target.isEmpty
      ? await _input(context, '新建歌单', '歌单名称，最多 40 字')
      : '';
  if (name == null ||
      !context.mounted ||
      session.token != container.read(playlistSessionProvider)?.token) {
    return;
  }
  try {
    final saved = await library.add(
      target.isEmpty ? newPlaylistId() : target,
      name,
      ids,
      create: target.isEmpty,
    );
    if (!context.mounted ||
        session.token != container.read(playlistSessionProvider)?.token) {
      return;
    }
    container.invalidate(playlistShelfProvider);
    container.invalidate(playlistDetailProvider((id: saved.id, shared: false)));
    void open() => router?.push('/music/personal/${saved.id}');
    if (ids.isEmpty) {
      open();
    } else {
      toast('已加入「${saved.name}」', actionLabel: '查看', onAction: open);
    }
  } on Object catch (e) {
    toast(_message(e));
  }
}

class PersonalPlaylistShelf extends ConsumerWidget {
  const PersonalPlaylistShelf({super.key, required this.search});
  final String search;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(playlistSessionProvider);
    final entries = ref.watch(playlistShelfProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('我的歌单', style: Theme.of(context).textTheme.titleLarge),
            Wrap(
              children: [
                AppButton.withIcon(
                  icon: const Icon(AppIcons.link),
                  label: const Text('粘贴链接'),
                  onPressed: () => _openLink(context),
                ),
                AppButton.withIcon(
                  tonal: true,
                  icon: const Icon(AppIcons.add),
                  label: const Text('新建歌单'),
                  onPressed: () => addToMusicPlaylist(context, const []),
                ),
              ],
            ),
          ],
        ),
        if (user != null)
          entries.when(
            loading: () => const AppLoading.inline(),
            error: (e, _) => AppError(
              message: _message(e),
              onRetry: () => ref.invalidate(playlistShelfProvider),
            ),
            data: (data) {
              final visible = data.where(
                (e) =>
                    e.name.toLowerCase().contains(search.trim().toLowerCase()),
              );
              if (visible.isEmpty) return const SizedBox.shrink();
              return AppSection(
                children: [
                  for (final e in visible)
                    AppRow(
                      leading: MusicCover(
                        trackId: e.firstId,
                        members: const [],
                        size: 44,
                      ),
                      leadingWidth: 44,
                      title: Text(e.name),
                      subtitle: Text(
                        '${e.count} 首 · ${e.shared ? "已分享" : "私有"}',
                      ),
                      showChevron: true,
                      onTap: () => context.push('/music/personal/${e.id}'),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// How a playlist is shown, until its page is left.
final _sort = StateProvider.autoDispose
    .family<({bool byDate, bool newest}), PlaylistKey>(
      (ref, key) => (byDate: false, newest: false),
    );

class MusicPersonalPage extends ConsumerWidget {
  const MusicPersonalPage({super.key, required this.source});
  final PlaylistKey source;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = playlistDetailProvider(source);
    final user = ref.watch(playlistSessionProvider);
    final state = ref.watch(provider);
    // Watched here, so it outlives the reload after a save.
    final sort = ref.watch(_sort(source));
    return Scaffold(
      appBar: AppPageBar(title: Text(source.shared ? '分享歌单' : '我的歌单')),
      body: !source.shared && user == null
          ? AppEmpty(
              title: '登录后查看我的歌单',
              actionLabel: '登录',
              onAction: () => context.push('/mine/account'),
            )
          : state.when(
              skipLoadingOnReload: false,
              skipLoadingOnRefresh: false,
              loading: () => const AppLoading(),
              error: (e, _) => AppError(
                message: _message(e),
                onRetry: () => ref.invalidate(provider),
              ),
              data: (detail) => _Detail(
                key: ValueKey((source, user?.user.id, detail.list.revision)),
                source: source,
                detail: detail,
                byDate: sort.byDate,
                newest: sort.newest,
              ),
            ),
    );
  }
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({
    super.key,
    required this.source,
    required this.detail,
    required this.byDate,
    required this.newest,
  });
  final PlaylistKey source;
  final PlaylistDetail detail;
  final bool byDate;
  final bool newest;
  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  bool busy = false;
  bool editing = false;
  String? error;
  late String name;
  late List<PlaylistSong> draft;
  late bool shared = widget.detail.list.shared;
  PersonalPlaylist get list => widget.detail.list;
  void reload() => ref.invalidate(playlistDetailProvider(widget.source));

  Future<void> run(
    Future<void> Function(PersonalPlaylists library) action,
  ) async {
    if (!mounted || busy) return;
    final library = ref.read(personalPlaylistsProvider);
    if (library == null) {
      await context.push('/mine/account');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action(library);
    } on Object catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(PersonalPlaylists library, {bool copy = false}) async {
    final data = PersonalPlaylist(
      copy ? newPlaylistId() : list.id,
      name,
      copy ? 0 : list.revision,
      false,
      [for (final row in draft) row.id],
    );
    final saved = await library.api.save(library.session.token, data);
    if (!mounted) return;
    ref.invalidate(playlistShelfProvider);
    if (copy) {
      context.replace('/music/personal/${saved.id}');
    } else {
      reload();
    }
  }

  Future<void> share(
    PersonalPlaylists library, {
    bool enable = true,
    bool reset = false,
  }) async {
    if (enable && (!shared || reset)) {
      final ok = await showAppConfirm(
        context,
        title: reset ? '更换链接并停用原链接？' : '开启歌单链接分享？',
        confirmLabel: reset ? '更换并复制' : '开启并复制',
      );
      if (!ok || !mounted) return;
    }
    final key = await library.api.share(
      library.session.token,
      list.id,
      enable: enable,
      reset: reset,
    );
    if (!mounted) return;
    setState(() => shared = key != null);
    ref.invalidate(playlistShelfProvider);
    if (key != null) {
      await copyMusicLink(
        Uri.parse('$asfmWebPage/share#$key'),
        captureAppToast(context),
      );
    } else {
      showAppToast(context, '已关闭分享');
    }
  }

  Future<void> remove(PersonalPlaylists library) async {
    final ok = await showAppConfirm(
      context,
      title: '删除「${list.name}」？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await library.api.delete(library.session.token, list);
    await library.cache.forget(list.id);
    if (!mounted) return;
    ref.invalidate(playlistShelfProvider);
    context.pop();
  }

  Future<void> copy(PersonalPlaylists library) async {
    final saved = await library.api.copy(
      library.session.token,
      widget.source.id,
      list,
      newPlaylistId(),
    );
    if (!mounted) return;
    ref.invalidate(playlistShelfProvider);
    showAppToast(context, '已另存 ${saved.ids.length} 首');
    context.replace('/music/personal/${saved.id}');
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.detail.songs;
    final byDate = widget.byDate;
    final newest = widget.newest;
    final rows = byDate ? playlistByDate(saved, newest: newest) : saved;
    void sort({required bool byDate, required bool newest}) =>
        ref.read(_sort(widget.source).notifier).state = (
          byDate: byDate,
          newest: newest,
        );
    final tracks = rows.map((row) => row.track).nonNulls.toList();
    final positions = {for (final (i, t) in tracks.indexed) t.id: i};
    final current = ref.watch(
      musicAudioHandlerProvider.select((v) => v.current?.id),
    );
    final offline = widget.detail.offline;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (editing) ...[
                    TextFormField(
                      initialValue: name,
                      enabled: !busy,
                      onChanged: (v) => name = v,
                      decoration: const InputDecoration(labelText: '歌单名称'),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        AppButton(
                          primary: true,
                          onPressed: busy ? null : () => run(save),
                          child: const Text('保存'),
                        ),
                        AppButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  editing = false;
                                  error = null;
                                }),
                          child: const Text('取消'),
                        ),
                        AppButton(
                          onPressed: busy ? null : () => run(remove),
                          child: Text(
                            '删除歌单',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Row(
                      children: [
                        MusicCover.fromTrack(
                          saved.map((row) => row.track).nonNulls.firstOrNull,
                          size: 80,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list.name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                '${rows.length} 首 · ${offline
                                    ? "离线副本"
                                    : widget.source.shared
                                    ? "分享歌单"
                                    : shared
                                    ? "已分享"
                                    : "私有"}',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (tracks.isNotEmpty)
                      MusicPlayActions(tracks: tracks, allowAdd: false),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (offline)
                          AppButton(
                            onPressed: reload,
                            child: const Text('重新连接'),
                          )
                        else if (widget.source.shared)
                          AppButton(
                            tonal: true,
                            onPressed: busy ? null : () => run(copy),
                            child: const Text('另存为我的歌单'),
                          )
                        else ...[
                          AppButton(
                            tonal: true,
                            onPressed: busy
                                ? null
                                : () => setState(() {
                                    editing = true;
                                    draft = saved.toList();
                                    name = list.name;
                                    error = null;
                                  }),
                            child: const Text('编辑'),
                          ),
                          AppButton.withIcon(
                            icon: const Icon(AppIcons.link),
                            onPressed: busy ? null : () => run(share),
                            label: Text(shared ? '复制链接' : '分享'),
                          ),
                          if (shared)
                            AppMenu(
                              tooltip: '管理分享',
                              items: [
                                AppMenuItem(
                                  icon: AppIcons.refresh,
                                  label: '更换链接',
                                  enabled: !busy,
                                  onSelected: () =>
                                      run((v) => share(v, reset: true)),
                                ),
                                AppMenuItem(
                                  icon: AppIcons.close,
                                  label: '关闭分享',
                                  destructive: true,
                                  enabled: !busy,
                                  onSelected: () =>
                                      run((v) => share(v, enable: false)),
                                ),
                              ],
                            ),
                        ],
                      ],
                    ),
                  ],
                  if (error case final message?) ...[
                    Text(message),
                    Wrap(
                      children: [
                        AppButton(onPressed: reload, child: const Text('重新加载')),
                        if (editing)
                          AppButton(
                            onPressed: () => run((v) => save(v, copy: true)),
                            child: const Text('另存副本'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (!editing && rows.length > 1)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                spacing: 8,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: AppSegments<bool>(
                        values: const [false, true],
                        labelOf: (date) => date ? '演唱日期' : '歌单顺序',
                        selected: byDate,
                        onChanged: (date) => sort(byDate: date, newest: newest),
                      ),
                    ),
                  ),
                  if (byDate)
                    AppButton.icon(
                      tonal: true,
                      tooltip: newest ? '切换为由早到晚' : '切换为由晚到早',
                      icon: RotatedBox(
                        quarterTurns: newest ? 0 : 2,
                        child: const Icon(AppIcons.sort),
                      ),
                      onPressed: () => sort(byDate: true, newest: !newest),
                    ),
                ],
              ),
            ),
          ),
        if (editing)
          SliverReorderableList(
            itemCount: draft.length,
            onReorderItem: (from, to) {
              if (!busy) {
                setState(() {
                  draft.insert(to, draft.removeAt(from));
                });
              }
            },
            itemBuilder: (context, i) {
              final row = draft[i];
              return AppRow(
                key: ValueKey(row.id),
                title: Text(row.title),
                subtitle: Text(
                  row.track == null
                      ? '暂不可用'
                      : '${row.track!.singers} · ${row.track!.dateLabel}',
                ),
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Tooltip(
                    message: '拖动调整顺序',
                    child: Icon(AppIcons.dragHandle),
                  ),
                ),
                trailing: AppButton.icon(
                  tooltip: '移除',
                  icon: const Icon(AppIcons.close),
                  onPressed: busy
                      ? null
                      : () => setState(() => draft.removeAt(i)),
                ),
              );
            },
          )
        else if (rows.isEmpty)
          SliverToBoxAdapter(
            child: AppEmpty(
              title: '歌单还没有曲目',
              actionLabel: widget.source.shared ? null : '去曲库选歌',
              onAction: () => context.go('/music?tab=songs'),
            ),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final row = rows[i];
              final track = row.track;
              if (track == null) {
                return AppRow(
                  title: Text(row.title),
                  subtitle: const Text('暂不可用'),
                );
              }
              return MusicSongTile(
                track: track,
                selected: track.id == current,
                onPlay: () => playMusicList(ref, tracks, positions[track.id]!),
              );
            },
          ),
        const SliverToBoxAdapter(
          child: SafeArea(top: false, child: SizedBox(height: 16)),
        ),
      ],
    );
  }
}
