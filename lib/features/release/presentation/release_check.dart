import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../application/release_providers.dart';
import '../data/app_installer.dart';
import '../domain/app_release.dart';

/// 检查更新 from 我的: the newer release in a dialog, or a line saying this
/// build is the newest or why the check failed.
Future<void> checkForUpdates(BuildContext context, WidgetRef ref) async {
  final toast = captureAppToast(context);
  final AppRelease? release;
  try {
    release = await ref.read(releaseCheckProvider.notifier).check();
  } on ApiFailure catch (failure) {
    toast('检查更新失败：${failure.message}');
    return;
  }
  if (!context.mounted) return;
  if (release == null) {
    toast('已是最新版本 $currentVersion');
  } else {
    await showReleaseDialog(context, release);
  }
}

/// The site's download page with this platform picked; it offers mirrors
/// for networks that cannot reach GitHub.
Uri downloadPage(TargetPlatform platform) =>
    Uri.https('len5010.top', '/download', {'p': platform.name.toLowerCase()});

/// 下载并安装 where this build can update itself in place (the Android
/// release package, the installed Windows copy), 前往下载 otherwise. The
/// download keeps going when the dialog holding the button closes, and any
/// button shows its progress.
class AppUpdateButton extends ConsumerStatefulWidget {
  const AppUpdateButton({
    super.key,
    required this.onDownloadPage,
    this.release,
    this.onInstall,
  });

  /// The release to install; null for the newest one.
  final AppRelease? release;
  final VoidCallback onDownloadPage;

  /// Called when the user starts an in-place update.
  final VoidCallback? onInstall;

  @override
  ConsumerState<AppUpdateButton> createState() => _AppUpdateButtonState();
}

class _AppUpdateButtonState extends ConsumerState<AppUpdateButton> {
  late final _asset = ref
      .read(appUpdateProvider.notifier)
      .installerFor(widget.release);

  Future<void> _install(ReleaseAsset asset) async {
    widget.onInstall?.call();
    final toast = captureAppToast(context);
    final links = ref.read(externalLinkServiceProvider);
    try {
      await ref.read(appUpdateProvider.notifier).install(asset);
    } on AppUpdateFailure catch (failure) {
      toast(
        failure.message,
        actionLabel: '前往下载',
        onAction: () => links.open(downloadPage(defaultTargetPlatform)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateProvider);
    return FutureBuilder<ReleaseAsset?>(
      future: _asset,
      builder: (context, snapshot) {
        final asset = snapshot.data;
        if (!update.busy && asset == null) {
          return AppButton(
            primary: true,
            onPressed: widget.onDownloadPage,
            child: const Text('前往下载'),
          );
        }
        final fraction = update.fraction;
        return AppButton(
          primary: true,
          onPressed: update.busy || asset == null
              ? null
              : () => _install(asset),
          child: Text(
            update.installing
                ? '正在安装'
                : fraction != null
                ? '正在下载 ${(fraction * 100).round()}%'
                : '下载并安装',
            style: const TextStyle(fontFeatures: AppTheme.tabular),
          ),
        );
      },
    );
  }
}

Future<void> showReleaseDialog(BuildContext context, AppRelease release) =>
    showAppDialog<void>(
      context,
      builder: (_) => _ReleaseDialog(release: release),
    );

class _ReleaseDialog extends ConsumerWidget {
  const _ReleaseDialog({required this.release});
  final AppRelease release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final date = release.publishedAt?.toLocal();
    final notes = plainNotes(release.notes);
    return AppDialog(
      icon: Icon(AppIcons.appUpdate, color: theme.colorScheme.primary),
      title: Text('新版本 ${release.version}'),
      maxWidth: 440,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                '当前 $currentVersion',
                if (release.preRelease) '预发布版',
                if (date != null)
                  '${date.year}-${_two(date.month)}-${_two(date.day)} 发布',
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: AppTheme.tabular,
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(notes, style: theme.textTheme.bodyMedium),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('稍后'),
        ),
        AppButton(
          onPressed: () => _open(context, ref, release.page),
          child: const Text('发布页面'),
        ),
        AppUpdateButton(
          release: release,
          onDownloadPage: () =>
              _open(context, ref, downloadPage(defaultTargetPlatform)),
        ),
      ],
    );
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  Future<void> _open(BuildContext context, WidgetRef ref, Uri uri) async {
    final toast = captureAppToast(context);
    final opened = await ref.read(externalLinkServiceProvider).open(uri);
    if (!context.mounted) return;
    if (opened) {
      Navigator.pop(context);
    } else {
      toast('无法打开 $uri');
    }
  }
}

/// Release notes are Markdown; without a renderer, the marks come off and
/// list items keep a bullet.
@visibleForTesting
String plainNotes(String markdown) => [
  for (final line in markdown.split('\n'))
    line
        .replaceFirst(RegExp(r'^#{1,6}\s*'), '')
        .replaceFirstMapped(
          RegExp(r'^(\s*)[-*]\s+'),
          (match) => '${match[1]}• ',
        )
        .replaceAll('**', '')
        .replaceAll('`', ''),
].join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
