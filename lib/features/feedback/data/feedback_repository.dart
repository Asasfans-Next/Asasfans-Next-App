import 'dart:io' show Platform;

import 'package:dio/dio.dart';

import '../../../core/config/app_version.dart';
import '../../../core/network/api_failure.dart';
import '../domain/feedback_report.dart';

/// Sends reports anonymously, each with this build's version and system.
class FeedbackRepository {
  FeedbackRepository(this._dio);
  final Dio _dio;

  Future<void> submit(FeedbackReport report) async {
    final Response<Object?> response;
    try {
      response = await _dio.post<Object?>(
        'feedback',
        data: {
          'targetType': report.targetType,
          'targetId': report.targetId,
          'reason': report.reason,
          'detail': report.detail,
          'kind': ?report.kind,
          'bvid': ?report.bvid,
          'context': {
            'client': 'app',
            'version': appVersion,
            'platform':
                '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
            ...report.context,
          },
        },
      );
    } on DioException catch (error) {
      throw ApiFailure(
        error.response?.statusCode == 429
            ? ApiFailureKind.rateLimited
            : ApiFailureKind.unavailable,
      );
    }
    final body = response.data;
    if (body is! Map || body['id'] is! String) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
  }
}
