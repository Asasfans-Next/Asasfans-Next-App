import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../preferences/application/preferences_controller.dart';
import '../application/music_float_lyrics_window.dart';
import '../domain/music_track.dart';
import 'music_player_surfaces.dart';

/// The play settings the settings page's 电台 group and the player's
/// 播放器设置 panel share: 默认音源, 列表播完以后 and 音量均衡, one row each.
/// A setting takes effect once it is saved.
List<Widget> musicPlaySettingRows() => const [
  _SourceRow(),
  _ListEndRow(),
  _LoudnessRow(),
];

Future<void> showMusicPlayerSettings(
  BuildContext context, {
  bool floatingOnly = false,
}) => showAppSheet<void>(
  context,
  detents: const [.5, 1],
  maxWidth: 560,
  builder: (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppPanelHeader(title: floatingOnly ? '悬浮歌词' : '播放器设置'),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!floatingOnly) ...[
              const AppCard(child: MusicVolumeControl()),
              const SizedBox(height: 12),
              AppSection(children: musicPlaySettingRows()),
            ],
            MusicLyricSections(floatingOnly: floatingOnly),
          ],
        ),
      ),
    ],
  ),
);

class MusicLyricSections extends ConsumerStatefulWidget {
  const MusicLyricSections({super.key, this.floatingOnly = false});
  final bool floatingOnly;
  @override
  ConsumerState<MusicLyricSections> createState() => _MusicLyricSectionsState();
}

class _MusicLyricSectionsState extends ConsumerState<MusicLyricSections> {
  double? _opacity;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    final lyrics = state.values.musicLyrics;
    final floating = state.values.musicFloatLyrics;
    final opacity = _opacity ?? floating.opacity;
    final android = defaultTargetPlatform == TargetPlatform.android;

    Future<bool> save(Future<bool> write) async {
      final saved = await write;
      if (!saved && context.mounted) showAppToast(context, '设置保存失败，请重试');
      return saved;
    }

    Widget toggle(
      String title,
      IconData icon,
      bool value,
      Future<bool> Function(bool) write,
    ) => AppRow(
      leading: Icon(icon),
      title: Text(title),
      onTap: state.canEdit ? () => save(write(!value)) : null,
      trailing: AppSwitch(
        label: title,
        value: value,
        onChanged: state.canEdit ? (v) => save(write(v)) : null,
      ),
    );

