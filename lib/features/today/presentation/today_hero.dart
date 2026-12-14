import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/media_cover.dart';
import '../../../shared/widgets/page_heading.dart';
import '../../content/domain/fanart_repository.dart';

/// Today's opening picture: one of the drawn works with the date over it.
/// Edge to edge and up under the status bar on a window without a sidebar,
/// where the card after it rises over its lower edge; a banner inside the
/// page's margins beside the sidebar.
class TodayHero extends StatelessWidget {
  const TodayHero({
    required this.item,
    required this.title,
    required this.subtitle,
    required this.banner,
    required this.onOpen,
    super.key,
  });

  /// Null while the works are on their way: the place is held, unpictured.
  final FanartItem? item;
  final String title;
  final Widget subtitle;
  final bool banner;
  final VoidCallback? onOpen;

  /// How far the card after an edge-to-edge picture rises over it.
  static const overlap = 40.0;

  /// Half the screen on a phone, within what still leaves the schedule in
  /// view below it.
  static double extent(BuildContext context) =>
      (MediaQuery.sizeOf(context).height * .5).clamp(320.0, 460.0);

  /// A banner's height for the width it is given.
  static double bannerExtent(double width) => (width * .34).clamp(240.0, 360.0);

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final gutter = banner
        ? 24.0
        : AppTokens.gutter(MediaQuery.sizeOf(context).width);
    final base = AppTheme.resolve(
      Brightness.dark,
      boldText: MediaQuery.boldTextOf(context),
      highContrast: MediaQuery.highContrastOf(context),
    );
    // Over a picture the quieter words still have to be read: nearly white,
    // where the dark page's own grey would sink into a mid-toned drawing.
    final dark = base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        onSurfaceVariant: const Color(0xDEFFFFFF),
      ),
    );
    final picture = LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          if (item case final item?)
            MediaCover(
              image: item.images.first,
              aspectRatio: constraints.maxWidth / constraints.maxHeight,
              // A tall picture keeps its upper part, where faces are.
              alignment: const Alignment(0, -.5),
            )
          else
            const ColoredBox(color: AppTokens.controlDark),
          // Darkened where words and the system's own marks sit; the middle
          // of the picture is left as drawn.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x52000000),
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xC2000000),
                ],
                stops: [0, .26, .44, 1],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  0,
                  gutter,
                  banner ? 20 : overlap + 16,
                ),
                child: Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Theme(
                    data: dark,
                    // Large text puts the credit on a line of its own above
                    // the date, which needs the whole width then.
                    child: MediaQuery.textScalerOf(context).scale(14) > 19
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item case final item?) ...[
                                _Credit(name: item.authorName),
                                const SizedBox(height: 8),
                              ],
                              RootHeading(title: title, subtitle: subtitle),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: RootHeading(
                                  title: title,
                                  subtitle: subtitle,
                                ),
                              ),
                              if (item case final item?)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 12,
                                  ),
                                  child: _Credit(name: item.authorName),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (banner) return AppShape.clip(AppTokens.cardRadius, picture);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: picture,
    );
  }
}

/// Who drew the picture, in its corner.
class _Credit extends StatelessWidget {
  const _Credit({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '打开这张二创，作者 $name',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          color: Color(0x66000000),
          shape: AppShape.pill,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 132),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
