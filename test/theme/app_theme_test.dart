import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/app/theme/app_tokens.dart';
import 'package:asasfans_next/shared/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    test('${theme.brightness} content surfaces are explicit neutrals', () {
      final c = theme.colorScheme;
      final dark = theme.brightness == Brightness.dark;
      expect(c.surface, dark ? AppTokens.pageDark : AppTokens.pageLight);
      expect(
        theme.cardTheme.color,
        dark ? AppTokens.contentDark : AppTokens.contentLight,
      );
      expect(
        c.surfaceContainerHigh,
        dark ? AppTokens.controlDark : AppTokens.controlLight,
      );
      expect(c.primary, dark ? AppTheme.dianaPink : AppTheme.deepRose);
      expect(theme.inputDecorationTheme.fillColor, c.surfaceContainerHigh);
      for (final background in [
        c.surface,
        c.surfaceContainer,
        c.surfaceContainerHigh,
      ]) {
        final fg = c.onSurface.computeLuminance(),
            bg = background.computeLuminance();
        expect(
          (fg > bg ? (fg + .05) / (bg + .05) : (bg + .05) / (fg + .05)),
          greaterThan(4.5),
        );
      }
    });
  }

  test(
    'Wave 1 tokens and AppShape preserve baseline geometry and concentric math',
    () {
      expect(AppTokens.compact, 600);
      expect(AppTokens.medium, 600);
      expect(AppTokens.expanded, 840);
      expect(AppTokens.large, 1200);
      expect(AppTokens.cardPadding, 16);
      expect(AppTokens.rowInset, const EdgeInsets.fromLTRB(16, 0, 12, 0));
      expect(AppTokens.rowLeadingGap, 12);
      expect(AppTokens.smallRadius, 8);
      expect(AppTokens.controlRadius, 12);
      expect(AppTokens.cardRadius, 16);
      expect(AppTokens.panelRadius, 28);
      expect(AppTokens.navIndicatorRadius, 18);
      expect(AppTokens.playerArtworkRadius, 20);
      expect(AppTokens.nestedThumbRadius, 6);
      expect(AppTokens.pillRadius, 999);
      expect(AppTokens.bottomChromeObstruction.value, 0);

      expect(AppShape.useContinuousCurvature, isFalse);
      expect(AppShape.card, isA<RoundedRectangleBorder>());
      expect(
        AppShape.border(20, continuous: true),
        isA<RoundedSuperellipseBorder>(),
      );
      expect(
        AppShape.verticalTop(34, continuous: true),
        isA<RoundedSuperellipseBorder>(),
      );
      expect(
        AppShape.clip(20, const SizedBox(), continuous: true),
        isA<ClipRSuperellipse>(),
      );
      expect(AppShape.inner(20, 8), 12);
      expect(AppShape.inner(16, 12), AppTokens.smallRadius);
    },
  );

  for (final brightness in Brightness.values) {
    test(
      '$brightness resolve handles boldText, highContrast, and D4 typography',
      () {
        final base = AppTheme.resolve(brightness);
        expect(
          identical(
            base,
            brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
          ),
          isTrue,
        );
        expect(base.textTheme.headlineSmall!.fontSize, 28);
        expect(base.textTheme.headlineSmall!.fontWeight, FontWeight.w800);
        expect(base.textTheme.titleLarge!.fontSize, 19);
        expect(base.textTheme.titleLarge!.fontWeight, FontWeight.w700);

        final bold = AppTheme.resolve(brightness, boldText: true);
        for (final pair in [
          (base.textTheme.headlineSmall!, bold.textTheme.headlineSmall!),
          (base.textTheme.titleLarge!, bold.textTheme.titleLarge!),
          (base.textTheme.titleMedium!, bold.textTheme.titleMedium!),
          (base.textTheme.bodyLarge!, bold.textTheme.bodyLarge!),
          (base.textTheme.bodyMedium!, bold.textTheme.bodyMedium!),
          (base.textTheme.bodySmall!, bold.textTheme.bodySmall!),
          (base.textTheme.labelLarge!, bold.textTheme.labelLarge!),
        ]) {
          expect(
            pair.$2.fontWeight!.value,
            greaterThan((pair.$1.fontWeight ?? FontWeight.w400).value),
          );
        }

        final hc = AppTheme.resolve(brightness, highContrast: true);
        expect(hc.colorScheme.onSurfaceVariant, hc.colorScheme.onSurface);
        expect(hc.colorScheme.outlineVariant, hc.colorScheme.outline);

        final d4 = AppTheme.resolve(brightness, d4Typography: true);
        expect(d4.textTheme.headlineSmall!.fontSize, 32);
        expect(d4.textTheme.headlineSmall!.fontWeight, FontWeight.w700);
        expect(d4.textTheme.titleLarge!.fontSize, 20);
        expect(d4.textTheme.titleLarge!.fontWeight, FontWeight.w600);
        expect(d4.textTheme.bodyMedium!.fontSize, 14);
        expect(d4.textTheme.bodySmall!.fontSize, 12);
        for (final style in [
          d4.textTheme.headlineSmall!,
          d4.textTheme.titleLarge!,
          d4.textTheme.titleMedium!,
          d4.textTheme.bodyLarge!,
          d4.textTheme.bodyMedium!,
          d4.textTheme.bodySmall!,
          d4.textTheme.labelLarge!,
          d4.textTheme.labelSmall!,
        ]) {
          expect(style.letterSpacing, 0);
        }
      },
    );
  }

  test('AppIcons.backOf preserves Wave 1 parity and adapts when enabled', () {
    for (final platform in TargetPlatform.values) {
      expect(AppIcons.backOf(platform), AppIcons.back);
    }
    expect(
      AppIcons.backOf(TargetPlatform.iOS, adaptive: true),
      AppIcons.backApple,
    );
    expect(
      AppIcons.backOf(TargetPlatform.macOS, adaptive: true),
      AppIcons.backApple,
    );
    expect(
      AppIcons.backOf(TargetPlatform.android, adaptive: true),
      AppIcons.back,
    );
    expect(
      AppIcons.backOf(TargetPlatform.windows, adaptive: true),
      AppIcons.back,
    );
  });
}
