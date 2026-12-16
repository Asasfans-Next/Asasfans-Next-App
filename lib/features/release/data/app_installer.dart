import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/app_release.dart';

/// Why an in-place update stopped, in words for the user.
class AppUpdateFailure implements Exception {
  const AppUpdateFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Downloads a release's installer, checks it against the listed SHA-256 and
/// hands it to the system. Android installs the APK over this app after the
/// user confirms; Windows runs the setup program of an installed copy and
/// quits. Other platforms, development builds and the portable Windows zip
/// update through the download page.
class AppInstaller {
  AppInstaller(this._dio);
  final Dio _dio;

  static const _channel = MethodChannel('asasfans.next/app_update');

  /// The file in [release] this build can put in place of itself, or null.
  Future<ReleaseAsset?> installerOf(AppRelease release) async {
    final String suffix;
    if (Platform.isAndroid) {
      // Only the production package: a development build would install the
      // release as a second app.
      if (await _channel.invokeMethod<bool>('available') != true) return null;
      suffix = '-android.apk';
    } else if (Platform.isWindows) {
      // The setup program leaves its uninstaller beside the executable; the
      // portable zip has none and is replaced by hand.
      final folder = path.dirname(Platform.resolvedExecutable);
      if (!File(path.join(folder, 'unins000.exe')).existsSync()) return null;
      suffix = '-windows-x64-setup.exe';
    } else {
      return null;
    }
    for (final asset in release.assets) {
      if (asset.name.endsWith(suffix)) return asset;
    }
    return null;
  }

  /// The verified file, from the first source that delivers it intact. A
  /// verified copy from an earlier attempt is reused; other files in the
  /// update folder are removed first.
  Future<File> download(
    ReleaseAsset asset, {
    void Function(int received)? onProgress,
  }) async {
    final folder = Directory(
      path.join((await getTemporaryDirectory()).path, 'asasfans_update'),
    );
    final file = File(path.join(folder.path, path.basename(asset.name)));
    if (await folder.exists()) {
      await for (final entity in folder.list()) {
        if (entity.path == file.path) continue;
        try {
          await entity.delete(recursive: true);
        } on FileSystemException {
          // An installer still running keeps its file; the next update
          // clears it.
        }
      }
    } else {
      await folder.create(recursive: true);
    }
    if (await _matches(file, asset)) return file;
    final part = File('${file.path}.part');
    var reason = '下载失败，请检查网络后重试';
    for (final source in asset.sources) {
      try {
        await _dio.downloadUri(
          source,
          part.path,
          onReceiveProgress: (received, _) => onProgress?.call(received),
        );
        if (await _matches(part, asset)) return await part.rename(file.path);
        reason = '下载的文件校验不通过';
      } on DioException {
        // The next source, or the reason above.
      }
    }
    if (await part.exists()) await part.delete();
    throw AppUpdateFailure(reason);
  }

  static Future<bool> _matches(File file, ReleaseAsset asset) async {
    if (!await file.exists() || await file.length() != asset.size) {
      return false;
    }
    final filePath = file.path;
    final digest = await Isolate.run(
      () async =>
          (await sha256.bind(File(filePath).openRead()).first).toString(),
    );
    return digest == asset.sha256;
  }

  /// Hands [file] to the system. Returns false when the user declined; on
  /// Windows it does not return, as the app quits for the setup program.
  Future<bool> install(File file) async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('install', {
              'path': file.path,
            }) ==
            true;
      } on PlatformException catch (error) {
        throw AppUpdateFailure('安装失败：${error.message ?? error.code}');
      }
    }
    if (Platform.isWindows) {
      try {
        // Silent: a progress window only, and the new version starts when
        // it is done. The app quits so its files can be replaced.
        await Process.start(file.path, const [
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
        ], mode: ProcessStartMode.detached);
      } on ProcessException {
        throw const AppUpdateFailure('无法启动安装程序');
      }
      exit(0);
    }
    throw const AppUpdateFailure('此平台不支持应用内更新');
  }
}
