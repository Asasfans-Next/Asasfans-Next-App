import 'package:asasfans_next/app/providers.dart';
import 'package:asasfans_next/core/platform/external_link_service.dart';
import 'package:asasfans_next/features/operations/presentation/support_page.dart';
import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feedback_fixture.dart';
import '../helpers/library_fixture.dart';

class _Links implements ExternalLinkService {
  final opened = <Uri>[];
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

void main() {
  testWidgets('words about the app are sent from the page and stay when '
      'that fails', (tester) async {
    final server = FeedbackServer();
    final links = _Links();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...offlineLibrary(),
          server.provided,
          externalLinkServiceProvider.overrideWithValue(links),
        ],
        child: const MaterialApp(home: SupportPage()),
      ),
    );
    await tester.pumpAndSettle();
    VoidCallback? send() => tester
        .widget<AppButton>(find.widgetWithText(AppButton, '发送'))
        .onPressed;
    expect(send(), isNull);
    final field = find.widgetWithText(TextField, '遇到的问题或建议');
    await tester.enterText(field, '日历打不开');
    await tester.pump();

    server.status = 500;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('反馈失败，请稍后重试'), findsOneWidget);
    expect(find.text('日历打不开'), findsOneWidget);

    server.status = 200;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(server.requests, hasLength(2));
    expect(server.sent['targetId'], 'app-feedback');
    expect(server.sent['detail'], '日历打不开');
    expect(find.text('日历打不开'), findsNothing);
    expect(send(), isNull);

    // The issue tracker is still a tap away, at the address handed down.
    await tester.tap(find.text('GitHub Issues'));
    await tester.pumpAndSettle();
    expect(links.opened, [Uri.parse('https://example.test/feedback')]);
  });
}
