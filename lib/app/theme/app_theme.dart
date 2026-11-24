import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_tokens.dart';

abstract final class AppTheme {
  static const dianaPink = Color(0xFFE799B0);
  static const deepRose = Color(0xFF8A3E59);
  static const ink = Color(0xFF451E2C);

  /// D4 typography defaults (`headlineSmall` 32/w700, `titleLarge` 20/w600,
  /// `letterSpacing: 0` across slots, body density preserved).
  static const bool useD4Typography = true;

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
    bool? d4Typography,
  }) {
    final d4 = d4Typography ?? useD4Typography;
    if (!boldText && !highContrast && d4 == useD4Typography) {
      return brightness == Brightness.dark ? dark : light;
    }
    return _build(
      brightness,
      boldText: boldText,
      highContrast: highContrast,
      d4Typography: d4,
    );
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
    bool d4Typography = useD4Typography,
  }) {
    final dark = brightness == Brightness.dark;
    final page = dark ? AppTokens.pageDark : AppTokens.pageLight;
    final content = dark ? AppTokens.contentDark : AppTokens.contentLight;
    final control = dark ? AppTokens.controlDark : AppTokens.controlLight;
    final onSurface = dark ? AppTokens.textDark : AppTokens.textLight;
    final outline = dark ? const Color(0xFF8E8796) : const Color(0xFF8A838F);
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
          surfaceDim: dark ? const Color(0xFF0E0D10) : const Color(0xFFEAE7E9),
          surfaceBright: dark ? const Color(0xFF34313A) : Colors.white,
          surfaceContainerLowest: dark ? const Color(0xFF100F12) : Colors.white,
          surfaceContainerLow: content,
          surfaceContainer: content,
          surfaceContainerHigh: control,
          surfaceContainerHighest: dark
              ? const Color(0xFF332F37)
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
    final double? tracking = d4Typography ? 0 : null;
    TextStyle? tuneExtra(TextStyle? style) {
      if (style == null || (!d4Typography && !boldText)) return style;
      return style.copyWith(
        fontWeight: boldText
            ? _stepWeight(style.fontWeight ?? FontWeight.w400, true)
            : null,
        letterSpacing: tracking,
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
        fontSize: d4Typography ? 32 : 28,
        fontWeight: _stepWeight(
          d4Typography ? FontWeight.w700 : FontWeight.w800,
          boldText,
        ),
        height: 1.18,
        letterSpacing: tracking,
      ),
      titleLarge: base.textTheme.titleLarge!.copyWith(
        fontSize: d4Typography ? 20 : 19,
        fontWeight: _stepWeight(
          d4Typography ? FontWeight.w600 : FontWeight.w700,
          boldText,
        ),
        height: 1.3,
        letterSpacing: tracking,
      ),
      titleMedium: base.textTheme.titleMedium!.copyWith(
        fontSize: 16,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.35,
        letterSpacing: tracking,
      ),
      titleSmall: base.textTheme.titleSmall!.copyWith(
        fontSize: 14,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.35,
        letterSpacing: tracking,
      ),
      bodyLarge: base.textTheme.bodyLarge!.copyWith(
        fontSize: 15,
        fontWeight: boldText
            ? _stepWeight(
                base.textTheme.bodyLarge!.fontWeight ?? FontWeight.w400,
                true,
              )
            : null,
        height: 1.5,
        letterSpacing: tracking,
      ),
      bodyMedium: base.textTheme.bodyMedium!.copyWith(
        fontSize: 14,
        fontWeight: boldText
            ? _stepWeight(
                base.textTheme.bodyMedium!.fontWeight ?? FontWeight.w400,
                true,
              )
            : null,
        height: 1.45,
        letterSpacing: tracking,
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
        letterSpacing: tracking,
      ),
      labelLarge: base.textTheme.labelLarge!.copyWith(
        fontSize: 14,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        letterSpacing: tracking,
      ),
      labelMedium: base.textTheme.labelMedium!.copyWith(
        fontSize: 12,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.3,
        letterSpacing: tracking,
      ),
      labelSmall: base.textTheme.labelSmall!.copyWith(
        fontSize: 11,
        fontWeight: _stepWeight(FontWeight.w600, boldText),
        height: 1.3,
        color: colors.onSurfaceVariant,
        letterSpacing: tracking,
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
