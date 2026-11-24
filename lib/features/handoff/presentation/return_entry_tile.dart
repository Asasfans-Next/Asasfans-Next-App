import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/return_entry_service.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/handoff_providers.dart';

/// The opt-in for the floating return entry.
///
/// Shown only where the platform actually has one. The plan is explicit that
/// iOS must not display a switch for an Android capability that is not coming:
/// an unsupported platform renders nothing here rather than a disabled control
/// implying it is on the way.
///
/// A row of the Mine page rather than a buried setting: users who never find
/// it cannot get back from Bilibili with one tap.
class ReturnEntryTile extends ConsumerStatefulWidget {
  const ReturnEntryTile({super.key});

  @override
  ConsumerState<ReturnEntryTile> createState() => _ReturnEntryTileState();
}

class _ReturnEntryTileState extends ConsumerState<ReturnEntryTile> {
  /// Choices that did not take. A dragged thumb rests where it was let go
  /// until its value changes, so each of these builds the switch anew.
  int _declined = 0;

  @override
  void initState() {
    super.initState();
    // Asked once on open. The permission can be revoked from system settings
    // while the app is away, so the stored preference is never trusted as
    // proof that the entry can still be shown.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(returnEntryControllerProvider).refreshCapability();
    });
  }

  Future<void> _toggle(bool value) async {
    final controller = ref.read(returnEntryControllerProvider);
    final failures = controller.storeFailures;
    final changed = value
        ? await controller.enable()
        : await controller.disable();
    if (changed || !mounted) return;
    setState(() => _declined++);
    // The listener has said so already.
    if (controller.storeFailures != failures) return;
    // enable() returns false both for a refusal and for a permission request
    // still in flight; the permission screen's return settles the switch.
    showAppToast(context, '请在系统设置里允许显示在其他应用上层，回来后会自动打开');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      returnEntryControllerProvider.select((entry) => entry.storeFailures),
      (_, _) => showAppToast(context, '悬浮返回球的开关没有保存，请稍后再试'),
    );
    final controller = ref.watch(returnEntryControllerProvider);
    final capability = controller.capability;
    if (capability?.block == ReturnEntryBlock.unsupported) {
      return const SizedBox.shrink();
    }
    final tooOld = capability?.block == ReturnEntryBlock.osTooOld;
    return AppRow(
      leading: const ToneBadge(icon: AppIcons.returnOverlay, member: '贝拉'),
      title: const Text('悬浮返回球'),
      subtitle: Text(tooOld ? '需要 Android 8.0 以上' : '看 B 站时点球回到刚才的列表'),
      onTap: tooOld ? null : () => _toggle(!controller.enabled),
      trailing: AppSwitch(
        key: ValueKey(_declined),
        label: '悬浮返回球',
        value: controller.enabled,
        onChanged: tooOld ? null : _toggle,
      ),
    );
  }
}
