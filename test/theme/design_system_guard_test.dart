import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Enforced from the end of Wave 1.5: any unallowlisted legacy UI pattern
/// in `lib/features/` fails this test.
const enforceDesignSystemGuard = true;

class GuardRule {
  const GuardRule(this.name, this.pattern);

  final String name;
  final RegExp pattern;
}

class GuardAllowEntry {
  const GuardAllowEntry({
    required this.file,
    required this.pattern,
    required this.reason,
  });

  /// Forward-slash relative path under `lib/features/`.
  final String file;

  /// Exact [GuardRule.name] being exempted in [file].
  final String pattern;

  /// Concrete reason why this file retains the pattern.
  final String reason;
}

/// The 13 forbidden UI patterns across `lib/features/**.dart`.
final guardRules = <GuardRule>[
  GuardRule('SnackBar(', RegExp(r'\bSnackBar\s*\(')),
  GuardRule('AlertDialog(', RegExp(r'\bAlertDialog(?:\.adaptive)?\s*\(')),
  GuardRule('SimpleDialog(', RegExp(r'\bSimpleDialog\s*\(')),
  GuardRule('PopupMenuButton', RegExp(r'\bPopupMenuButton\b')),
  GuardRule('MenuAnchor(', RegExp(r'\bMenuAnchor\s*\(')),
  GuardRule('showModalBottomSheet', RegExp(r'\bshowModalBottomSheet\b')),
  GuardRule('ListTile(', RegExp(r'\bListTile\s*\(')),
  GuardRule('Icons.', RegExp(r'\bIcons\.')),
  GuardRule(
    'package:liquid_glass_widgets',
    RegExp(r'package:liquid_glass_widgets\b'),
  ),
  GuardRule('Curves.', RegExp(r'\bCurves\.')),
  GuardRule(
    'Duration(milliseconds:',
    RegExp(r'\bDuration\s*\([^)]*\bmilliseconds\s*:'),
  ),
  GuardRule(
    'BorderRadius.circular(<number>)',
    RegExp(r'\bBorderRadius\.circular\s*\(\s*(?:\d+|\.\d+)'),
  ),
  GuardRule(
    'fontSize: <number>',
    RegExp(r'\bfontSize\s*:\s*(?:\d+|\.\d+)'),
  ),
];

/// Documented exceptions where non-UI code legitimately uses a guarded token.
const designSystemAllowlist = <GuardAllowEntry>[
  GuardAllowEntry(
    file: 'lib/features/library/data/library_codec.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Decodes persisted media duration milliseconds from JSON snapshots.',
  ),
  GuardAllowEntry(
    file: 'lib/features/library/data/sqlite_library_repository.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Decodes persisted playback position and bookmark columns from SQLite.',
  ),
  GuardAllowEntry(
    file: 'lib/features/music/data/music_catalog_repository.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Parses song duration milliseconds from the studio CSV catalogue.',
  ),
  GuardAllowEntry(
    file: 'lib/features/music/data/asfm_api.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Reads millisecond and second fields of radio API responses.',
  ),
  GuardAllowEntry(
    file: 'lib/features/music/domain/music_track.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Reads LRC time tags into lyric line positions.',
  ),
  GuardAllowEntry(
    file: 'lib/features/music/data/music_queue_store.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Restores saved playback position milliseconds from local JSON.',
  ),
  GuardAllowEntry(
    file: 'lib/features/music/presentation/music_player_surfaces.dart',
    pattern: 'Duration(milliseconds:',
    reason: 'Converts slider millisecond values to media seek positions and progress labels.',
  ),
];

class _Violation {
  const _Violation({
    required this.file,
    required this.line,
    required this.pattern,
    required this.snippet,
  });

  final String file;
  final int line;
  final String pattern;
  final String snippet;
}

/// Replaces comment characters with spaces while preserving newlines and offsets
/// so multiline regexes report exact 1-based line numbers without matching docs.
String _stripCommentsPreservingLines(String source) {
  final buffer = StringBuffer();
  var i = 0;
  final length = source.length;
  String? quote;
  var raw = false;

  while (i < length) {
    final ch = source[i];
    if (quote != null) {
      buffer.write(ch);
      if (!raw && ch == r'\' && i + 1 < length) {
        buffer.write(source[i + 1]);
        i += 2;
        continue;
      }
      if (source.startsWith(quote, i)) {
        if (quote.length == 3) {
          buffer.write(source.substring(i + 1, i + 3));
          i += 3;
        } else {
          i++;
        }
        quote = null;
        raw = false;
        continue;
      }
      i++;
      continue;
    }

    if ((ch == 'r' || ch == 'R') &&
        i + 1 < length &&
        (source[i + 1] == "'" || source[i + 1] == '"')) {
      raw = true;
      buffer.write(ch);
      i++;
      continue;
    }

    if (ch == "'" || ch == '"') {
      if (i + 2 < length && source[i + 1] == ch && source[i + 2] == ch) {
        quote = '$ch$ch$ch';
        buffer.write(quote);
        i += 3;
      } else {
        quote = ch;
        buffer.write(ch);
        i++;
      }
      continue;
    }
    raw = false;

    if (ch == '/' && i + 1 < length && source[i + 1] == '/') {
      while (i < length && source[i] != '\n') {
        buffer.write(' ');
        i++;
      }
      continue;
    }

    if (ch == '/' && i + 1 < length && source[i + 1] == '*') {
      buffer.write('  ');
      i += 2;
      while (i < length && !(source[i] == '*' && i + 1 < length && source[i + 1] == '/')) {
        buffer.write(source[i] == '\n' ? '\n' : ' ');
        i++;
      }
      if (i < length) {
        buffer.write('  ');
        i += 2;
      }
      continue;
    }

    buffer.write(ch);
    i++;
  }
  return buffer.toString();
}

