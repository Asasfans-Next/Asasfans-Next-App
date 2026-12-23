import 'package:flutter/material.dart';

export 'app_shape.dart';

abstract final class AppTokens {
  // A cool, nearly neutral page with white cards on it, told apart by tone
  // alone. Colour has three jobs and no others: ink (inverseSurface) is what
  // can be done or has been chosen, magenta is what is on now (playing, kept,
  // the current place), and a member's colour is that member.
  static const pageLight = Color(0xFFF4F3F6);
  static const pageDark = Color(0xFF111113);
  static const contentLight = Colors.white;
  static const contentDark = Color(0xFF1C1C21);
  static const controlLight = Color(0xFFE8E6EB);
  static const controlDark = Color(0xFF25252A);

  /// A segmented control's thumb in dark mode, where it casts no shadow.
  static const thumbDark = Color(0xFF3A3A42);
  static const textLight = Color(0xFF1B1820);
  static const textDark = Color(0xFFF2F0F4);
  static const secondaryLight = Color(0xFF66626E);
  static const secondaryDark = Color(0xFFA8A3B0);
  static const dividerLight = Color(0xFFE9E7EE);
  static const dividerDark = Color(0xFF2C2C32);

  // Backgrounds for selected controls in light and dark themes.
  static const selectedLight = Color(0xFFFFC2D3);
  static const selectedDark = Color(0xFF8E0049);

  // Breakpoints (relational usage: `width < AppTokens.compact`,
  // `width >= AppTokens.medium`, `width >= AppTokens.expanded`,
  // `width >= AppTokens.large`):
  static const double compact = 600.0;
  static const double medium = 600.0;
  static const double expanded = 840.0;
  static const double large = 1200.0;

  // Compact controls in LoveIwara's proportions: 40 on touch widths, 34 on
  // wide desktop windows; wide rows keep their larger hit area by width.
  static const controlHeight = 40.0;
  static double controlTarget(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.android || TargetPlatform.iOS => 40,
        _ => MediaQuery.sizeOf(context).width < compact ? 40 : 34,
      };

  /// Whether this platform is operated by fingers. Visual size and hit area
  /// are separate there: controls may look 40 dp, but are hit at 48 dp.
  static bool touch(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };

  /// The minimum hit area for a control (Android guidance: 48 × 48 dp).
  static double touchTarget(BuildContext context) =>
      touch(context) ? 48 : controlTarget(context);

  /// Page side margin: 16 on phones, the same as the feeds' grids, and 24
  /// once there is room.
  static double gutter(double width) => width >= medium ? 24 : 16;

  /// The widest a root page's content grows; past it, the page keeps its
  /// start and leaves the rest of the window empty rather than centring.
  static const pageWidth = 1360.0;

  /// Space between sections of a page, and between items in a section.
  static const sectionGap = 32.0;
  static const itemGap = 12.0;

  // Card and grouped-row spacing tokens:
  static const double cardPadding = 16.0;
  static const EdgeInsets rowInset = EdgeInsets.fromLTRB(16, 0, 12, 0);
  static const double rowLeadingGap = 12.0;

  /// Artwork tiles keep one stable portrait box: the model carries no image
  /// dimensions, and a box that changed with each decode would move the grid.
  static const artworkRatio = 4 / 5;
  static const artworkRadius = 14.0;

  /// The widest a line of reading text runs: about 40 Chinese characters
  /// at the reading size. Wider windows centre the column.
  static const readingWidth = 720.0;

  /// Selection, expansion and fades.
  static const controlMotion = Duration(milliseconds: 240);

  /// A press sinking in and coming back.
  static const pressMotion = Duration(milliseconds: 120);

  /// Larger moves: a channel or a section arriving.
  static const emphasisMotion = Duration(milliseconds: 360);

  /// A page-level loading placeholder stays invisible this long, so an
  /// answer that comes back quickly never flashes a skeleton.
  static const loadingDelay = Duration(milliseconds: 200);

  /// The corner scale. Pressable controls are pills or circles (see
  /// AppButton); these are for what holds content: [smallRadius] for
  /// thumbnails, tags and tooltips, [controlRadius] for fields, menus and
  /// small tiles, [cardRadius] for cards, [panelRadius] for sheets and
  /// dialogs (10 / 14 / 20 / 34).
  static const double smallRadius = 10.0;
  static const double controlRadius = 14.0;
  static const double cardRadius = 20.0;
  static const double panelRadius = 34.0;
  static const double inputRadius = controlRadius;

  // Named special-case radii (replaces numeric literals):
  static const double navIndicatorRadius = 18.0;
  static const double playerArtworkRadius = 20.0;
  static const double nestedThumbRadius = 6.0;
  static const double pillRadius = 999.0;

  /// Reported by [AppShell] so root-overlay [AppToastHost] clears the active
  /// bottom dock / mini-player / wide player bar without coupling F4 and F6.
  /// Reset to 0 in [AppShell.dispose].
  static final ValueNotifier<double> bottomChromeObstruction =
      ValueNotifier<double>(0);

  /// A content card's lift: a hairline does the separating, the neutral
  /// contact shadow only suggests the card rests above the warm paper page.
  static List<BoxShadow> cardShadow(Brightness brightness) =>
      brightness == Brightness.dark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x07000000),
            blurRadius: 12,
            spreadRadius: -2,
            offset: Offset(0, 3),
          ),
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ];

  /// A card resting on a picture: deep enough to read as above it.
  static List<BoxShadow> raisedShadow(Brightness brightness) =>
      brightness == Brightness.dark
      ? const [
          BoxShadow(
            color: Color(0x73000000),
            blurRadius: 30,
            spreadRadius: -12,
            offset: Offset(0, 16),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x3D281432),
            blurRadius: 36,
            spreadRadius: -14,
            offset: Offset(0, 18),
          ),
        ];
}
