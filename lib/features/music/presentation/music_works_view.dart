import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/music_browse.dart';
import '../data/asfm_api.dart';
import 'music_browse_views.dart';
import 'music_cards.dart';

const _workSorts = [('count', '唱得最多'), ('latest', '最近唱过'), ('title', '按歌名')];

const _languages = ['国语', '粤语', '日语', '英语', '韩语', '纯音乐', '多语', '其他', '未知'];
const _genres = [
  '流行',
  '抒情情歌',
  '甜美轻快',
  '粤语经典',
  '古风',
  '二次元·ACG',
  '日系流行',
  '欧美流行',
  '韩流·K-Pop',
  '原声·OST',
  '民谣',
  '摇滚',
  'R&B·说唱',
  '舞曲·电音',
  '爵士·蓝调',
  '戏腔·民族',
  '官方原创',
  '同人二创',
  '儿歌·整活',
  '其他',
];

/// 作品: the songs the members have sung, one cover each.
class MusicWorksView extends ConsumerWidget {
  const MusicWorksView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(musicWorkQueryProvider);
    void update({
      String? q,
      String? members,
      String? sort,
      String? language,
      String? genre,
      bool? original,
      bool? studio,
    }) => ref.read(musicWorkQueryProvider.notifier).state = (
      q: q ?? query.q,
      members: members ?? query.members,
      language: language == '' ? null : language ?? query.language,
      genre: genre == '' ? null : genre ?? query.genre,
      originalOnly: original ?? query.originalOnly,
      studioOnly: studio ?? query.studioOnly,
      sort: sort ?? query.sort,
    );
    final valid = musicSearchTerm(query.q) != null;
    return MusicSectionScroll(
      section: MusicSection.works,
      header: header,
      resetKey: query,
      onRefresh: () async => ref.invalidate(musicWorkListProvider(query)),
      slivers: (context, gutter) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: MusicSearchField(
              value: query.q,
              hintText: '搜索歌名、译名或原唱',
              onChanged: (q) => update(q: q),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: musicToolRow(context, gutter, [
            MusicMembersMenu(
              members: query.members,
              onChanged: (members) => update(members: members),
            ),
            musicSortMenu(
              options: [
                ('', '语种'),
                for (final value in _languages) (value, value),
              ],
              selected: query.language ?? '',
              onSelected: (value) => update(language: value),
              icon: AppIcons.subtitles,
            ),
            musicSortMenu(
              options: [
                ('', '曲风'),
                for (final value in _genres) (value, value),
              ],
              selected: query.genre ?? '',
              onSelected: (value) => update(genre: value),
              icon: AppIcons.music,
            ),
            AppMenu(
              items: [
                AppMenuItem(
                  label: '只看原创曲',
                  selected: query.originalOnly,
                  onSelected: () => update(original: !query.originalOnly),
                ),
                AppMenuItem(
                  label: '只看有录音室版',
                  selected: query.studioOnly,
                  onSelected: () => update(studio: !query.studioOnly),
                ),
              ],
              builder: (context, toggle, open) => AppButton.withIcon(
                tonal: true,
                selected: open || query.originalOnly || query.studioOnly,
                onPressed: toggle,
                icon: const Icon(AppIcons.filter),
                label: const Text('筛选'),
              ),
            ),
            musicSortMenu(
              options: _workSorts,
              selected: query.sort,
              onSelected: (sort) => update(sort: sort),
            ),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          sliver: valid
              ? MusicWorksSliver(query: query)
              : SliverToBoxAdapter(child: musicTooManyWords()),
        ),
      ],
    );
  }
}

class MusicWorkPlayButton extends ConsumerStatefulWidget {
  const MusicWorkPlayButton({super.key, required this.work});
  final FmWork work;

  @override
  ConsumerState<MusicWorkPlayButton> createState() =>
      _MusicWorkPlayButtonState();
}

class _MusicWorkPlayButtonState extends ConsumerState<MusicWorkPlayButton> {
  bool loading = false;

  Future<void> _play() async {
    setState(() => loading = true);
    late final FmWork detail;
    try {
      detail = await ref.read(asfmApiProvider).work(widget.work.id);
    } catch (_) {
      if (mounted) showAppToast(context, '作品的版本加载失败，请重试');
      return;
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (mounted) {
      await playMusicAll(ref, detail.performances.map((song) => song.track));
    }
  }

  @override
  Widget build(BuildContext context) => AppButton.icon(
    tonal: true,
    tooltip: '播放：${widget.work.title}',
    onPressed: loading ? null : _play,
    icon: loading
        ? const AppLoading.inline(size: 16)
        : const Icon(AppIcons.play),
  );
}
