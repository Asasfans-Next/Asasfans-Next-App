import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_glass_scope.dart';
import '../../../shared/widgets/glass/app_glass_style.dart';
import '../../../shared/widgets/glass/app_glass_surface.dart';
import '../../../shared/widgets/glass/glass_policy.dart';
import '../application/preferences_controller.dart';
import '../domain/app_preferences.dart';

/// Appearance and the home modules, each as its own group.
class PreferencesControls extends ConsumerWidget {
  const PreferencesControls({super.key});

  /// Where a row's title starts: 16 in, a 24 icon and a 12 gap.
  static const _textStart = 16.0 + 24 + AppTokens.rowLeadingGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final order = state.values.homeOrder;

    // Looks the size of its icon, is held across a full touch target.
    final handleExtent = AppTokens.touchTarget(context);
    Widget sectionRow(HomeSection section, {Widget? handle}) => AppRow(
      leading: Icon(_sectionIcon(section)),
      title: Text(_section(section)),
      onTap: state.canEdit
          ? () =>
                controller.setHomeSection(section, !state.values.shows(section))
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
          // Its switch lines up with the ones beside a handle.
          handle ?? SizedBox(width: handleExtent),
        ],
      ),
    );
    Widget movableRow(int index) => sectionRow(
      order[index],
      handle: ReorderableDragStartListener(
        index: index,
        enabled: state.canEdit,
        child: Tooltip(
          message: '拖动调整首页顺序',
          child: SizedBox.square(
            dimension: handleExtent,
            child: Icon(
              AppIcons.dragHandle,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!state.ready && state.loading)
          const AppLoading.section(height: 180),
        if (state.failure case final failure?) ...[
          AppCard(
            padding: EdgeInsets.zero,
            child: AppError(
              compact: true,
              icon: AppIcons.error,
              message: failure.message,
              onRetry: state.loading || state.saving ? null : controller.reload,
            ),
          ),
          if (state.ready) const SizedBox(height: AppTokens.sectionGap),
        ],
        if (state.ready) ...[
          AppSection(
            header: '外观',
            dividerIndent: _textStart,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppRow(
                    leading: Icon(AppIcons.appearance),
                    title: Text('主题'),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: AppSegments<AppAppearance>(
                      values: AppAppearance.values,
                      labelOf: _appearance,
                      selected: state.values.appearance,
                      onChanged: state.canEdit
                          ? controller.setAppearance
                          : null,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppRow(
                    leading: Icon(AppIcons.material),
                    title: Text('界面材质与性能'),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _GlassPicker(
                      selected: state.values.glass,
                      onChanged: state.canEdit ? controller.setGlass : null,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      effectiveGlassLabel(AppGlassScope.of(context)),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppTokens.sectionGap),
          AppSection(
            header: '首页',
            dividerIndent: _textStart,
            children: [
              sectionRow(HomeSection.calendar),
              // The schedule stays on top; the rest move by their handles, in
              // the order Today shows them.
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: order.length,
                onReorderStart: (_) => unawaited(AppHaptics.medium(context)),
                onReorderItem: (from, to) {
                  if (!state.canEdit) return;
                  unawaited(AppHaptics.selection(context));
                  final next = [...order];
                  next.insert(to, next.removeAt(from));
                  controller.setHomeOrder(next);
                },
                // The lifted row, without the hairline it hangs from.
                proxyDecorator: (_, index, _) => Material(
                  color: colors.surfaceContainerLow,
                  shape: AppShape.control,
                  clipBehavior: Clip.antiAlias,
                  elevation: 6,
                  child: movableRow(index),
                ),
                itemBuilder: (context, index) => Column(
                  key: ValueKey(order[index]),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (index > 0) const Divider(height: 1, indent: _textStart),
                    movableRow(index),
                  ],
                ),
              ),
              if (!listEquals(order, AppPreferences.defaultHomeOrder))
                AppRow(
                  leading: const Icon(AppIcons.reorder),
                  title: Text(
                    '恢复默认顺序',
                    style: state.canEdit
                        ? TextStyle(color: colors.primary)
                        : null,
                  ),
                  enabled: state.canEdit,
                  onTap: () =>
                      controller.setHomeOrder(AppPreferences.defaultHomeOrder),
                ),
            ],
          ),
        ],
      ],
    );
  }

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
  static IconData _sectionIcon(HomeSection value) => switch (value) {
    HomeSection.calendar => AppIcons.calendar,
    HomeSection.fanart => AppIcons.fanart,
    HomeSection.clips => AppIcons.video,
    HomeSection.history => AppIcons.history,
    HomeSection.music => AppIcons.music,
  };
}

String effectiveGlassLabel(GlassPolicy policy) =>
    '当前：${switch (policy.tier) {
      GlassTier.solid => '实底界面',
      GlassTier.standard => '标准玻璃',
      GlassTier.premium => '精细玻璃',
    }}';

