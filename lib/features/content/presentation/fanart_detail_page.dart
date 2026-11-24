import 'dart:math' as math;

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/glass/app_glass_button.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../rules/application/feed_visibility.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/app_controls.dart';

import '../../handoff/domain/return_context.dart';
import '../../handoff/presentation/watch_on_bilibili.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/domain/content_identity.dart';
import '../../../core/domain/bilibili_id.dart';
import '../../creator/presentation/creator_link.dart';
import '../domain/fanart_repository.dart';
import '../../../shared/widgets/media_image_policy.dart';
import 'fanart_feedback.dart';
import 'fanart_image_viewer.dart';
import '../../library/application/content_snapshots.dart';
import '../../library/presentation/content_actions.dart';
import '../../library/presentation/history_recorder.dart';
import '../../library/presentation/library_common.dart';

/// Opens a fanart item where it can be seen: a video on Bilibili, anything
/// else in the app's own detail page.
void openFanart(
  BuildContext context,
  WidgetRef ref,
  FanartItem item, {
  ReturnTarget returnTo = ReturnTarget.today,
  String? channel,
  Map<String, Object?>? query,
  ReturnAnchor? anchor,
  Object? heroTag,
  ImageProvider? art,
}) {
  if (item.contentType == FanartContentType.video && item.sourceUrl != null) {
    openContentSource(
      context,
      ref,
      ContentSnapshots.fanart(item),
      url: item.sourceUrl,
      returnTo: returnTo,
      channel: channel,
      query: query,
      anchor: anchor,
    );
    return;
  }
  // The detail page is a stop on the way, not a new origin: a trip out from
  // it returns to the list the work was picked from.
  final origin = WatchOrigin(
    target: returnTo,
    channel: channel,
    query: query,
    anchorOf: anchor == null ? null : () => anchor,
  );
  pushRootPage<void>(
    context,
    FanartDetailPage(item: item, origin: origin, heroTag: heroTag, art: art),
  );
}

/// Reading view for one fanart post.
///
/// The item is handed in from the list rather than re-fetched, so opening a
/// detail costs no extra request against the shared rate limit and returning
/// keeps the list exactly where it was.
///
/// The work leads: its first picture large, then who made it and what they
/// wrote, then the rest of the set as a grid. The two ways on — the
/// originals and the post at its source — are named buttons on a bar that
/// stays in reach, not icons in the corner.
class FanartDetailPage extends ConsumerStatefulWidget {
  const FanartDetailPage({
    required this.item,
    this.origin = WatchOrigin.today,
    this.heroTag,
    this.art,
    super.key,
  });

  final FanartItem item;

  /// The tile's tag, when opened from a tile that has one.
  final Object? heroTag;

  /// The picture as that tile shows it, drawn until the page's own has
  /// loaded.
  final ImageProvider? art;

  /// Where the work was picked from, handed on to any trip out of the page.
  final WatchOrigin origin;

  @override
  ConsumerState<FanartDetailPage> createState() => _FanartDetailPageState();
}

class _FanartDetailPageState extends ConsumerState<FanartDetailPage> {
  final _lead = GlobalKey<_DetailImageState>();

  /// The work's pictures keep the page's own tags: without a tile to come
  /// from, the first must not match one in a list elsewhere.
  Object _tagOf(int index) => index == 0 && widget.heroTag != null
      ? widget.heroTag!
      : ('fanart-detail', widget.item.identity, index);

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final origin = widget.origin;
    final text = item.text.trim();
    void openViewer(int index, ImageProvider? shown) {
      final linkService = ref.read(externalLinkServiceProvider);
      pushRootPage<void>(
        context,
        FanartImageViewer(
          images: item.images,
          initial: index,
          heroTagOf: _tagOf,
          preview: shown,
          onOpenOriginal: (uri) async {
            final opened = await linkService.open(uri);
            if (!opened && context.mounted) {
              showAppToast(context, '无法打开原图');
            }
          },
        ),
        transition: AppRootTransition.viewer,
      );
    }

