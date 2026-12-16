import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/config/app_version.dart';
import '../data/app_installer.dart';
import '../data/release_source.dart';
import '../domain/app_release.dart';

final currentVersion = AppVersion.tryParse(appVersion)!;

final releaseSourceProvider = Provider<ReleaseSource>((ref) {
  final github = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': appUserAgent,
      },
    ),
  );
  ref.onDispose(() => github.close(force: true));
  return ReleaseSource(ref.watch(publicApiClientProvider), github);
});

final appInstallerProvider = Provider<AppInstaller>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'User-Agent': appUserAgent},
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return AppInstaller(dio);
});

/// An in-place update under way: the share downloaded, then installing.
class AppUpdateState {
  const AppUpdateState({this.fraction, this.installing = false});
  final double? fraction;
  final bool installing;

  bool get busy => fraction != null || installing;
}

final appUpdateProvider = StateNotifierProvider<AppUpdate, AppUpdateState>(
  (ref) => AppUpdate(
    ref.watch(appInstallerProvider),
    ref.watch(releaseSourceProvider),
  ),
);

class AppUpdate extends StateNotifier<AppUpdateState> {
  AppUpdate(this._installer, this._source) : super(const AppUpdateState());
  final AppInstaller _installer;
  final ReleaseSource _source;

  /// The installer of [release], or of the newest release when it is null,
  /// that this build can apply in place; null when this platform or build
  /// updates through the download page, or the list cannot be read.
  Future<ReleaseAsset?> installerFor(AppRelease? release) async {
    try {
      release ??= newerRelease(await _source.releases(), currentVersion);
      return release == null ? null : await _installer.installerOf(release);
    } on Exception {
      return null;
    }
  }

  /// Downloads, checks and installs [asset]; one update at a time. Throws
  /// [AppUpdateFailure] with the reason to show.
  Future<void> install(ReleaseAsset asset) async {
    if (state.busy) return;
    state = const AppUpdateState(fraction: 0);
    try {
      final file = await _installer.download(
        asset,
        onProgress: (received) {
          // Whole percents, so the button repaints a hundred times at most.
          final fraction = (received * 100 ~/ asset.size).clamp(0, 100) / 100;
          if (mounted && fraction != state.fraction) {
            state = AppUpdateState(fraction: fraction);
          }
        },
      );
      if (mounted) state = const AppUpdateState(installing: true);
      await _installer.install(file);
    } finally {
      if (mounted) state = const AppUpdateState();
    }
  }
}

/// The last update check: null until one is asked for, then its progress
/// and result — the newer release, or null when this build is the newest.
final releaseCheckProvider =
    StateNotifierProvider<ReleaseCheck, AsyncValue<AppRelease?>?>(
      (ref) => ReleaseCheck(ref.watch(releaseSourceProvider)),
    );

class ReleaseCheck extends StateNotifier<AsyncValue<AppRelease?>?> {
  ReleaseCheck(this._source) : super(null);
  final ReleaseSource _source;
  Future<AppRelease?>? _running;

  /// A check already under way is joined, not repeated.
  Future<AppRelease?> check() =>
      _running ??= _check().whenComplete(() => _running = null);

  Future<AppRelease?> _check() async {
    state = const AsyncLoading();
    try {
      final newer = newerRelease(await _source.releases(), currentVersion);
      if (mounted) state = AsyncData(newer);
      return newer;
    } catch (error, stack) {
      if (mounted) state = AsyncError(error, stack);
      rethrow;
    }
  }
}
