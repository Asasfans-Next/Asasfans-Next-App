import 'package:asasfans_next/shared/widgets/app_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a choice says it is selected on its own button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AppChoice(
              label: const Text('2024 · 3 首'),
              selected: true,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(TextButton)),
      isSemantics(
        label: '2024 · 3 首',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
  });
}
