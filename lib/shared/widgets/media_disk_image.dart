import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/platform/image_disk_cache.dart';

/// A network picture that is kept on disk once it has been decoded, so an
/// error page or a broken download is never stored.
@immutable
class DiskCachedImage extends ImageProvider<DiskCachedImage> {
  const DiskCachedImage(this.url);
  final String url;

  static final _client = HttpClient()..autoUncompress = false;

  @override
  Future<DiskCachedImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    DiskCachedImage key,
    ImageDecoderCallback decode,
  ) {
    final chunks = StreamController<ImageChunkEvent>();
    return MultiFrameImageStreamCompleter(
      codec: _load(decode, chunks),
      chunkEvents: chunks.stream,
      scale: 1,
      debugLabel: url,
    );
  }

  Future<ui.Codec> _load(
    ImageDecoderCallback decode,
    StreamController<ImageChunkEvent> chunks,
  ) async {
    try {
      final stored = await ImageDiskCache.read(url);
      if (stored != null) {
        return await decode(await ui.ImmutableBuffer.fromUint8List(stored));
      }
      final bytes = await _fetch(chunks);
      final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
      unawaited(ImageDiskCache.write(url, bytes));
      return codec;
    } catch (_) {
      // A failure must not stay cached as the picture.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    } finally {
      unawaited(chunks.close());
    }
  }

  Future<Uint8List> _fetch(StreamController<ImageChunkEvent> chunks) async {
    final uri = Uri.base.resolve(url);
    final response = await (await _client.getUrl(uri)).close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw NetworkImageLoadException(
        statusCode: response.statusCode,
        uri: uri,
      );
    }
    final bytes = await consolidateHttpClientResponseBytes(
      response,
      onBytesReceived: (received, total) => chunks.add(
        ImageChunkEvent(
          cumulativeBytesLoaded: received,
          expectedTotalBytes: total,
        ),
      ),
    );
    if (bytes.isEmpty) throw StateError('empty image: $uri');
    return bytes;
  }

  @override
  bool operator ==(Object other) =>
      other is DiskCachedImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'DiskCachedImage("$url")';
}