/// The material choices side by side, each with a drawing of what it gives
/// this platform; one above another once the labels need the width.
class _GlassPicker extends StatelessWidget {
  const _GlassPicker({required this.selected, required this.onChanged});
  final GlassChoice selected;
  final ValueChanged<GlassChoice>? onChanged;

  static const _gap = 10.0;

  /// Four characters of the label and the air around them.
  static const _minWidth = 72.0;
  static const _maxWidth = 132.0;

  static String _label(GlassChoice value) => switch (value) {
    GlassChoice.smooth => '流畅优先',
    GlassChoice.auto => '平台适配',
    GlassChoice.visual => '视觉优先',
  };

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    Widget option(GlassChoice value, {required bool stacked}) => _GlassOption(
      label: _label(value),
      tier: switch (value) {
        GlassChoice.smooth => GlassTier.solid,
        GlassChoice.auto => GlassPolicy.platformTier(platform),
        GlassChoice.visual => GlassTier.premium,
      },
      selected: value == selected,
      stacked: stacked,
      onTap: onChanged == null
          ? null
          : () {
              if (value == selected) return;
              unawaited(AppHaptics.selection(context));
              onChanged!(value);
            },
    );
    return Opacity(
      opacity: onChanged == null ? .5 : 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final abreast =
              constraints.maxWidth >=
              _minWidth * scale * GlassChoice.values.length +
                  _gap * (GlassChoice.values.length - 1);
          if (!abreast) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [
                for (final value in GlassChoice.values)
                  option(value, stacked: false),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (final value in GlassChoice.values)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxWidth),
                    child: option(value, stacked: true),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _GlassOption extends StatelessWidget {
  const _GlassOption({
    required this.label,
    required this.tier,
    required this.selected,
    required this.stacked,
    required this.onTap,
  });
  final String label;
  final GlassTier tier;
  final bool selected;

  /// The label under the drawing rather than beside it.
  final bool stacked;
  final VoidCallback? onTap;

  static const _frame = 4.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final preview = DecoratedBox(
      decoration: ShapeDecoration(
        shape: AppShape.border(
          AppTokens.controlRadius,
          side: selected
              ? BorderSide(color: colors.primary, width: 2)
              : BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_frame),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: RepaintBoundary(
            child: AppShape.clip(
              AppShape.inner(AppTokens.controlRadius, _frame),
              CustomPaint(
                painter: _GlassPreviewPainter(tier: tier, colors: colors),
              ),
            ),
          ),
        ),
      ),
    );
    final text = Text(
      label,
      textAlign: stacked ? TextAlign.center : TextAlign.start,
      style: theme.textTheme.labelLarge?.copyWith(
        color: selected ? colors.primary : colors.onSurfaceVariant,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        inMutuallyExclusiveGroup: true,
        child: AppPressable(
          onTap: onTap,
          radius: AppTokens.controlRadius,
          selected: selected,
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    preview,
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: text,
                    ),
                  ],
                )
              : Row(
                  children: [
                    SizedBox(width: 88, child: preview),
                    const SizedBox(width: 12),
                    Expanded(child: text),
                    const SizedBox(width: 12),
                  ],
                ),
        ),
      ),
    );
  }
}

