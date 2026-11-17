import 'package:dio/dio.dart';
import '../domain/main_account.dart';
import '../../library/data/cloud_collections.dart';
import '../../library/data/cloud_music.dart';
import '../../library/application/content_snapshots.dart';
import '../../content/data/dynamic_post_repository.dart';
import '../../content/data/dynamic_fanart_repository.dart';

abstract interface class MainAccountApi {
  /// [account] is a username or a verified email address.
  Future<MainSession> login(String account, String password);

  /// Mails a sign-up code to [email]; [register] then creates the account with it verified.
  Future<void> sendRegistrationCode(String email);
  Future<MainSession> register(
    String username,
    String email,
    String code,
    String password,
  );

  /// Sends a code to a new address; replacing a verified one needs [currentPassword].
  Future<void> sendEmailCode(
    String token,
    String email, {
    String? currentPassword,
  });
  Future<String> verifyEmail(String token, String code);
  Future<void> requestPasswordReset(String account);
  Future<void> confirmPasswordReset(
    String account,
    String code,
    String newPassword,
  );
  Future<MainUser> me(String token);
  Future<void> revoke(String token);
  Future<Set<String>> push(String token, List<Map<String, Object?>> ops);
  Future<List<CloudFavorite>> favorites(String token);

  /// Kept songs: changes applied in order, each `add` carrying the song.
  Future<void> pushSongs(String token, List<Map<String, Object?>> ops);
  Future<List<CloudSong>> songs(String token);

  /// Playlists without their songs, then one with them; null once deleted.
  Future<List<CloudPlaylist>> playlists(String token);
  Future<CloudPlaylist?> playlist(String token, String id);

  /// Stores the whole playlist over what was there; the new version comes back.
  Future<int> putPlaylist(
    String token,
    String id,
    String name,
    List<Map<String, Object?>> songs,
  );
  Future<void> deletePlaylist(String token, String id);
}

/// Dedicated first-party transport. Public feeds, feedback and media use their own clients.
class HttpMainAccountApi implements MainAccountApi {
  HttpMainAccountApi(this.dio, this.baseUrl);
  final Dio dio;
  final Uri baseUrl;

