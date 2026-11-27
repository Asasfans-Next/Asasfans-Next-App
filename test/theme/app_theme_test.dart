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
    'AppTokens and AppShape provide radii, continuous curvature, and concentric math',
    () {
      expect(AppTokens.compact, 600);
      expect(AppTokens.medium, 600);
      expect(AppTokens.expanded, 840);
      expect(AppTokens.large, 1200);
      expect(AppTokens.cardPadding, 16);
      expect(AppTokens.rowInset, const EdgeInsets.fromLTRB(16, 0, 12, 0));
      expect(AppTokens.rowLeadingGap, 12);
      expect(AppTokens.smallRadius, 10);
      expect(AppTokens.controlRadius, 14);
      expect(AppTokens.cardRadius, 20);
      expect(AppTokens.panelRadius, 34);
      expect(AppTokens.artworkRadius, 14);
      expect(AppTokens.navIndicatorRadius, 18);
      expect(AppTokens.playerArtworkRadius, 20);
      expect(AppTokens.nestedThumbRadius, 6);
      expect(AppTokens.pillRadius, 999);
      expect(AppTokens.bottomChromeObstruction.value, 0);
      expect(AppTokens.cardShadow(Brightness.dark), isEmpty);
      expect(AppTokens.cardShadow(Brightness.light), hasLength(2));

      expect(AppShape.card, isA<RoundedSuperellipseBorder>());
      expect(AppShape.border(20), isA<RoundedSuperellipseBorder>());
      expect(AppShape.verticalTop(34), isA<RoundedSuperellipseBorder>());
      expect(AppShape.clip(20, const SizedBox()), isA<ClipRSuperellipse>());
      expect(AppShape.inner(20, 8), 12);
      expect(AppShape.inner(16, 12), AppTokens.smallRadius);
    },
  );

  for (final brightness in Brightness.values) {
    test(
      '$brightness resolve applies editorial typography, icon defaults, boldText, and highContrast',
      () {
        final base = AppTheme.resolve(brightness);
        expect(
          identical(
            base,
            brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
          ),
          isTrue,
        );
        expect(base.textTheme.headlineSmall!.fontSize, 32);
        expect(base.textTheme.headlineSmall!.fontWeight, FontWeight.w700);
        expect(base.textTheme.titleLarge!.fontSize, 20);
        expect(base.textTheme.titleLarge!.fontWeight, FontWeight.w600);
        expect(base.textTheme.bodyLarge!.height, 1.55);
        expect(base.textTheme.bodyMedium!.fontSize, 14);
        expect(base.textTheme.bodyMedium!.height, 1.48);
        expect(base.textTheme.bodySmall!.fontSize, 12);
        expect(base.textTheme.labelSmall!.fontSize, 11);
        expect(base.textTheme.labelSmall!.fontWeight, FontWeight.w500);
        for (final style in [
          base.textTheme.headlineSmall!,
          base.textTheme.titleLarge!,
          base.textTheme.titleMedium!,
          base.textTheme.bodyLarge!,
          base.textTheme.bodyMedium!,
          base.textTheme.bodySmall!,
          base.textTheme.labelLarge!,
          base.textTheme.labelSmall!,
        ]) {
          expect(style.letterSpacing, 0);
        }

        expect(base.iconTheme.fill, 0);
        expect(base.iconTheme.weight, 400);
        expect(base.iconTheme.opticalSize, 24);
        expect(base.primaryIconTheme.fill, 0);
        expect(base.primaryIconTheme.weight, 400);
        expect(base.primaryIconTheme.opticalSize, 24);

        final bold = AppTheme.resolve(brightness, boldText: true);
        for (final pair in [
          (base.textTheme.headlineSmall!, bold.textTheme.headlineSmall!),
          (base.textTheme.titleLarge!, bold.textTheme.titleLarge!),
          (base.textTheme.titleMedium!, bold.textTheme.titleMedium!),
          (base.textTheme.bodyLarge!, bold.textTheme.bodyLarge!),
          (base.textTheme.bodyMedium!, bold.textTheme.bodyMedium!),
          (base.textTheme.bodySmall!, bold.textTheme.bodySmall!),
          (base.textTheme.labelLarge!, bold.textTheme.labelLarge!),
          (base.textTheme.labelSmall!, bold.textTheme.labelSmall!),
        ]) {
          expect(
            pair.$2.fontWeight!.value,
            greaterThan((pair.$1.fontWeight ?? FontWeight.w400).value),
          );
        }

        final hc = AppTheme.resolve(brightness, highContrast: true);
        expect(hc.colorScheme.onSurfaceVariant, hc.colorScheme.onSurface);
        expect(hc.colorScheme.outlineVariant, hc.colorScheme.outline);
      },
    );
  }

  test(
    'AppIcons.backOf defaults to platform-adaptive icons and supports opt-out',
    () {
      expect(AppIcons.backOf(TargetPlatform.iOS), AppIcons.backApple);
      expect(AppIcons.backOf(TargetPlatform.macOS), AppIcons.backApple);
      expect(AppIcons.backOf(TargetPlatform.android), AppIcons.back);
      expect(AppIcons.backOf(TargetPlatform.windows), AppIcons.back);
      for (final platform in TargetPlatform.values) {
        expect(AppIcons.backOf(platform, adaptive: false), AppIcons.back);
      }
      expect(AppIcons.favorite, isNot(AppIcons.favoriteOn));
      expect(AppIcons.follow, isNot(AppIcons.followOn));
    },
  );
}
