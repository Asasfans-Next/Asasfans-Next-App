import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_tokens.dart';

abstract final class AppTheme {
  static const dianaPink = Color(0xFFE799B0);
  static const deepRose = Color(0xFF8A3E59);
  static const ink = Color(0xFF451E2C);

  /// The logo's magenta, the same in light and dark: icon-only solid keys
  /// (play), switches, progress, badges and the kept heart. White on it is
  /// about 4.5:1, so text-bearing buttons use [accent] instead.
  static const brand = Color(0xFFE3157B);

  /// Accent text and icons, and the fill of text-bearing primary buttons
  /// (white on it about 6.4:1, 5.4:1 at the glass button's .86).
  static const accent = Color(0xFFBA0062);

  /// Accent text and icons in dark mode, and what sits on it.
  static const accentDark = Color(0xFFFFB0C8);
  static const onAccentDark = Color(0xFF650033);

  /// Text and icons on a selected background ([AppTokens.selectedLight] /
  /// [AppTokens.selectedDark]).
  static const onSelectedLight = Color(0xFF8E0049);
  static const onSelectedDark = Color(0xFFFFD9E3);

  /// Root page titles (RootHeading and a root bar's small title) are set in
  /// a subset of Douyin Sans Bold, renamed under its OFL licence and cut by
  /// tool/fonts/subset_title.py to [titleGlyphs] only. Other text keeps the
  /// platform font.
  static const titleFamily = 'AsasfansTitle';

  /// Every character a root title can show: the five root names in use and
  /// Today's date title ("12月14日 星期日").
  static const titleGlyphs = '0123456789月日星期一二三四五六音乐历我的';

  /// Member colours, keyed by the calendar's member names.
  static const memberColors = <String, Color>{
    'A-SOUL': Color(0xFFFC966E),
    '嘉然': Color(0xFFE799B0),
    '乃琳': Color(0xFF576690),
    '贝拉': Color(0xFFDB7D74),
    '心宜': Color(0xFFC93773),
    '思诺': Color(0xFF7252C0),
    '向晚': Color(0xFF5B9BD5),
    '珈乐': Color(0xFF9B72CF),
  };

  /// Names a member goes by in account names and tags, longest first so
  /// "A-SOUL_Official" is the group, not a member.
  static const _memberNames = <String, List<String>>{
    'A-SOUL': ['a-soul', 'asoul'],
    '嘉然': ['嘉然', 'diana'],
    '乃琳': ['乃琳', 'eileen'],
    '贝拉': ['贝拉', 'bella'],
    '心宜': ['心宜', 'fiona'],
    '思诺': ['思诺', 'gladys'],
  };

  /// The members a name or tag mentions, in [memberColors] order: "心宜&思诺"
  /// is two, "嘉然今天吃什么" one, a fan's own name none.
  static List<String> membersIn(String text) {
    final lower = text.toLowerCase();
    return [
      for (final entry in _memberNames.entries)
        if (entry.value.any(lower.contains)) entry.key,
    ];
  }

  /// Numbers that line up as they change: times, counts, durations.
  static const tabular = [FontFeature.tabularFigures()];

  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData resolve(
    Brightness brightness, {
    bool boldText = false,
    bool highContrast = false,
  }) {
    if (!boldText && !highContrast) {
      return brightness == Brightness.dark ? dark : light;
    }
    return _build(brightness, boldText: boldText, highContrast: highContrast);
  }

  static FontWeight _stepWeight(FontWeight weight, bool boldText) {
    if (!boldText) return weight;
    final stepped = ((weight.value ~/ 100) + 1).clamp(1, 9);
    return FontWeight.values[stepped - 1];
  }