  Future<Map<String, dynamic>> _request(
    String path, {
    String? token,
    Map<String, Object?>? body,
    Map<String, Object?>? query,
    String? method,
  }) async {
    try {
      final response = await dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method ?? (body == null ? 'GET' : 'POST'),
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
      if (response.data is! Map<String, dynamic>) {
        throw const MainAccountFailure('账号服务返回的数据不完整');
      }
      return response.data! as Map<String, dynamic>;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401 && token != null) {
        throw const MainAccountFailure('登录已过期，请重新登录', expired: true);
      }
      final data = error.response?.data;
      final status = error.response?.statusCode ?? 500;
      if (data is Map && data['code'] == 'MUSIC_FAVORITES_LIMIT') {
        throw const MainAccountFailure('收藏的歌超过账号上限，请先取消一些');
      }
      if (data is Map && data['code'] == 'MUSIC_PLAYLIST_LIMIT') {
        throw const MainAccountFailure('歌单数量超过账号上限，请先删除一些');
      }
      if (data is Map && data['error'] is String && status < 500) {
        throw MainAccountFailure(
          data['error'] as String,
          missing: status == 404,
        );
      }
      throw const MainAccountFailure('账号服务连接失败，请重试');
    }
  }

  Future<MainSession> _credentials(
    String path,
    Map<String, Object?> data,
  ) async {
    final json = await _request(path, body: {'client_id': 'asasfans', ...data});
    return MainSession(
      json['access_token'] as String,
      MainUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }

  @override
  Future<MainSession> login(String account, String password) => _credentials(
    'auth/native/login',
    {'username': account, 'password': password},
  );
  @override
  Future<void> sendRegistrationCode(String email) async {
    await _request(
      'auth/register/code',
      body: {'client_id': 'asasfans', 'email': email},
    );
  }

  @override
  Future<MainSession> register(
    String username,
    String email,
    String code,
    String password,
  ) => _credentials('auth/native/register', {
    'username': username,
    'email': email,
    'code': code,
    'password': password,
  });
  @override
  Future<void> sendEmailCode(
    String token,
    String email, {
    String? currentPassword,
  }) async {
    await _request(
      'account/email',
      token: token,
      body: {'email': email, 'currentPassword': ?currentPassword},
    );
  }

  @override
  Future<String> verifyEmail(String token, String code) async =>
      (await _request(
            'account/email/verify',
            token: token,
            body: {'code': code},
          ))['email']
          as String;
  @override
  Future<void> requestPasswordReset(String account) async {
    await _request(
      'auth/password-reset/request',
      body: {'client_id': 'asasfans', 'account': account},
    );
  }

  @override
  Future<void> confirmPasswordReset(
    String account,
    String code,
    String newPassword,
  ) async {
    await _request(
      'auth/password-reset/confirm',
      body: {'account': account, 'code': code, 'newPassword': newPassword},
    );
  }

  @override
  Future<MainUser> me(String token) async {
    final json = await _request('auth/me', token: token);
    if (json['user'] == null) {
      throw const MainAccountFailure('登录已过期，请重新登录', expired: true);
    }
    return MainUser.fromJson(json['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> revoke(String token) async {
    await _request('oauth/revoke', token: token, body: {});
  }

  @override
  Future<Set<String>> push(String token, List<Map<String, Object?>> ops) async {
    final json = await _request(
      'favorites/sync',
      token: token,
      body: {'ops': ops},
    );
    return (json['unknown'] as List).cast<String>().toSet();
  }

  @override
  Future<List<CloudFavorite>> favorites(String token) async {
    final result = <CloudFavorite>[];
    String? cursor;
    do {
      final json = await _request(
        'favorites/keys',
        token: token,
        query: {'limit': 100, 'cursor': ?cursor},
      );
      for (final raw in json['items'] as List) {
        final row = raw as Map<String, dynamic>;
        final key = row['key'] as String;
        if (cloudIdentity(key) == null) continue;
        final item = row['item'];
        final snapshot = item == null
            ? null
            : row['target'] == 'dynamic'
            ? ContentSnapshots.dynamic(
                DynamicPostRepository.decodePost(item, baseUrl),
              )
            : ContentSnapshots.fanart(
                DynamicFanartRepository.decodeItem(item, baseUrl),
              );
        if (snapshot != null && cloudKey(snapshot.identity) != key) {
          throw const MainAccountFailure('收藏数据与内容标识不一致');
        }
        result.add(
          CloudFavorite(
            key,
            DateTime.parse(row['addedAt'] as String).millisecondsSinceEpoch,
            snapshot,
          ),
        );
      }
      cursor = json['nextCursor'] as String?;
    } while (cursor != null);
    return result;
  }

  @override
  Future<void> pushSongs(String token, List<Map<String, Object?>> ops) =>
      _request('music/favorites/sync', token: token, body: {'ops': ops});

  @override
  Future<List<CloudSong>> songs(String token) async {
    final result = <CloudSong>[];
    String? cursor;
    do {
      final json = await _request(
        'music/favorites',
        token: token,
        query: {'limit': 200, 'cursor': ?cursor},
      );
      for (final raw in json['items'] as List) {
        final row = raw as Map<String, dynamic>;
        result.add(
          CloudSong(
            cloudTrack(row['song']),
            DateTime.parse(row['addedAt'] as String).millisecondsSinceEpoch,
          ),
        );
      }
      cursor = json['nextCursor'] as String?;
    } while (cursor != null);
    return result;
  }

  static CloudPlaylist _playlist(Map<String, dynamic> json) => CloudPlaylist(
    id: json['id'] as String,
    name: json['name'] as String,
    version: json['version'] as int,
    createdAt: DateTime.parse(
      json['createdAt'] as String,
    ).millisecondsSinceEpoch,
    updatedAt: DateTime.parse(
      json['updatedAt'] as String,
    ).millisecondsSinceEpoch,
    tracks: [for (final song in json['songs'] as List? ?? []) cloudTrack(song)],
  );

  @override
  Future<List<CloudPlaylist>> playlists(String token) async => [
    for (final raw
        in (await _request('music/playlists', token: token))['items'] as List)
      _playlist(raw as Map<String, dynamic>),
  ];

  @override
  Future<CloudPlaylist?> playlist(String token, String id) async {
    try {
      return _playlist(await _request('music/playlists/$id', token: token));
    } on MainAccountFailure catch (failure) {
      if (failure.missing) return null;
      rethrow;
    }
  }

  @override
  Future<int> putPlaylist(
    String token,
    String id,
    String name,
    List<Map<String, Object?>> songs,
  ) async =>
      (await _request(
            'music/playlists/$id',
            token: token,
            method: 'PUT',
            body: {'name': name, 'songs': songs},
          ))['version']
          as int;

  @override
  Future<void> deletePlaylist(String token, String id) =>
      _request('music/playlists/$id', token: token, method: 'DELETE');
}
