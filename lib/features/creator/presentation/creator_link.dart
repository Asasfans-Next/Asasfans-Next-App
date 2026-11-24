import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/domain/bilibili_id.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../handoff/application/handoff_providers.dart';
import '../../handoff/domain/return_context.dart';
import '../../handoff/presentation/watch_on_bilibili.dart';

/// Creator profiles live on Bilibili; the app hands them off like videos, but
/// a profile is not a work and leaves no history entry.
Future<void> openCreatorPage(BuildContext context, String mid) async {
  if (!validBilibiliMid(mid)) return;
  final showToast = captureAppToast(context);
  final origin = WatchOriginScope.maybeOf(context) ?? _pageOrigin(context);
  final result = await ProviderScope.containerOf(context, listen: false)
      .read(handoffCoordinatorProvider)
      .openCreator(
        mid,
        target: origin.target,
        channel: origin.channel,
        query: origin.query,
        anchor: origin.anchorOf?.call(),
      );
  if (!result.accepted) {
    if (result.outcome != HandoffOutcome.duplicate) showToast('无法打开链接');
    return;
  }
  if (!result.contextSaved) {
    showToast('返回位置未保存，重新打开应用可能回到频道开头');
  }
}

/// Where the page itself returns to, for a name outside any [WatchOriginScope]:
/// the page's own list, without its query or position.
WatchOrigin _pageOrigin(BuildContext context) {
  final path = GoRouter.maybeOf(context)?.state.uri.pathSegments;
  return switch (path) {
    ['content', ...final rest] => WatchOrigin(
      target: ReturnTarget.contentChannel,
      channel: rest.firstOrNull,
    ),
    ['collections', final id] => WatchOrigin(
      target: ReturnTarget.contentChannel,
      channel: 'fanart',
      query: {'collectionId': id},
    ),
    ['mine', 'updates', ...] => const WatchOrigin(target: ReturnTarget.updates),
    ['mine', ...] => WatchOrigin.library,
    _ => WatchOrigin.today,
  };
}

/// Opens a creator's Bilibili space. With a [minHeight] the whole band is
/// the target while the words stay their size, centred in it; the band is
/// the link's own space in the layout, so it never lies over the work's tap
/// or a neighbouring button.
///
/// The link answers as a link: under the pointer its words are underlined
/// (no grey block over the band), keyboard focus draws a ring, and the
/// tooltip waits a moment, so passing over a feed does not raise one
/// bubble per name.
class CreatorLink extends StatefulWidget {
  const CreatorLink({
    required this.mid,
    required this.child,
    this.minHeight = 0,
    super.key,
  });
  final String? mid;
  final Widget child;
  final double minHeight;

  @override
  State<CreatorLink> createState() => _CreatorLinkState();
}

class _CreatorLinkState extends State<CreatorLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final mid = widget.mid;
    Widget content = widget.minHeight > 0
        ? ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.minHeight),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: widget.child,
            ),
          )
        : widget.child;
    if (mid == null || !validBilibiliMid(mid)) return content;
    if (_hovered) {
      content = DefaultTextStyle.merge(
        style: const TextStyle(decoration: TextDecoration.underline),
        child: content,
      );
    }
    return Semantics(
      button: true,
      child: Tooltip(
        message: '在 B 站打开 UP 主页',
        child: AppPressable(
          radius: AppTokens.smallRadius,
          enableHoverPlate: false,
          onHover: (value) => setState(() => _hovered = value),
          onTap: () => openCreatorPage(context, mid),
          child: content,
        ),
      ),
    );
  }
}
