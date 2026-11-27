import 'dart:async';
import 'dart:io' show Platform;
import '../features/account/application/main_account_providers.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/window_appearance.dart';
import 'router/app_router.dart';
import 'router/app_shell.dart';
import 'glass_providers.dart';
import '../shared/widgets/app_toast.dart';
import '../shared/widgets/glass/app_glass_scope.dart';
import '../shared/widgets/glass/glass_policy.dart';
import 'theme/app_theme.dart';
import '../features/preferences/application/preferences_controller.dart';
import '../features/preferences/domain/app_preferences.dart';
import '../features/preferences/presentation/disclaimer_page.dart';
import '../features/operations/presentation/operations_host.dart';

class AsasfansApp extends ConsumerStatefulWidget {
  const AsasfansApp({super.key});

  @override
  ConsumerState<AsasfansApp> createState() => _AsasfansAppState();
}

class _AsasfansAppState extends ConsumerState<AsasfansApp> {
  @override
  void initState() {
    super.initState();
    // The native title bar follows the saved choice once it is known.
    ref.listenManual(
      preferencesControllerProvider.select(
        (state) => state.ready ? state.values.appearance : null,
      ),
      (_, appearance) {
        if (appearance != null) unawaited(WindowAppearance.apply(appearance));
      },
      fireImmediately: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only what the root draws: saving flags and home-module toggles must
    // not rebuild MaterialApp.
    final (ready, appearance, glass) = ref.watch(
      preferencesControllerProvider.select(
        (state) => (state.ready, state.values.appearance, state.values.glass),
      ),
    );
    ref.watch(collectionSyncProvider);
    final runtime = ref.watch(glassRuntimeProvider);
    return MaterialApp.router(
      title: 'Asasfans Next',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (appearance) {
        AppAppearance.system => ThemeMode.system,
        AppAppearance.light => ThemeMode.light,
        AppAppearance.dark => ThemeMode.dark,
      },
      builder: (context, child) {
        final boldText = MediaQuery.boldTextOf(context);
        final highContrast = MediaQuery.highContrastOf(context);
        final baseTheme = Theme.of(context);
        final effectiveTheme = boldText || highContrast
            ? AppTheme.resolve(
                baseTheme.brightness,
                boldText: boldText,
                highContrast: highContrast,
              ).copyWith(platform: baseTheme.platform)
            : baseTheme;
        final dark = effectiveTheme.brightness == Brightness.dark;
        final bars = dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;
        // Only where the page runs under the navigation bar (Android 10 and
        // later): elsewhere the system's own bar keeps its icon colour.
        final edgeToEdge =
            effectiveTheme.platform == TargetPlatform.android &&
            MediaQuery.viewPaddingOf(context).bottom > 0;
        final mq = MediaQuery.of(context);
        final macosTitlebarClearance =
            !kIsWeb &&
            Platform.isMacOS &&
            !Platform.environment.containsKey('FLUTTER_TEST') &&
            mq.padding.top < 28.0;
        final appTree = AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: bars.statusBarBrightness,
            statusBarIconBrightness: bars.statusBarIconBrightness,
            systemNavigationBarColor: edgeToEdge ? Colors.transparent : null,
            systemNavigationBarIconBrightness: edgeToEdge
                ? (dark ? Brightness.light : Brightness.dark)
                : null,
            systemNavigationBarContrastEnforced: edgeToEdge ? false : null,
          ),
          child: Theme(
            data: effectiveTheme,
            child: AppGlassScope(
              runtime: runtime,
              // No default-liquid flash while a saved clear preference is loading.
              mode: ready && glass != GlassChoice.smooth
                  ? GlassMaterialMode.liquid
                  : GlassMaterialMode.clear,
              detail: glass == GlassChoice.visual
                  ? GlassDetail.full
                  : GlassDetail.platform,
              // The default reading order, revealing focus clear of the bars.
              child: FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(
                  requestFocusCallback: revealFocusClear,
                ),
                child: AppToastHost(
                  child: StartupDisclaimerGate(
                    child: OperationsHost(child: child!),
                  ),
                ),
              ),
            ),
          ),
        );
        if (!macosTitlebarClearance) return appTree;
        return MediaQuery(
          data: mq.copyWith(
            padding: mq.padding.copyWith(top: 28.0),
            viewPadding: mq.viewPadding.copyWith(top: 28.0),
          ),
          child: appTree,
        );
      },
      routerConfig: ref.watch(appRouterProvider),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      locale: const Locale('zh', 'CN'),
    );
  }
}