  static ThemeData _build(
    Brightness brightness, {
    bool boldText = false,
    bool highContrast = false,
  }) {
    final dark = brightness == Brightness.dark;
    final page = dark ? AppTokens.pageDark : AppTokens.pageLight;
    final content = dark ? AppTokens.contentDark : AppTokens.contentLight;
    final control = dark ? AppTokens.controlDark : AppTokens.controlLight;
    final onSurface = dark ? AppTokens.textDark : AppTokens.textLight;
    final outline = dark ? const Color(0xFF8A8692) : const Color(0xFF88838D);
    final colors =
        ColorScheme.fromSeed(
          seedColor: dianaPink,
          brightness: brightness,
        ).copyWith(
          primary: dark ? dianaPink : deepRose,
          onPrimary: dark ? ink : Colors.white,
          primaryContainer: dark
              ? AppTokens.selectedDark
              : AppTokens.selectedLight,
          onPrimaryContainer: dark ? const Color(0xFFF6C7D6) : deepRose,
          // Diana pink is the selection and fill colour; ink keeps its text
          // readable. Small accent text stays on [primary] (deep rose in light).
          secondary: dianaPink,
          onSecondary: ink,
          secondaryContainer: dianaPink,
          onSecondaryContainer: ink,
          tertiary: dark ? const Color(0xFFB9A6F2) : const Color(0xFF6A4FB3),
          tertiaryContainer: dark
              ? const Color(0xFF2E2840)
              : const Color(0xFFEFEAFB),
          onTertiaryContainer: dark
              ? const Color(0xFFDCD2FF)
              : const Color(0xFF3F2C78),
          surface: page,
          surfaceDim: dark ? const Color(0xFF0C0C0E) : const Color(0xFFEAE7E9),
          surfaceBright: dark ? const Color(0xFF303036) : Colors.white,
          surfaceContainerLowest: dark ? const Color(0xFF0E0E10) : Colors.white,
          surfaceContainerLow: content,
          surfaceContainer: content,
          surfaceContainerHigh: control,
          surfaceContainerHighest: dark
              ? const Color(0xFF2E2E34)
              : const Color(0xFFE9E4E8),
          onSurface: onSurface,
          onSurfaceVariant: highContrast
              ? onSurface
              : (dark ? AppTokens.secondaryDark : AppTokens.secondaryLight),
          outline: outline,
          outlineVariant: highContrast
              ? outline
              : (dark ? AppTokens.dividerDark : AppTokens.dividerLight),
          surfaceTint: Colors.transparent,
          inverseSurface: dark
              ? const Color(0xFFEDEAF0)
              : const Color(0xFF2A2730),
          onInverseSurface: dark ? AppTokens.textLight : AppTokens.textDark,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    TextStyle? tuneExtra(TextStyle? style) {
      if (style == null) return null;
      return style.copyWith(
        fontWeight: boldText
            ? _stepWeight(style.fontWeight ?? FontWeight.w400, true)
            : null,
        letterSpacing: 0,
      );
    }

    // Four levels, each with one job: a root page's own title
    // (headlineSmall), a section within a page (titleLarge), an item or
    // compact bar title (titleMedium/titleSmall), and the quiet line of
    // facts under it (bodySmall/label*).
    final text = base.textTheme.copyWith(
      displayLarge: tuneExtra(base.textTheme.displayLarge),
      displayMedium: tuneExtra(base.textTheme.displayMedium),
      displaySmall: tuneExtra(base.textTheme.displaySmall),
      headlineLarge: tuneExtra(base.textTheme.headlineLarge),
      headlineMedium: tuneExtra(base.textTheme.headlineMedium),
      headlineSmall: base.textTheme.headlineSmall!.copyWith(
        fontSize: 32,
        fontWeight: _stepWeight(FontWeight.w700, boldText),
        height: 1.18,
        letterSpacing: 0,
      ),
      titleLarge: base.textTheme.titleLarge!.copyWith(
        fontSize: 20,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.3,
        letterSpacing: 0,
      ),
      titleMedium: base.textTheme.titleMedium!.copyWith(
        fontSize: 16,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.35,
        letterSpacing: 0,
      ),
      titleSmall: base.textTheme.titleSmall!.copyWith(
        fontSize: 14,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.35,
        letterSpacing: 0,
      ),
      bodyLarge: base.textTheme.bodyLarge!.copyWith(
        fontSize: 15,
        fontWeight: boldText
            ? _stepWeight(
                base.textTheme.bodyLarge!.fontWeight ?? FontWeight.w400,
                true,
              )
            : null,
        height: 1.55,
        letterSpacing: 0,
      ),
      bodyMedium: base.textTheme.bodyMedium!.copyWith(
        fontSize: 14,
        fontWeight: boldText
            ? _stepWeight(
                base.textTheme.bodyMedium!.fontWeight ?? FontWeight.w400,
                true,
              )
            : null,
        height: 1.48,
        letterSpacing: 0,
      ),
      bodySmall: base.textTheme.bodySmall!.copyWith(
        fontSize: 12,
        fontWeight: boldText
            ? _stepWeight(
                base.textTheme.bodySmall!.fontWeight ?? FontWeight.w400,
                true,
              )
            : null,
        height: 1.35,
        color: colors.onSurfaceVariant,
        letterSpacing: 0,
      ),
      labelLarge: base.textTheme.labelLarge!.copyWith(
        fontSize: 14,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        letterSpacing: 0,
      ),
      labelMedium: base.textTheme.labelMedium!.copyWith(
        fontSize: 12,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.3,
        letterSpacing: 0,
      ),
      labelSmall: base.textTheme.labelSmall!.copyWith(
        fontSize: 11,
        fontWeight: _stepWeight(FontWeight.w500, boldText),
        height: 1.3,
        color: colors.onSurfaceVariant,
        letterSpacing: 0,
      ),
    );
    final contrastBorder = highContrast
        ? BorderSide(color: colors.outline)
        : BorderSide.none;
    final cardShape = AppShape.border(
      AppTokens.cardRadius,
      side: BorderSide(
        color: highContrast
            ? colors.outline
            : colors.outlineVariant.withValues(alpha: .7),
      ),
    );
    final menuShape = AppShape.border(AppTokens.controlRadius);
    return base.copyWith(
      textTheme: text,
      iconTheme: IconThemeData(
        color: colors.onSurface,
        fill: 0,
        weight: 400,
        opticalSize: 24,
      ),
      primaryIconTheme: IconThemeData(
        color: colors.onPrimary,
        fill: 0,
        weight: 400,
        opticalSize: 24,
      ),
      scaffoldBackgroundColor: page,
      // One page motion on every platform; iOS keeps its slide, which
      // carries the edge swipe back, and Android previews the page under a
      // back gesture.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: switch (platform) {
              TargetPlatform.iOS => const CupertinoPageTransitionsBuilder(),
              TargetPlatform.android => PredictiveBackPageTransitionsBuilder(
                fallbackColor: page,
              ),
              _ => FadeForwardsPageTransitionsBuilder(backgroundColor: page),
            },
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: page,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: content,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        textColor: colors.onSurface,
        selectedColor: colors.onPrimaryContainer,
        selectedTileColor: colors.primaryContainer,
        minTileHeight: 56,
        minLeadingWidth: 24,
        horizontalTitleGap: 12,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: content,
        surfaceTintColor: Colors.transparent,
        shape: AppShape.border(AppTokens.panelRadius, side: contrastBorder),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: content,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: content,
        dragHandleColor: colors.outline.withValues(
          alpha: highContrast ? 1 : .45,
        ),
        dragHandleSize: const Size(36, 4),
        shape: AppShape.verticalTop(
          AppTokens.panelRadius,
          side: contrastBorder,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        // Chips follow AppButton: grey while off, pink tint once chosen.
        backgroundColor: control,
        selectedColor: colors.primaryContainer,
        checkmarkColor: colors.onPrimaryContainer,
        secondaryLabelStyle: text.labelLarge?.copyWith(
          color: colors.onPrimaryContainer,
        ),
        side: contrastBorder,
        shape: AppShape.pill,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          shape: AppShape.pill,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? dianaPink
              : null,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.transparent : null,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: dianaPink,
        linearTrackColor: dianaPink.withValues(alpha: .22),
        circularTrackColor: Colors.transparent,
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: dianaPink,
        textColor: ink,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: content,
        surfaceTintColor: Colors.transparent,
        shape: menuShape,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(content),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            menuShape.copyWith(side: BorderSide(color: colors.outlineVariant)),
          ),
          elevation: const WidgetStatePropertyAll(6),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: dark ? .5 : .14),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 6),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: MenuItemButton.styleFrom(
          minimumSize: const Size(160, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: text.bodyMedium,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.inverseSurface.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(AppTokens.smallRadius),
        ),
        textStyle: text.bodySmall?.copyWith(color: colors.onInverseSurface),
        waitDuration: const Duration(milliseconds: 500),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: colors.onInverseSurface,
        ),
        actionTextColor: dark ? deepRose : dianaPink,
        shape: AppShape.border(AppTokens.controlRadius),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(4),
        thickness: const WidgetStatePropertyAll(5),
        thumbColor: WidgetStatePropertyAll(
          colors.onSurface.withValues(alpha: .22),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: control,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.inputRadius),
          borderSide: contrastBorder,
        ),
        enabledBorder: highContrast
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTokens.inputRadius),
                borderSide: BorderSide(color: colors.outline),
              )
            : null,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.inputRadius),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
    );
  }
}