int _lineAt(List<int> lineStarts, int offset) {
  var low = 0;
  var high = lineStarts.length - 1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (lineStarts[mid] <= offset) {
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return high + 1;
}

List<int> _computeLineStarts(String text) {
  final starts = <int>[0];
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
}

void main() {
  test('designSystemAllowlist entries reference valid files, patterns, and reasons', () {
    final ruleNames = {for (final rule in guardRules) rule.name};
    expect(guardRules, hasLength(13));
    for (final entry in designSystemAllowlist) {
      expect(
        entry.file.startsWith('lib/features/'),
        isTrue,
        reason: 'Allowlist file must live under lib/features/: ${entry.file}',
      );
      expect(
        File(entry.file).existsSync(),
        isTrue,
        reason: 'Allowlisted file does not exist: ${entry.file}',
      );
      expect(
        ruleNames.contains(entry.pattern),
        isTrue,
        reason: 'Unknown guard pattern in allowlist: ${entry.pattern}',
      );
      expect(
        entry.reason.trim(),
        isNotEmpty,
        reason: 'Allowlist entry for ${entry.file} must state a reason.',
      );
    }
  });

  test('lib/features design-system guard scan', () {
    final root = Directory('lib/features');
    expect(root.existsSync(), isTrue);

    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    final allowedKeys = {
      for (final entry in designSystemAllowlist) '${entry.file}::${entry.pattern}',
    };

    final countsByPattern = <String, int>{
      for (final rule in guardRules) rule.name: 0,
    };
    final allowlistedByPattern = <String, int>{
      for (final rule in guardRules) rule.name: 0,
    };
    final violations = <_Violation>[];

    for (final file in files) {
      final relPath = file.path.replaceAll(r'\', '/');
      final raw = file.readAsStringSync();
      final stripped = _stripCommentsPreservingLines(raw);
      final lines = raw.split('\n');
      final lineStarts = _computeLineStarts(stripped);

      for (final rule in guardRules) {
        final isAllowlisted = allowedKeys.contains('$relPath::${rule.name}');
        for (final match in rule.pattern.allMatches(stripped)) {
          if (isAllowlisted) {
            allowlistedByPattern[rule.name] =
                allowlistedByPattern[rule.name]! + 1;
            continue;
          }
          countsByPattern[rule.name] = countsByPattern[rule.name]! + 1;
          final lineNumber = _lineAt(lineStarts, match.start);
          final snippet = lineNumber <= lines.length
              ? lines[lineNumber - 1].trim()
              : '';
          violations.add(
            _Violation(
              file: relPath,
              line: lineNumber,
              pattern: rule.name,
              snippet: snippet,
            ),
          );
        }
      }
    }

    final totalViolations = violations.length;
    final totalAllowlisted = allowlistedByPattern.values.fold<int>(
      0,
      (sum, count) => sum + count,
    );

    stdout.writeln(
      'Design-system guard (${enforceDesignSystemGuard ? "ENFORCED" : "STAT-ONLY"}) '
      'across ${files.length} files in lib/features/:',
    );
    for (final rule in guardRules) {
      final count = countsByPattern[rule.name]!;
      final exempted = allowlistedByPattern[rule.name]!;
      final suffix = exempted > 0 ? ' (+$exempted allowlisted)' : '';
      stdout.writeln('  ${rule.name.padRight(34)} $count$suffix');
    }
    stdout.writeln(
      '  ${"TOTAL".padRight(34)} $totalViolations '
      '(+$totalAllowlisted allowlisted)',
    );

    if (enforceDesignSystemGuard && violations.isNotEmpty) {
      final preview = violations
          .take(60)
          .map((v) => '  ${v.file}:${v.line} [${v.pattern}] ${v.snippet}')
          .join('\n');
      final more = violations.length > 60
          ? '\n  ... and ${violations.length - 60} more.'
          : '';
      fail(
        'Found $totalViolations non-allowlisted design-system violations in '
        'lib/features/:\n$preview$more',
      );
    }
  });
}
