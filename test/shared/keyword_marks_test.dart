import 'package:asasfans_next/shared/widgets/keyword_marks.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mark = TextStyle(color: Color(0xFF8A3E59));
  List<(String, bool)> parts(TextSpan span) => [
    for (final child in span.children ?? [span])
      ((child as TextSpan).text!, child.style == mark),
  ];

  test('every match is marked, whatever its case', () {
    expect(parts(keywordMarks('Love 晴天 love', ' LOVE ', mark)), [
      ('Love', true),
      (' 晴天 ', false),
      ('love', true),
    ]);
    expect(parts(keywordMarks('小幸运', '幸', mark)), [
      ('小', false),
      ('幸', true),
      ('运', false),
    ]);
  });

  test('no keyword, or none found, leaves the text plain', () {
    expect(parts(keywordMarks('晴天', null, mark)), [('晴天', false)]);
    expect(parts(keywordMarks('晴天', '  ', mark)), [('晴天', false)]);
    expect(parts(keywordMarks('晴天', '雨', mark)), [('晴天', false)]);
  });
}
