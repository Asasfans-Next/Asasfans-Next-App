import 'package:flutter/material.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/media_image_policy.dart';
import '../domain/dynamic_repository.dart';

/// Only exact archive labels are replaced. Unrecognised tags stay readable text.
class DynamicRichText extends StatelessWidget {
  const DynamicRichText({
    super.key,
    required this.text,
    this.media = const [],
    this.maxLines,
    this.style,
    this.selectable = true,
    this.onMore,
  });
  final String text;
  final List<DynamicMedia> media;
  final int? maxLines;
  final TextStyle? style;

  /// A preview inside a tappable card must not select: a selection region
  /// wins the tap and the card would never open.
  final bool selectable;

  /// The card's own actions. Selectable words keep the long press and the
  /// right-click for themselves, so the selection menu leads to these too.
  final VoidCallback? onMore;

  static final _tokens = RegExp(r'\[[^\]\n]{1,80}\]');
  static const _stickerSize = 32.0;
  static const _stickerGap = 2.0;
  static String stickerKey(String label) =>
      label.replaceAll(RegExp(r'^\[|\]$'), '').trim();
  static const _assets = {
    '心宜和思诺的交响乐谱_举高高': 'assets/stickers/lift.png',
    '心宜和思诺的交响乐谱_吃饭': 'assets/stickers/meal.png',
    '心宜和思诺的交响乐谱_晚安喵': 'assets/stickers/goodnight.png',
  };

  /// The share of its full height this text keeps when cut to [lines], or
  /// null when it is no longer than [longerThan] lines at [width].
  double? foldedShare(
    BuildContext context, {
    required double width,
    required int lines,
    required int longerThan,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = DefaultTextStyle.of(context).style.merge(_style(context));
    final spans = _spans(context);
    // Text scales a sticker with the words around it.
    final size = style.fontSize!;
    final scale = scaler.scale(size) / size;
    final painter =
        TextPainter(
          text: TextSpan(style: style, children: spans),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: longerThan,
        )..setPlaceholderDimensions([
          for (final _ in spans.whereType<WidgetSpan>())
            PlaceholderDimensions(
              size:
                  const Size(_stickerSize + 2 * _stickerGap, _stickerSize) *
                  scale,
              alignment: PlaceholderAlignment.middle,
            ),
        ]);
    try {
      painter.layout(maxWidth: width);
      if (!painter.didExceedMaxLines) return null;
      painter
        ..maxLines = lines
        ..layout(maxWidth: width);
      final folded = painter.height;
      painter
        ..maxLines = null
        ..layout(maxWidth: width);
      return folded / painter.height;
    } finally {
      painter.dispose();
    }
  }

  TextStyle? _style(BuildContext context) =>
      style ?? Theme.of(context).textTheme.bodyLarge;

  List<InlineSpan> _spans(BuildContext context) {
    final emoji = {
      for (final item in media)
        if (item.kind == DynamicMediaKind.emoji &&
            item.url != null &&
            item.label.isNotEmpty)
          stickerKey(item.label): item.url!,
    };
    final spans = <InlineSpan>[];
    var offset = 0;
    for (final match in _tokens.allMatches(text)) {
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      final label = match.group(0)!;
      final key = stickerKey(label);
      final url = emoji[key];
      final asset = _assets[key];
      if (url == null && asset == null) {
        spans.add(TextSpan(text: label));
      } else {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Tooltip(
              message: label,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _stickerGap),
                child: url != null
                    ? Image(
                        image: MediaImagePolicy.preview(
                          url,
                          logicalWidth: _stickerSize,
                          devicePixelRatio: MediaQuery.devicePixelRatioOf(
                            context,
                          ),
                        ),
                        width: _stickerSize,
                        height: _stickerSize,
                        fit: BoxFit.contain,
                        semanticLabel: label,
                        errorBuilder: (_, _, _) => asset == null
                            ? const Icon(AppIcons.imageError, size: 24)
                            : Image.asset(
                                asset,
                                width: _stickerSize,
                                height: _stickerSize,
                                semanticLabel: label,
                              ),
                      )
                    : Image.asset(
                        asset!,
                        width: _stickerSize,
                        height: _stickerSize,
                        fit: BoxFit.contain,
                        semanticLabel: label,
                      ),
              ),
            ),
          ),
        );
      }
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final rich = Text.rich(
      TextSpan(children: _spans(context)),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
      style: _style(context),
    );
    if (!selectable) return rich;
    final more = onMore;
    if (more == null) return SelectionArea(child: rich);
    return SelectionArea(
      contextMenuBuilder: (context, region) =>
          AdaptiveTextSelectionToolbar.buttonItems(
            anchors: region.contextMenuAnchors,
            buttonItems: [
              ...region.contextMenuButtonItems,
              ContextMenuButtonItem(
                label: '更多操作',
                onPressed: () {
                  region.hideToolbar();
                  more();
                },
              ),
            ],
          ),
      child: rich,
    );
  }
}
