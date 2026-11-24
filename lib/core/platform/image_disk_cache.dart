import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Thumbnails kept on this device between runs, in the system's cache
/// directory: never in the personal library and never in a backup.
abstract final class ImageDiskCache {
  static const _key = 'asasfans_images';

  // Originals opened in the viewer do not come through here, so the count
  // bounds the size: a preview is around a hundred kilobytes.
  static final _manager = CacheManager(
    Config(
      _key,
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 1500,
    ),
  );

  /// The stored bytes of [url], or null when there are none. A cache that
  /// cannot be read is a miss: the network still has the picture.
  static Future<Uint8List?> read(String url) async {
    try {
      final stored = await _manager.getFileFromCache(url);
      return await stored?.file.readAsBytes();
    } on Exception {
      return null;
    }
  }

  /// A failed write only costs the next run a download.
  static Future<void> write(String url, Uint8List bytes) async {
    try {
      await _manager.putFile(url, bytes);
    } on Exception {
      return;
    }
  }

  /// Bytes in use.
  static Future<int> size() async {
    final directory = Directory(
      p.join((await getTemporaryDirectory()).path, _key),
    );
    if (!await directory.exists()) return 0;
    var total = 0;
    await for (final entry in directory.list()) {
      if (entry is File) total += (await entry.stat()).size;
    }
    return total;
  }

  static Future<void> clear() => _manager.emptyCache();
}
