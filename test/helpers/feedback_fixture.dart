import 'dart:async';
import 'dart:typed_data';

import 'package:asasfans_next/features/feedback/application/feedback_providers.dart';
import 'package:asasfans_next/features/feedback/data/feedback_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Stands for the site's feedback queue and keeps what it was sent.
class FeedbackServer implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  String body = '{"id":"1"}';

  /// While set, no request is answered before it completes.
  Completer<void>? gate;

  Map<String, dynamic> get sent => requests.last.data as Map<String, dynamic>;
  Map<String, dynamic> get context => sent['context'] as Map<String, dynamic>;

  late final repository = FeedbackRepository(
    Dio(BaseOptions(baseUrl: 'https://example.test/dynamics/api/'))
      ..httpClientAdapter = this,
  );
  late final Override provided = feedbackRepositoryProvider.overrideWithValue(
    repository,
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    await gate?.future;
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
