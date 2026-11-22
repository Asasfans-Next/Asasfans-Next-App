import '../../../shared/widgets/glass/app_glass_scope.dart';
import '../../../shared/widgets/glass/glass_policy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/preferences_controller.dart';
import '../domain/app_preferences.dart';

class PreferencesControls extends ConsumerWidget {
  const PreferencesControls({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    Widget sectionTile(HomeSection section, {Key? key, Widget? handle}) =>
        AppRow(
          key: key,
          title: Text(_section(section)),
          onTap: state.canEdit
              ? () => controller.setHomeSection(
                  section,
                  !state.values.shows(section),
                )
              : null,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSwitch(
                label: _section(section),
                value: state.values.shows(section),
                onChanged: state.canEdit
                    ? (visible) => controller.setHomeSection(section, visible)
                    : null,
              ),
              ?handle,
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.loading || state.saving)
          const LinearProgressIndicator(minHeight: 2),
        if (state.failure != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.failure!.message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                AppButton(
                  onPressed: state.loading || state.saving
                      ? null
                      : controller.reload,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        if (state.ready) ...[
          const AppRow(leading: Icon(AppIcons.appearance), title: Text('主题')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: AppSegments<AppAppearance>(
              values: AppAppearance.values,
              labelOf: _appearance,
              selected: state.values.appearance,
              onChanged: state.canEdit ? controller.setAppearance : null,
            ),
          ),
          const Divider(height: 1, indent: 52),
          const AppRow(
            leading: Icon(AppIcons.material),
            title: Text('界面材质与性能'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppSegments<GlassChoice>(
              values: GlassChoice.values,
              labelOf: _glass,
              selected: state.values.glass,
              onChanged: state.canEdit ? controller.setGlass : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text(
              effectiveGlassLabel(AppGlassScope.of(context)),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const Divider(height: 1, indent: 52),
          // Its switch lines up with the ones beside a handle.
          sectionTile(HomeSection.calendar, handle: const SizedBox(width: 40)),
          // The schedule stays on top; the rest move by their handles, in
          // the order Today shows them.
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) {
              if (!state.canEdit) return;
              final order = [...state.values.homeOrder];
              order.insert(to, order.removeAt(from));
              controller.setHomeOrder(order);
            },
            children: [
              for (final (index, section) in state.values.homeOrder.indexed)
                sectionTile(
                  section,
                  key: ValueKey(section),
                  handle: ReorderableDragStartListener(
                    index: index,
                    enabled: state.canEdit,
                    child: Tooltip(
                      message: '拖动调整首页顺序',
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          AppIcons.dragHandle,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (!listEquals(
            state.values.homeOrder,
            AppPreferences.defaultHomeOrder,
          ))
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: AppButton(
                  onPressed: state.canEdit
                      ? () => controller.setHomeOrder(
                          AppPreferences.defaultHomeOrder,
                        )
                      : null,
                  child: const Text('恢复默认顺序'),
                ),
              ),
            ),
        ],
      ],
    );
  }

  static String _glass(GlassChoice value) => switch (value) {
    GlassChoice.smooth => '流畅优先',
    GlassChoice.auto => '平台适配',
    GlassChoice.visual => '视觉优先',
  };

  static String _appearance(AppAppearance value) => switch (value) {
    AppAppearance.system => '跟随系统',
    AppAppearance.light => '浅色',
    AppAppearance.dark => '深色',
  };
  static String _section(HomeSection value) => switch (value) {
    HomeSection.calendar => '首页日程',
    HomeSection.fanart => '首页二创',
    HomeSection.clips => '首页切片',
    HomeSection.history => '历史上的今天',
    HomeSection.music => '首页歌回',
  };
}

String effectiveGlassLabel(GlassPolicy policy) =>
    '当前：${switch (policy.tier) {
      GlassTier.solid => '实底界面',
      GlassTier.standard => '标准玻璃',
      GlassTier.premium => '精细玻璃',
    }}';

/// One tap between light and dark, from whichever is showing now; saved as
/// the 主题 choice in settings, where following the system is chosen again.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canEdit = ref.watch(
      preferencesControllerProvider.select((state) => state.canEdit),
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AppButton.icon(
      tooltip: dark ? '切换到浅色' : '切换到深色',
      onPressed: canEdit
          ? () async {
              final toast = captureAppToast(context);
              final saved = await ref
                  .read(preferencesControllerProvider.notifier)
                  .setAppearance(
                    dark ? AppAppearance.light : AppAppearance.dark,
                  );
              if (!saved) {
                toast('主题没有保存，请稍后再试');
              }
            }
          : null,
      icon: AnimatedSwitcher(
        duration: appMotion(context, AppTokens.controlMotion),
        transitionBuilder: (child, animation) => RotationTransition(
          turns: Tween(begin: -.25, end: 0.0).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          dark ? AppIcons.lightMode : AppIcons.darkMode,
          key: ValueKey(dark),
        ),
      ),
    );
  }
}
