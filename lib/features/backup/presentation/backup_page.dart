import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_haptics.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../library/presentation/library_common.dart';
import '../application/backup_providers.dart';
import '../data/backup_files.dart';
import '../domain/personal_backup.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});
  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _busy = false;
  bool _merging = false;
  bool _previewing = false;
  String? _status;
  bool _failed = false;

  Future<void> _perform(Future<String> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _failed = false;
    });
    try {
      final result = await action();
      if (mounted) setState(() => _status = result);
    } catch (error) {
      if (mounted) {
        setState(() {
          _status = error is BackupFailure
              ? error.message
              : libraryError(error);
          _failed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _merging = false;
          _previewing = false;
        });
      }
    }
  }

  Future<void> _export(BuildContext anchor) {
    final box = anchor.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    final repository = ref.read(backupRepositoryProvider);
    final files = ref.read(backupFilesProvider);
    return _perform(() async {
      final bytes = await repository.export();
      if (!mounted) return '';
      final result = await files.save(bytes, origin);
      if (result == BackupExportResult.saved && mounted) {
        unawaited(AppHaptics.success(context));
      }
      return switch (result) {
        BackupExportResult.saved => '备份已保存',
        BackupExportResult.shared => '已交给系统分享',
        BackupExportResult.dismissed => '已取消导出',
        BackupExportResult.unknown => '已打开系统分享，请确认文件是否保存',
      };
    });
  }

  Future<void> _import() {
    final repository = ref.read(backupRepositoryProvider);
    final files = ref.read(backupFilesProvider);
    return _perform(() async {
      final bytes = await files.pick();
      if (!mounted) return '';
      if (bytes == null) return '已取消导入';
      final backup = await repository.inspect(bytes);
      if (!mounted) return '';
      setState(() => _previewing = true);
      final confirmed = await showAppDialog<bool>(
        context,
        builder: (context) => _ImportPreview(summary: backup.summary),
      );
      if (!mounted) return '';
      setState(() => _previewing = false);
      if (confirmed != true) return '已取消导入';
      setState(() => _merging = true);
      await repository.merge(backup);
      return '备份已合并';
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_merging,
    child: Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('备份与恢复')),
      body: Builder(
        // Inside the body, so MediaQuery carries the page bar height.
        builder: (context) => LibraryBody(
          child: ListView(
            padding: pageInsets(context, top: 4),
            children: [
              AppSection(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppTokens.cardPadding),
                    child: Row(
                      children: [
                        const ToneBadge(
                          icon: AppIcons.backup,
                          member: '嘉然',
                          size: 56,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '个人资料',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  Builder(
                                    builder: (anchor) => AppButton.withIcon(
                                      primary: true,
                                      icon: const Icon(AppIcons.exportData),
                                      label: const Text('导出备份'),
                                      onPressed: _busy
                                          ? null
                                          : () => _export(anchor),
                                    ),
                                  ),
                                  AppButton.withIcon(
                                    tonal: true,
                                    icon: const Icon(AppIcons.importData),
                                    label: const Text('导入备份'),
                                    onPressed: _busy ? null : _import,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_busy && !_previewing)
                    AppRow(
                      leading: const AppLoading.inline(size: 20),
                      title: Text(_merging ? '正在合并' : '正在处理'),
                    )
                  else if (_status case final status?)
                    AppRow(
                      leading: Icon(
                        _failed ? AppIcons.error : AppIcons.info,
                        color: _failed
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                      title: Semantics(
                        liveRegion: true,
                        child: Text(
                          status,
                          style: _failed
                              ? TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ImportPreview extends StatelessWidget {
  const _ImportPreview({required this.summary});
  final BackupSummary summary;
  @override
  Widget build(BuildContext context) {
    final time = summary.exportedAt.toLocal();
    return AppDialog(
      title: const Text('合并此备份？'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('导出于 ${time.year}-${time.month}-${time.day}'),
              const SizedBox(height: 16),
              const Text('备份包含'),
              for (final entry in const {
                'collection_folders': '收藏夹',
                'collection_items': '收藏',
                'watch_later': '稍后看',
                'content_history': '历史记录',
                'local_subscriptions': '本地订阅',
                'calendar_follows': '星标场次',
                'calendar_member_follows': '成员关注',
                'music_favorites': '收藏的歌',
                'music_playlists': '歌单',
                'music_playlist_songs': '歌单里的歌',
                'preferences': '偏好设置',
                'content_rules': '内容规则',
                'rule_settings': '规则设置',
                'subscription_reads': '更新已读状态',
                'saved_channels': '保存的频道',
              }.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    '${entry.value}：${summary.counts[entry.key] ?? 0} 项',
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                ),
              const SizedBox(height: 16),
              const Text(
                '不清空现有资料。重复收藏、稍后看、订阅、已读状态、规则和偏好保留本机设置；内容、历史和日程合并较新记录。',
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        AppButton(
          primary: true,
          onPressed: () => Navigator.pop(context, true),
          child: const Text('确认合并'),
        ),
      ],
    );
  }
}
