import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import 'music_detail_views.dart';

Widget musicLibraryDetail<T>(
  WidgetRef ref,
  String title,
  AutoDisposeFutureProvider<T> provider,
  AppEmpty missing,
  List<Widget> Function(T) slivers,
) {
  final state = ref.watch(provider);
  if (!state.hasError) {
    return musicDetailPage(ref, title, provider, slivers);
  }
  return Scaffold(
    appBar: AppPageBar(title: Text(title)),
    body: state.isLoading
        ? const AppLoading()
        : switch (state.error) {
            ApiFailure(kind: ApiFailureKind.notFound) => missing,
            _ => AppError(
              message: '$title加载失败',
              onRetry: () => ref.invalidate(provider),
            ),
          },
  );
}