/// A still drawing of the dock over artwork at one tier. Nothing here samples
/// a backdrop: live glass would only ever show the tier in effect, and stays
/// out of cards.
class _GlassPreviewPainter extends CustomPainter {
  const _GlassPreviewPainter({required this.tier, required this.colors});
  final GlassTier tier;
  final ColorScheme colors;

  /// Member, column, top and height, the last two as shares of the height.
  static const _works = [
    ('嘉然', 0, .08, .52),
    ('乃琳', 0, .66, .40),
    ('A-SOUL', 1, .08, .34),
    ('思诺', 1, .48, .58),
  ];

  void _art(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.surface);
    final gap = size.width * .06;
    final column = (size.width - gap * 3) / 2;
    for (final (member, index, top, height) in _works) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            gap + index * (column + gap),
            top * size.height,
            column,
            height * size.height,
          ),
          const Radius.circular(AppTokens.nestedThumbRadius),
        ),
        Paint()..color = AppTheme.memberColors[member]!,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final brightness = colors.brightness;
    final dark = brightness == Brightness.dark;
    final rect = Rect.fromLTRB(
      size.width * .1,
      size.height * .60,
      size.width * .9,
      size.height * .90,
    );
    final dock = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    _art(canvas, size);

    if (tier == GlassTier.solid) {
      canvas
        ..drawRRect(
          dock,
          Paint()..color = AppGlassSurface.surfaceColor(brightness),
        )
        ..drawRRect(dock.deflate(.5), edge..color = colors.outlineVariant);
    } else {
      final premium = tier == GlassTier.premium;
      final blur = rect.height * (premium ? .06 : .22);
      canvas
        ..save()
        ..clipRRect(dock)
        ..saveLayer(
          null,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        );
      if (premium) {
        // What is under the glass, bent as a lens would.
        canvas
          ..translate(rect.center.dx, rect.center.dy)
          ..scale(1.3)
          ..translate(-rect.center.dx, -rect.center.dy);
      }
      _art(canvas, size);
      final tint = AppGlassStyle.tint(brightness);
      canvas
        ..restore()
        ..drawRRect(
          dock,
          Paint()..color = premium ? tint.withValues(alpha: tint.a * .7) : tint,
        )
        ..restore()
        ..drawRRect(
          dock.deflate(.5),
          edge
            ..shader = ui.Gradient.linear(
              rect.topLeft,
              rect.bottomRight,
              [
                Colors.white.withValues(alpha: premium ? .95 : .5),
                Colors.white.withValues(alpha: .1),
                Colors.white.withValues(alpha: premium ? .7 : .3),
              ],
              const [0, .5, 1],
            ),
        );
    }

    // Four places, the first one chosen.
    const places = 4;
    final step = rect.width / places;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(rect.left + step / 2, rect.center.dy),
          width: step * .8,
          height: rect.height * .72,
        ),
        Radius.circular(rect.height * .36),
      ),
      Paint()..color = colors.primaryContainer.withValues(alpha: dark ? .9 : 1),
    );
    for (var index = 0; index < places; index++) {
      canvas.drawCircle(
        Offset(rect.left + step * (index + .5), rect.center.dy),
        rect.height * .13,
        Paint()
          ..color = index == 0
              ? colors.onPrimaryContainer
              : AppGlassSurface.foregroundColor(
                  brightness,
                ).withValues(alpha: .7),
      );
    }
  }

  @override
  bool shouldRepaint(_GlassPreviewPainter oldDelegate) =>
      oldDelegate.tier != tier || oldDelegate.colors != colors;
}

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