    final actions = _ActionBar(
      item: item,
      onViewer: item.images.isEmpty
          ? null
          : () => openViewer(0, _lead.currentState?.shown),
      onSource: item.sourceUrl == null
          ? null
          : () => openContentSource(
              context,
              ref,
              ContentSnapshots.fanart(item),
              url: item.sourceUrl,
              returnTo: origin.target,
              channel: origin.channel,
              query: origin.query,
              anchor: origin.anchorOf?.call(),
            ),
    );
    final hasActions = item.images.isNotEmpty || item.sourceUrl != null;
    return HistoryRecorder(
      item: ContentSnapshots.fanart(item),
      child: WatchOriginScope(
        origin: origin,
        child: Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppPageBar(
            title: const Text('二创详情'),
            actions: [
              ContentActionsButton(
                item: ContentSnapshots.fanart(item),
                ruleSubject: RuleSubjects.fanart(item),
                extra: [fanartFeedbackAction(context, item)],
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final theme = Theme.of(context);
              final info = <Widget>[
                _AuthorCard(item: item),
                if (text.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  if (item.images.isEmpty)
                    _Letter(item: item, text: text)
                  else
                    SelectableText(
                      text,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.75),
                    ),
                ],
                if (item.images.isEmpty && text.isEmpty)
                  const AppEmpty(
                    icon: AppIcons.emptyBody,
                    title: '这条动态没有可显示的正文或图片',
                  ),
                _Facts(item: item),
              ];
              if (constraints.maxWidth >= AppTokens.large &&
                  item.images.isNotEmpty) {
                return _WideDetail(
                  item: item,
                  lead: _lead,
                  art: widget.art,
                  tagOf: _tagOf,
                  info: info,
                  actions: actions,
                  sideWidth: (constraints.maxWidth * .34).clamp(340, 440),
                  onOpen: openViewer,
                );
              }
              final padding = MediaQuery.paddingOf(context);
              // The bar floats over the end of the page; the page ends clear
              // of it.
              final barSpace = hasActions
                  ? _FloatingActions.heightFor(context) + 12
                  : 0.0;
              final rest = item.images.length - 1;
              return Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppTokens.readingWidth,
                      ),
                      child: ListView(
                        padding: pageInsets(context, bottom: 24 + barSpace),
                        children: [
                          if (item.images.isNotEmpty) ...[
                            _DetailImage(
                              key: _lead,
                              item: item,
                              index: 0,
                              // The first picture leads the page, so it may not
                              // push the author and the words far down.
                              cap: math.max(240, constraints.maxHeight * .55),
                              heroTag: _tagOf(0),
                              art: widget.art,
                              onTap: (shown) => openViewer(0, shown),
                            ),
                            const SizedBox(height: 16),
                          ],
                          ...info,
                          if (rest > 0) ...[
                            const SizedBox(height: 24),
                            _SetHeading(count: item.images.length),
                            const SizedBox(height: 10),
                            _ImageGrid(
                              item: item,
                              first: 1,
                              columns: rest <= 2 ? 2 : 3,
                              tagOf: _tagOf,
                              onOpen: openViewer,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (hasActions)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: padding.bottom + 12,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: AppToastKeepout(
                            child: _FloatingActions(actions: actions),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A wide window: the pictures large on one side, everything about them
/// on the other, with the set as thumbnails that bring a picture into view
/// and the two ways on at the foot of the column.
class _WideDetail extends StatefulWidget {
  const _WideDetail({
    required this.item,
    required this.lead,
    required this.art,
    required this.tagOf,
    required this.info,
    required this.actions,
    required this.sideWidth,
    required this.onOpen,
  });
  final FanartItem item;
  final Key lead;
  final ImageProvider? art;
  final Object Function(int index) tagOf;
  final List<Widget> info;
  final Widget actions;
  final double sideWidth;
  final void Function(int index, ImageProvider? shown) onOpen;

  @override
  State<_WideDetail> createState() => _WideDetailState();
}

class _WideDetailState extends State<_WideDetail> {
  late final _keys = [for (final _ in widget.item.images) GlobalKey()];

  /// Scrolls the gallery to picture [index]. Pictures are built only near
  /// the screen, and one just built has no height until it loads, so one
  /// not built yet opens in the viewer instead.
  void _reveal(int index, ImageProvider? shown) {
    final target = _keys[index].currentContext;
    if (target == null) {
      widget.onOpen(index, shown);
      return;
    }
    Scrollable.ensureVisible(
      target,
      duration: appMotion(context, AppTokens.emphasisMotion),
      curve: AppCurves.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.paddingOf(context);
    final images = widget.item.images;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerLowest,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  key: const ValueKey('fanart-detail-gallery'),
                  padding: pageInsets(context, horizontal: 24),
                  children: [
                    for (var index = 0; index < images.length; index++)
                      Padding(
                        key: _keys[index],
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _DetailImage(
                          key: index == 0 ? widget.lead : null,
                          item: widget.item,
                          index: index,
                          heroTag: widget.tagOf(index),
                          art: index == 0 ? widget.art : null,
                          onTap: (shown) => widget.onOpen(index, shown),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: SizedBox(
            width: widget.sideWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    key: const ValueKey('fanart-detail-info'),
                    padding: pageInsets(context, horizontal: 20, bottom: 16),
                    children: [
                      ...widget.info,
                      if (images.length > 1) ...[
                        const SizedBox(height: 24),
                        _SetHeading(count: images.length),
                        const SizedBox(height: 10),
                        _ImageGrid(
                          item: widget.item,
                          first: 0,
                          columns: 3,
                          onOpen: _reveal,
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, padding.bottom + 20),
                  child: widget.actions,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The two ways on: every picture at full size, and the post where it was
/// published.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.item,
    required this.onViewer,
    required this.onSource,
  });
  final FanartItem item;
  final VoidCallback? onViewer;
  final VoidCallback? onSource;

  String get viewerLabel =>
      item.images.length > 1 ? '看原图 · ${item.images.length} 张' : '看原图';

  String get sourceLabel => item.identity.source == ContentSource.doubanTopic
      ? '去豆瓣看原帖'
      : '去 B 站看原动态';

  @override
  Widget build(BuildContext context) {
    final height = AppSegments.heightFor(context);
    return Row(
      spacing: 8,
      children: [
        if (onViewer != null)
          Expanded(
            child: SizedBox(
              height: height,
              child: AppButton.withIcon(
                filled: true,
                onPressed: onViewer,
                icon: const Icon(AppIcons.gallery),
                label: Text(
                  viewerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        if (onSource != null)
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: Size(0, height),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: const StadiumBorder(),
              ),
              onPressed: onSource,
              icon: const Icon(AppIcons.externalLink, size: 18),
              label: Text(
                sourceLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }
}

/// The same two on one glass capsule, where they float over the page.
class _FloatingActions extends StatelessWidget {
  const _FloatingActions({required this.actions});
  final _ActionBar actions;

  static const _button = 48.0;
  static const _inset = 4.0;

  static double heightFor(BuildContext context) =>
      math.max(_button, MediaQuery.textScalerOf(context).scale(14) * 1.3 + 12) +
      _inset * 2;

  @override
  Widget build(BuildContext context) => AppGlassGroup(
    height: _button + _inset * 2,
    children: [
      if (actions.onViewer case final open?)
        Expanded(
          child: AppGlassButton.withIcon(
            size: _button,
            onPressed: open,
            icon: const Icon(AppIcons.gallery),
            label: Text(actions.viewerLabel),
          ),
        ),
      if (actions.onSource case final open?)
        Expanded(
          child: AppGlassButton.withIcon(
            size: _button,
            primary: true,
            onPressed: open,
            icon: const Icon(AppIcons.externalLink),
            label: Text(actions.sourceLabel),
          ),
        ),
    ],
  );
}

/// A work that is only words, set as a letter: on the wash of the member
/// it is about, as its tile is, under an opening quote mark.
class _Letter extends StatelessWidget {
  const _Letter({required this.item, required this.text});
  final FanartItem item;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final members = {
      for (final tag in item.characterTags) ...AppTheme.membersIn(tag.wire),
    };
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: members.length == 1
            ? Color.alphaBlend(
                MemberTone.of(members.single, theme.brightness).wash,
                colors.surfaceContainerLow,
              )
            : colors.surfaceContainerHigh,
        shape: AppShape.card,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Text(
                '“',
                style: theme.textTheme.displaySmall?.copyWith(
                  color: colors.primary,
                  height: 1,
                ),
              ),
            ),
            SelectableText(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.85),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetHeading extends StatelessWidget {
  const _SetHeading({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text('全部图片', style: theme.textTheme.titleMedium),
        const SizedBox(width: 8),
        Text(
          '$count 张',
          style: theme.textTheme.bodySmall?.copyWith(
            fontFeatures: AppTheme.tabular,
          ),
        ),
      ],
    );
  }
}

/// The set from [first] on, as square thumbnails; a tap hands its index on.
class _ImageGrid extends StatelessWidget {
  const _ImageGrid({
    required this.item,
    required this.first,
    required this.columns,
    required this.onOpen,
    this.tagOf,
  });
  final FanartItem item;
  final int first;
  final int columns;
  final void Function(int index, ImageProvider? shown) onOpen;

  /// The pictures' tags, unless the page already shows them large.
  final Object Function(int index)? tagOf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const gap = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var index = first; index < item.images.length; index++)
              _thumb(
                context,
                index,
                side,
                MediaImagePolicy.preview(
                  item.images[index],
                  logicalWidth: side,
                  logicalHeight: side,
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                ),
                theme.colorScheme,
              ),
          ],
        );
      },
    );
  }

  Widget _thumb(
    BuildContext context,
    int index,
    double side,
    ImageProvider image,
    ColorScheme colors,
  ) => SizedBox.square(
    dimension: side,
    child: Semantics(
      button: true,
      label: '第 ${index + 1} 张图片',
      child: AppPressable(
        radius: AppTokens.controlRadius,
        onTap: () => onOpen(index, image),
        child: ArtworkHero(
          tag: tagOf?.call(index),
          imageFor: (_) => image,
          radius: AppTokens.controlRadius,
          child: AppShape.clip(
            AppTokens.controlRadius,
            Image(
              image: image,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(
                color: colors.surfaceContainerHigh,
                child: Icon(AppIcons.imageError, color: colors.outline),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AuthorCard extends ConsumerWidget {
  const _AuthorCard({required this.item});
  final FanartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mid =
        item.identity.source != ContentSource.doubanTopic &&
            validBilibiliMid(item.authorUid)
        ? item.authorUid
        : null;
    final member = [
      for (final tag in item.characterTags) ...AppTheme.membersIn(tag.wire),
    ].firstOrNull;
    final source = item.identity.source == ContentSource.doubanTopic
        ? '豆瓣'
        : 'B 站动态';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      child: Row(
        children: [
          CreatorLink(
            mid: mid,
            child: MemberRing(
              member: member,
              size: 44,
              child: CircleAvatar(
                radius: member == null ? 22 : 18,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundImage: item.authorAvatarUrl == null
                    ? null
                    : MediaImagePolicy.preview(
                        item.authorAvatarUrl!,
                        logicalWidth: 44,
                        devicePixelRatio: MediaQuery.devicePixelRatioOf(
                          context,
                        ),
                      ),
                child: Text(
                  item.authorName.isEmpty
                      ? '?'
                      : item.authorName.characters.first,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: CreatorLink(
              mid: mid,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.authorName.isEmpty ? '未知作者' : item.authorName,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '发布于 $source',
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          if (mid != null || item.authorSpaceUrl != null)
            AppButton(
              filled: true,
              onPressed: mid != null
                  ? () => openCreatorPage(context, mid)
                  : () => ref
                        .read(externalLinkServiceProvider)
                        .open(item.authorSpaceUrl!),
              child: const Text('作者主页'),
            ),
        ],
      ),
    );
  }
}

/// Long vertical artwork is common here, so the image keeps its aspect ratio
/// instead of being cropped into a fixed box.
///
/// With a [cap] (the first image of a one-column detail) a picture taller
/// than the cap shows its top as a preview and says so, with a way to the
/// whole of it; the author and the words then stay near the first screen.
/// The ratio comes from the preview the page decodes anyway, never from an
/// extra download.
class _DetailImage extends StatefulWidget {
  const _DetailImage({
    required this.item,
    required this.index,
    required this.heroTag,
    required this.onTap,
    this.cap,
    this.art,
    super.key,
  });

  final FanartItem item;
  final int index;
  final Object heroTag;

  /// Opens the original, from the picture as it is drawn here.
  final ValueChanged<ImageProvider?> onTap;
  final double? cap;

  /// A smaller copy already decoded, in the picture's place until the
  /// preview is: the page then opens at its final layout.
  final ImageProvider? art;

  @override
  State<_DetailImage> createState() => _DetailImageState();
}

class _DetailImageState extends State<_DetailImage> {
  /// How far past the cap a picture must reach to count as long.
  static const _longFactor = 1.4;

  /// What is drawn, once laid out.
  ImageProvider? shown;

  ImageStream? _stream;
  ImageStream? _artStream;
  late final _listener = ImageStreamListener((info, synchronous) {
    final ratio = info.image.width / info.image.height;
    // The listener holds its own handle to the image; only the ratio is
    // kept, so the handle is released at once.
    info.dispose();
    if (!mounted || ratio == _ratio) return;
    // A cached preview answers during this widget's own build (from
    // _watch): the ratio is then simply read by that build.
    if (synchronous) {
      _ratio = ratio;
    } else {
      setState(() => _ratio = ratio);
    }
  }, onError: (_, _) {});

  /// Width over height, once a copy has decoded.
  double? _ratio;

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _artStream?.removeListener(_listener);
    super.dispose();
  }

  ImageStream _watch(ImageStream? current, ImageProvider provider) {
    final stream = provider.resolve(createLocalImageConfiguration(context));
    if (stream.key == current?.key) return current!;
    current?.removeListener(_listener);
    return stream..addListener(_listener);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // A preview sized to the column; tapping opens the original.
        final provider = MediaImagePolicy.preview(
          widget.item.images[widget.index],
          logicalWidth: constraints.maxWidth,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          detail: true,
        );
        shown = provider;
        final art = widget.art;
        if (widget.cap != null) {
          if (art != null) _artStream = _watch(_artStream, art);
          _stream = _watch(_stream, provider);
        }
        final cap = widget.cap;
        final ratio = _ratio;
        // Only long art is cut: a picture that overshoots the cap by a
        // little (an ordinary portrait) is shown whole rather than trimmed
        // by a few pixels and called long.
        final capped =
            cap != null &&
            ratio != null &&
            constraints.maxWidth / ratio > cap * _longFactor;
        final pending = Container(
          height: 160,
          color: theme.colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const AppLoading.inline(size: 22),
        );
        Widget image = Image(
          image: provider,
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          width: double.infinity,
          height: capped ? cap : null,
          errorBuilder: (context, error, stack) => Container(
            height: 160,
            color: theme.colorScheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: Text(
              '图片加载失败',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          frameBuilder: (context, child, frame, synchronous) =>
              synchronous || frame != null
              ? child
              : art == null
              ? pending
              : Image(
                  image: art,
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topCenter,
                  width: double.infinity,
                  height: capped ? cap : null,
                  errorBuilder: (_, _, _) => pending,
                ),
        );
        if (capped) {
          image = Stack(
            children: [
              image,
              // The cut is said, not hidden: a fade and a way to the rest.
              Positioned.fill(
                top: cap * .7,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          theme.colorScheme.surface.withValues(alpha: 0),
                          theme.colorScheme.surface.withValues(alpha: .85),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Center(
                  child: AppButton.withIcon(
                    filled: true,
                    onPressed: () => widget.onTap(provider),
                    icon: const Icon(AppIcons.expandImage, size: 18),
                    label: const Text('看完整长图'),
                  ),
                ),
              ),
            ],
          );
        }
        return GestureDetector(
          onTap: () => widget.onTap(provider),
          child: ArtworkHero(
            tag: widget.heroTag,
            imageFor: (_) => provider,
            radius: AppTokens.cardRadius,
            alignment: Alignment.topCenter,
            child: AppShape.clip(AppTokens.cardRadius, image),
          ),
        );
      },
    );
  }
}

/// Who appears and what kind of work it is, in the members' colours, and
/// how it has done where it was published.
class _Facts extends StatelessWidget {
  const _Facts({required this.item});
  final FanartItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget plain(String label, {IconData? icon}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            if (icon != null)
              Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
                fontFeatures: AppTheme.tabular,
              ),
            ),
          ],
        ),
      ),
    );
    final facts = <Widget>[
      for (final tag in item.characterTags)
        MemberTag(
          member: AppTheme.membersIn(tag.wire).firstOrNull ?? tag.wire,
          label: tag.wire,
        ),
      plain(item.category.wire),
      if (item.viewCount != null)
        plain('播放 ${item.viewCount}', icon: AppIcons.play),
      if (item.favoriteCount != null)
        plain('收藏 ${item.favoriteCount}', icon: AppIcons.collectCount),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(spacing: 6, runSpacing: 6, children: facts),
    );
  }
}
