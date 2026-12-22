import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/config/app_version.dart';
import '../../../core/network/api_failure.dart';
import '../data/feedback_repository.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: ref.watch(appEnvironmentProvider).dynamicApiBaseUrl.toString(),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      headers: {'Accept': 'application/json', 'User-Agent': appUserAgent},
      followRedirects: false,
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return FeedbackRepository(dio);
});

String feedbackFailure(ApiFailure failure) =>
    failure.kind == ApiFailureKind.rateLimited ? '反馈太频繁，请稍后再试' : '反馈失败，请稍后重试';