    Widget size(String title, int value, Future<bool> Function(int) write) =>
        _choiceRow<int>(
          icon: AppIcons.keywordRule,
          title: title,
          values: const [0, 1, 2, 3],
          selected: value,
          labelOf: (i) => const ['小', '中', '大', '特大'][i],
          onSelected: state.canEdit ? (v) => save(write(v)) : null,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.floatingOnly) ...[
          const SizedBox(height: AppTokens.sectionGap),
          AppSection(
            header: '歌词',
            children: [
              size(
                '歌词字号',
                lyrics.size,
                (v) => controller.setMusicLyrics(lyrics.copyWith(size: v)),
              ),
              _choiceRow<bool>(
                icon: AppIcons.sort,
                title: '歌词对齐',
                values: const [false, true],
                selected: lyrics.centered,
                labelOf: (v) => v ? '居中' : '靠左',
                onSelected: state.canEdit
                    ? (v) => save(
                        controller.setMusicLyrics(lyrics.copyWith(centered: v)),
                      )
                    : null,
              ),
              toggle(
                '自动显示文本歌词',
                AppIcons.subtitles,
                lyrics.showText,
                (v) => controller.setMusicLyrics(lyrics.copyWith(showText: v)),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.sectionGap),
        ],
        AppSection(
          header: widget.floatingOnly ? null : '悬浮歌词',
          children: [
            if (musicFloatBarAvailable)
              toggle(
                '页内悬浮歌词',
                AppIcons.subtitles,
                floating.shown,
                (v) =>
                    controller.setMusicFloatLyrics(floating.copyWith(shown: v)),
              ),
            if (musicFloatWindowAvailable)
              toggle(
                android ? '悬浮窗歌词' : '桌面歌词',
                AppIcons.material,
                floating.overApps,
                (v) => controller.setMusicFloatLyrics(
                  floating.copyWith(overApps: v),
                ),
              ),
            toggle(
              '双行显示',
              AppIcons.playNext,
              floating.next,
              (v) => controller.setMusicFloatLyrics(floating.copyWith(next: v)),
            ),
            toggle(
              '锁定歌词',
              AppIcons.restricted,
              floating.locked,
              (v) =>
                  controller.setMusicFloatLyrics(floating.copyWith(locked: v)),
            ),
            size(
              '悬浮歌词字号',
              floating.size,
              (v) => controller.setMusicFloatLyrics(floating.copyWith(size: v)),
            ),
            _choiceRow<int>(
              icon: AppIcons.material,
              title: '歌词颜色',
              values: [for (var i = 0; i < musicFloatColors.length; i++) i],
              selected: floating.color,
              labelOf: (i) => musicFloatColors[i].$1,
              onSelected: state.canEdit
                  ? (v) => save(
                      controller.setMusicFloatLyrics(
                        floating.copyWith(color: v),
                      ),
                    )
                  : null,
            ),
            if (musicFloatBarAvailable)
              Column(
                children: [
                  AppRow(
                    leading: const Icon(AppIcons.material),
                    title: const Text('背景不透明度'),
                    value: Text('${(opacity * 100).round()}%'),
                  ),
                  Slider(
                    value: opacity.clamp(.2, 1.0),
                    min: .2,
                    divisions: 16,
                    semanticFormatterCallback: (v) => '${(v * 100).round()}%',
                    onChanged: state.canEdit
                        ? (v) => setState(() => _opacity = v)
                        : null,
                    onChangeEnd: (v) async {
                      await save(
                        controller.setMusicFloatLyrics(
                          floating.copyWith(opacity: v),
                        ),
                      );
                      if (mounted) setState(() => _opacity = null);
                    },
                  ),
                ],
              ),
            AppRow(
              leading: const Icon(AppIcons.refresh),
              title: const Text('重置位置'),
              onTap: state.canEdit
                  ? () {
                      unawaited(resetMusicFloatWindow());
                      unawaited(
                        save(
                          controller.setMusicFloatLyrics(
                            floating.copyWith(resetPosition: true),
                          ),
                        ),
                      );
                    }
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _SourceRow extends ConsumerWidget {
  const _SourceRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    return _choiceRow(
      icon: AppIcons.studio,
      title: '默认音源',
      values: MusicSourcePreference.values,
      selected: state.values.musicSource,
      labelOf: (value) => value.label,
      onSelected: state.canEdit ? controller.setMusicSource : null,
    );
  }
}

class _ListEndRow extends ConsumerWidget {
  const _ListEndRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    return _choiceRow(
      icon: AppIcons.repeat,
      title: '列表播完以后',
      values: MusicListEnd.values,
      selected: state.values.musicListEnd,
      labelOf: (value) => value.label,
      onSelected: state.canEdit ? controller.setMusicListEnd : null,
    );
  }
}

class _LoudnessRow extends ConsumerWidget {
  const _LoudnessRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    final on = state.values.musicLoudnessEnabled;
    return AppRow(
      leading: const Icon(AppIcons.loudness),
      title: const Text('音量均衡'),
      onTap: state.canEdit
          ? () => controller.setMusicLoudnessEnabled(!on)
          : null,
      trailing: AppSwitch(
        label: '音量均衡',
        value: on,
        onChanged: state.canEdit ? controller.setMusicLoudnessEnabled : null,
      ),
    );
  }
}

/// A row naming [title] and its current choice; tapping it opens a menu of
/// [values].
Widget _choiceRow<T>({
  required IconData icon,
  required String title,
  required List<T> values,
  required T selected,
  required String Function(T) labelOf,
  required Future<bool> Function(T)? onSelected,
}) => AppMenu(
  items: [
    for (final value in values)
      AppMenuItem(
        label: labelOf(value),
        selected: value == selected,
        onSelected: onSelected == null
            ? null
            : () => unawaited(onSelected(value)),
      ),
  ],
  builder: (context, toggle, open) => AppRow(
    leading: Icon(icon),
    title: Text(title),
    value: Text(labelOf(selected)),
    showChevron: true,
    onTap: onSelected == null ? null : toggle,
  ),
);
