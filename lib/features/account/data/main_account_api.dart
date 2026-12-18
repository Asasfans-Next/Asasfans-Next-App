import 'package:dio/dio.dart';
import '../../music/domain/personal_playlist.dart';
import '../domain/main_account.dart';
import 'cap_solver.dart';
import '../../library/data/cloud_collections.dart';
import '../../library/data/cloud_music.dart';
import '../../library/application/content_snapshots.dart';
import '../../content/data/dynamic_post_repository.dart';
import '../../content/data/dynamic_fanart_repository.dart';

abstract interface class MainAccountApi {
  AccountPlaylists get playlists;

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

  /// The account's radio favorites, newest first.
  Future<List<FmEntry>> fmFavorites(String token);

  /// Applies [ops] in order, 100 at most; a later `add` is kept later.
  Future<void> fmSyncFavorites(String token, List<FmOp> ops);

  /// Recent plays, latest first, and whether new plays are kept.
  Future<({List<FmEntry> items, bool historyEnabled})> fmRecent(String token);

  /// Keeps one play of [id]; false when the account keeps no new plays.
  Future<bool> fmRecord(String token, String id);
  Future<void> fmForget(String token, String id);
  Future<void> fmForgetAll(String token);

  /// Turns keeping new plays on or off; returns what the account now does.
  Future<bool> fmKeepHistory(String token, bool enabled);
}

/// Dedicated first-party transport. Public feeds, feedback and media use their own clients.
class HttpMainAccountApi implements MainAccountApi {
  HttpMainAccountApi(this.dio, this.baseUrl);
  @override
  late final playlists = AccountPlaylists(this);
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
      if (data is Map && data['error'] is String && status < 500) {
        throw MainAccountFailure(
          data['error'] as String,
          missing: status == 404,
        );
      }
      throw MainAccountFailure('账号服务连接失败，请重试', unavailable: status >= 500);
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

  /// A one-time Cap token for a code request: fetches a challenge, solves it
  /// in the background and redeems the answers. Each send needs a new one.
  Future<String> _capToken() async {
    final json = await _request('cap/challenge', body: {});
    if (json case {
      'token': final String token,
      'challenge': {'c': final int c, 's': final int s, 'd': final int d},
    }) {
      final solutions = await solveCap(token, c, s, d);
      final redeemed = await _request(
        'cap/redeem',
        body: {'token': token, 'solutions': solutions},
      );
      if (redeemed['token'] case final String issued) return issued;
    }
    throw const MainAccountFailure('账号服务返回的数据不完整');
  }

  @override
  Future<void> sendRegistrationCode(String email) async {
    final capToken = await _capToken();
    await _request(
      'auth/register/code',
      body: {'client_id': 'asasfans', 'email': email, 'capToken': capToken},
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
    final capToken = await _capToken();
    await _request(
      'auth/password-reset/request',
      body: {'client_id': 'asasfans', 'account': account, 'capToken': capToken},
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

  static List<FmEntry> _entries(Object? items, String time) => [
    for (final raw in items! as List)
      (
        id: (raw as Map<String, dynamic>)['performanceId'] as String,
        at: raw[time] as int,
      ),
  ];

  @override
  Future<List<FmEntry>> fmFavorites(String token) async => _entries(
    (await _request('fm/favorites', token: token))['items'],
    'addedAt',
  );

  @override
  Future<void> fmSyncFavorites(String token, List<FmOp> ops) => _request(
    'fm/favorites/sync',
    token: token,
    body: {
      'ops': [
        for (final op in ops) {'op': op.op, 'performanceId': op.id},
      ],
    },
  );

  @override
  Future<({List<FmEntry> items, bool historyEnabled})> fmRecent(
    String token,
  ) async {
    final json = await _request('fm/recent', token: token);
    return (
      items: _entries(json['items'], 'playedAt'),
      historyEnabled: json['historyEnabled'] as bool,
    );
  }

  @override
  Future<bool> fmRecord(String token, String id) async =>
      (await _request(
            'fm/recent',
            token: token,
            body: {'performanceId': id},
          ))['recorded']
          as bool;

  @override
  Future<void> fmForget(String token, String id) => _request(
    'fm/recent/${Uri.encodeComponent(id)}',
    token: token,
    method: 'DELETE',
  );

  @override
  Future<void> fmForgetAll(String token) =>
      _request('fm/recent', token: token, method: 'DELETE');

  @override
  Future<bool> fmKeepHistory(String token, bool enabled) async =>
      (await _request(
            'fm/preferences',
            token: token,
            body: {'historyEnabled': enabled},
            method: 'PUT',
          ))['historyEnabled']
          as bool;
}

/// Personal playlists use the main account, while performances come from FM.
class AccountPlaylists {
  AccountPlaylists(this._api);
  final HttpMainAccountApi _api;

  Future<List<PlaylistEntry>> list(String token) async {
    final data = await _api._request('fm/playlists', token: token);
    return [
      for (final row in data['items'] as List)
        (
          id: row['id'] as String,
          name: row['name'] as String,
          count: row['count'] as int,
          shared: row['shared'] as bool,
          firstId: row['firstId'] as String?,
        ),
    ];
  }

  Future<PersonalPlaylist> get(String token, String id) async =>
      PersonalPlaylist.fromJson(
        await _api._request('fm/playlists/$id', token: token),
      );

  Future<PersonalPlaylist> save(String token, PersonalPlaylist list) async {
    if (!validPlaylistName(list.name)) {
      throw const MainAccountFailure('请输入 1 至 40 字的歌单名');
    }
    if (list.ids.length > 500) throw const MainAccountFailure('每张歌单最多 500 首');
    return PersonalPlaylist.fromJson(
      await _api._request(
        'fm/playlists/${list.id}',
        token: token,
        method: 'PUT',
        body: {
          'name': list.name.trim(),
          'performanceIds': list.ids,
          'baseRevision': list.revision,
        },
      ),
    );
  }

  Future<void> delete(String token, PersonalPlaylist list) async {
    await _api._request(
      'fm/playlists/${list.id}',
      token: token,
      method: 'DELETE',
      query: {'revision': list.revision},
    );
  }

  Future<String?> share(
    String token,
    String id, {
    bool reset = false,
    bool enable = true,
  }) async =>
      (await _api._request(
            'fm/playlists/$id/share',
            token: token,
            method: enable ? 'POST' : 'DELETE',
            query: reset ? {'reset': 1} : null,
          ))['token']
          as String?;

  Future<PersonalPlaylist> resolve(String key) async =>
      PersonalPlaylist.fromJson(
        await _api._request('fm/shares/resolve', body: {'token': key}),
      );

  Future<PersonalPlaylist> copy(
    String token,
    String key,
    PersonalPlaylist preview,
    String id,
  ) async => PersonalPlaylist.fromJson(
    await _api._request(
      'fm/shares/copy',
      token: token,
      body: {
        'token': key,
        'revision': preview.revision,
        'id': id,
        'name': preview.name,
      },
    ),
  );
}
