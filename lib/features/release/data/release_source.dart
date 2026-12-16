import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/public_api_client.dart';
import '../domain/app_release.dart';

/// The app's releases. dynamic_asoul's `app/release` serves a cached copy
/// of the GitHub list, reachable where api.github.com is not and without
/// GitHub's anonymous quota; GitHub itself is asked only when that fails.
class ReleaseSource {
  ReleaseSource(this._api, this._github);
  final PublicApiClient _api;
  final Dio _github;

  static final githubUrl = Uri.parse(
    'https://api.github.com/repos/Asasfans-Next/Asasfans-Next-App/releases?per_page=20',
  );

  Future<List<AppRelease>> releases() async {
    try {
      return decodeFeed(await _api.get('app/release'));
    } on ApiFailure {
      return _fromGithub();
    }
  }

  Future<List<AppRelease>> _fromGithub() async {
    try {
      final response = await _github.getUri<Object?>(githubUrl);
      return decodeGithub(response.data);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      throw ApiFailure(switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => ApiFailureKind.timeout,
        // GitHub answers an exhausted anonymous quota with 403.
        _ when status == 403 || status == 429 => ApiFailureKind.rateLimited,
        _ when status != null && status >= 500 => ApiFailureKind.unavailable,
        _ when status == null => ApiFailureKind.offline,
        _ => ApiFailureKind.invalidResponse,
      });
    }
  }

  /// dynamic_asoul's list, already without drafts and non-version tags.
  static List<AppRelease> decodeFeed(Map<String, dynamic> body) {
    final releases = body['releases'];
    if (releases is! List) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    return [
      for (final entry in releases)
        if (entry is Map)
          ?_release(
            version: entry['version'],
            title: entry['title'],
            page: entry['page'],
            notes: entry['notes'],
            preRelease: entry['prerelease'],
            published: entry['publishedAt'],
            assets: [
              for (final asset in _list(entry['assets']))
                ?_asset(
                  name: asset['name'],
                  size: asset['size'],
                  sha256: asset['sha256'],
                  sources: [asset['cdn'], asset['github']],
                ),
            ],
          ),
    ];
  }

  /// GitHub's list: drafts and tags that are not versions are left out.
  static List<AppRelease> decodeGithub(Object? data) {
    if (data is! List) throw const ApiFailure(ApiFailureKind.invalidResponse);
    return [
      for (final entry in data)
        if (entry is Map && entry['draft'] != true)
          ?_release(
            version: entry['tag_name'],
            title: entry['name'],
            page: entry['html_url'],
            notes: entry['body'],
            preRelease: entry['prerelease'],
            published: entry['published_at'],
            assets: [
              for (final asset in _list(entry['assets']))
                ?_asset(
                  name: asset['name'],
                  size: asset['size'],
                  sha256: switch (asset['digest']) {
                    final String digest when digest.startsWith('sha256:') =>
                      digest.substring(7),
                    _ => null,
                  },
                  sources: [asset['browser_download_url']],
                ),
            ],
          ),
    ];
  }

  static Iterable<Map<Object?, Object?>> _list(Object? value) =>
      value is List ? value.whereType<Map<Object?, Object?>>() : const [];

  static final _hex = RegExp(r'^[0-9a-f]{64}$');

  static ReleaseAsset? _asset({
    required Object? name,
    required Object? size,
    required Object? sha256,
    required List<Object?> sources,
  }) {
    final hash = sha256 is String ? sha256.toLowerCase() : null;
    final uris = [
      for (final source in sources)
        if (source is String)
          if (Uri.tryParse(source) case final uri? when uri.scheme == 'https')
            uri,
    ];
    if (name is! String ||
        name.endsWith('.sha256') ||
        size is! int ||
        hash == null ||
        !_hex.hasMatch(hash) ||
        uris.isEmpty) {
      return null;
    }
    return ReleaseAsset(name: name, size: size, sha256: hash, sources: uris);
  }

  static AppRelease? _release({
    required Object? version,
    required Object? title,
    required Object? page,
    required Object? notes,
    required Object? preRelease,
    required Object? published,
    List<ReleaseAsset> assets = const [],
  }) {
    final parsed = version is String ? AppVersion.tryParse(version) : null;
    final uri = page is String ? Uri.tryParse(page) : null;
    if (parsed == null || uri == null || uri.scheme != 'https') return null;
    return AppRelease(
      version: parsed,
      title: title is String && title.trim().isNotEmpty
          ? title.trim()
          : 'v${parsed.label}',
      page: uri,
      notes: notes is String ? notes.replaceAll('\r\n', '\n').trim() : '',
      preRelease: preRelease == true || parsed.isPreRelease,
      publishedAt: published is String ? DateTime.tryParse(published) : null,
      assets: assets,
    );
  }
}
