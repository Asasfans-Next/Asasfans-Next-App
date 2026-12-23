import 'dart:io';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:asasfans_next/features/content/application/content_providers.dart';
import 'package:asasfans_next/features/music/application/music_browse.dart';
import 'package:flutter_test/flutter_test.dart';

/// Root titles are set in a subset holding only [AppTheme.titleGlyphs]; a
/// literal root title with any other character would fall back mid-word.
void main() {
  test('every root title literal uses only characters in titleGlyphs', () {
    final titles = [
      RegExp(r"RootHeading\(\s*title:\s*'([^']*)'"),
      RegExp(r"AppPageBar\.root\(\s*title:[^,]*?Text\('([^']*)'\)"),
    ];
    final allowed = '${AppTheme.titleGlyphs} '.runes.toSet();
    final found = <String>[];
    final missing = <String>[
      // The channels are titles too.
      for (final label in [
        for (final section in MusicSection.values) section.label,
        for (final channel in ContentChannel.values) channel.label,
      ])
        if (!label.runes.every(allowed.contains)) label,
    ];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final pattern in titles) {
        for (final match in pattern.allMatches(source)) {
          final title = match.group(1)!;
          found.add(title);
          if (!title.runes.every(allowed.contains)) {
            missing.add('${file.path}: $title');
          }
        }
      }
    }
    expect(found, containsAll(['电台', '日历', '我的']));
    expect(
      missing,
      isEmpty,
      reason:
          'Append the characters to AppTheme.titleGlyphs and re-run '
          'tool/fonts/subset_title.py',
    );
  });
}
