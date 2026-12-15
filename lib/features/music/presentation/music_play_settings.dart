import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_menu.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../preferences/application/preferences_controller.dart';
import '../domain/music_track.dart';

/// The play settings the settings page's 电台 group and the player's
/// 播放器设置 panel share: 默认音源, 列表播完以后 and 音量均衡, one row each.
/// A setting takes effect once it is saved.
List<Widget> musicPlaySettingRows() => const [
  _SourceRow(),
  _ListEndRow(),
  _LoudnessRow(),
];

/// The player's 播放器设置 panel: the same rows as the settings page.
Future<void> showMusicPlayerSettings(BuildContext context) =>
    showAppSheet<void>(
      context,
      detents: const [.5],
      maxWidth: 560,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppPanelHeader(title: '播放器设置'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: AppSection(children: musicPlaySettingRows()),
          ),
        ],
      ),
    );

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
