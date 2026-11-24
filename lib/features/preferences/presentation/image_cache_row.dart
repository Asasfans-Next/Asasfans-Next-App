import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/platform/image_disk_cache.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_toast.dart';

/// What the thumbnails kept on this device take up, and clearing them.
class ImageCacheRow extends StatefulWidget {
  const ImageCacheRow({super.key});

  @override
  State<ImageCacheRow> createState() => _ImageCacheRowState();
}

class _ImageCacheRowState extends State<ImageCacheRow> {
  late Future<int> _size = ImageDiskCache.size();
  bool _clearing = false;

  Future<void> _clear() async {
    final confirmed = await showAppConfirm(
      context,
      title: '清除图片缓存？',
      confirmLabel: '清除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _clearing = true);
    var cleared = false;
    try {
      await ImageDiskCache.clear();
      cleared = true;
    } on Exception {
      // Reported below.
    }
    if (!mounted) return;
    setState(() {
      _clearing = false;
      _size = ImageDiskCache.size();
    });
    showAppToast(context, cleared ? '已清除图片缓存' : '清除失败，请稍后重试');
  }

  @override
  Widget build(BuildContext context) => AppRow(
    leading: const Icon(AppIcons.imageCache),
    title: const Text('图片缓存'),
    value: FutureBuilder(
      future: _size,
      builder: (_, snapshot) => Text(switch (snapshot.data) {
        null => '',
        final bytes => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB',
      }, style: const TextStyle(fontFeatures: AppTheme.tabular)),
    ),
    showChevron: true,
    enabled: !_clearing,
    onTap: _clear,
  );
}
