import 'dart:io';

import 'package:asasfans_next/app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

final _rootHeadingCall = RegExp(r'\bRootHeading\s*\(');
final _rootBarCall = RegExp(r'\bAppPageBar\.root\s*\(');
final _titleArgPattern = RegExp(r'^title\s*:(.*)$', dotAll: true);
final _textWithLiteral = RegExp(
  r'''\b(?:const\s+)?Text\s*\(\s*(?:'([^'\\$]*)'|"([^"\\$]*)")''',
);

/// Strips line and block comments while preserving string literals and newlines
/// so line numbers remain exact.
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
      while (i < length &&
          !(source[i] == '*' && i + 1 < length && source[i + 1] == '/')) {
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

List<int> _computeLineStarts(String text) {
  final starts = <int>[0];
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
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

/// Returns the argument list inside the balanced parentheses starting at
/// [openParenIndex], or null if it looks like a constructor parameter list.
String? _extractCallArgs(String source, int openParenIndex) {
  var depth = 0;
  String? quote;
  var raw = false;

  for (var i = openParenIndex + 1; i < source.length; i++) {
    final ch = source[i];
    if (quote != null) {
      if (!raw && ch == r'\' && i + 1 < source.length) {
        i++;
        continue;
      }
      if (source.startsWith(quote, i)) {
        if (quote.length == 3) i += 2;
        quote = null;
        raw = false;
      }
      continue;
    }
    if ((ch == 'r' || ch == 'R') &&
        i + 1 < source.length &&
        (source[i + 1] == "'" || source[i + 1] == '"')) {
      raw = true;
      continue;
    }
    if (ch == "'" || ch == '"') {
      if (i + 2 < source.length && source[i + 1] == ch && source[i + 2] == ch) {
        quote = '$ch$ch$ch';
        i += 2;
      } else {
        quote = ch;
      }
      continue;
    }
    raw = false;

    if (ch == '(' || ch == '[' || ch == '{') {
      depth++;
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (depth == 0 && ch == ')') {
        final body = source.substring(openParenIndex + 1, i);
        // Skip constructor parameter declarations such as `const RootHeading({`.
        if (body.trimLeft().startsWith('{')) return null;
        return body;
      }
      if (depth > 0) depth--;
    }
  }
  return null;
}

/// Extracts the top-level `title:` argument expression from a call's [args].
String? _extractTitleArgument(String args) {
  var depth = 0;
  var start = 0;
  String? quote;
  var raw = false;

  for (var i = 0; i <= args.length; i++) {
    final atEnd = i == args.length;
    final ch = atEnd ? ',' : args[i];
    if (!atEnd && quote != null) {
      if (!raw && ch == r'\' && i + 1 < args.length) {
        i++;
        continue;
      }
      if (args.startsWith(quote, i)) {
        if (quote.length == 3) i += 2;
        quote = null;
        raw = false;
      }
      continue;
    }
    if (!atEnd &&
        (ch == 'r' || ch == 'R') &&
        i + 1 < args.length &&
        (args[i + 1] == "'" || args[i + 1] == '"')) {
      raw = true;
      continue;
    }
    if (!atEnd && (ch == "'" || ch == '"')) {
      if (i + 2 < args.length && args[i + 1] == ch && args[i + 2] == ch) {
        quote = '$ch$ch$ch';
        i += 2;
      } else {
        quote = ch;
      }
      continue;
    }
    raw = false;

    if (!atEnd && (ch == '(' || ch == '[' || ch == '{')) {
      depth++;
    } else if (!atEnd && (ch == ')' || ch == ']' || ch == '}')) {
      if (depth > 0) depth--;
    } else if ((atEnd || ch == ',') && depth == 0) {
      final segment = args.substring(start, i).trim();
      final match = _titleArgPattern.firstMatch(segment);
      if (match != null) {
        return match.group(1)!.trim();
      }
      start = i + 1;
    }
  }
  return null;
}

/// Extracts top-level plain string literals (outside nested calls) from [expr].
List<String> _topLevelStringLiterals(String expr) {
  final results = <String>[];
  var depth = 0;
  var i = 0;
  while (i < expr.length) {
    final ch = expr[i];
    if (ch == '(' || ch == '[' || ch == '{') {
      depth++;
      i++;
      continue;
    }
    if (ch == ')' || ch == ']' || ch == '}') {
      if (depth > 0) depth--;
      i++;
      continue;
    }
    final isRaw =
        (ch == 'r' || ch == 'R') &&
        i + 1 < expr.length &&
        (expr[i + 1] == "'" || expr[i + 1] == '"');
    if (isRaw || ch == "'" || ch == '"') {
      final quoteStart = isRaw ? i + 1 : i;
      final q = expr[quoteStart];
      final triple =
          quoteStart + 2 < expr.length &&
          expr[quoteStart + 1] == q &&
          expr[quoteStart + 2] == q;
      final delim = triple ? '$q$q$q' : q;
      var j = quoteStart + delim.length;
      var hasEscapeOrInterp = false;
      while (j < expr.length) {
        if (!isRaw && expr[j] == r'\' && j + 1 < expr.length) {
          hasEscapeOrInterp = true;
          j += 2;
          continue;
        }
        if (!isRaw && expr[j] == r'$') {
          hasEscapeOrInterp = true;
        }
        if (expr.startsWith(delim, j)) {
          if (depth == 0 && !triple && !hasEscapeOrInterp) {
            results.add(expr.substring(quoteStart + delim.length, j));
          }
          j += delim.length;
          break;
        }
        j++;
      }
      i = j;
      continue;
    }
    i++;
  }
  return results;
}

void main() {
  test(
    'every root title literal uses only characters in AppTheme.titleGlyphs',
    () {
      final libRoot = Directory('lib');
      expect(libRoot.existsSync(), isTrue);

      final files =
          libRoot
              .listSync(recursive: true)
              .whereType<File>()
              .where((file) => file.path.endsWith('.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));

      final allowed = AppTheme.titleGlyphs.runes.toSet();
      final found =
          <({String file, int line, String widget, String literal})>[];
      final violations = <String>[];

      for (final file in files) {
        final relPath = file.path.replaceAll(r'\', '/');
        final stripped = _stripCommentsPreservingLines(file.readAsStringSync());
        final lineStarts = _computeLineStarts(stripped);

        void checkCalls(
          RegExp pattern,
          String widgetName,
          Iterable<String> Function(String titleExpr) extractLiterals,
        ) {
          for (final match in pattern.allMatches(stripped)) {
            final args = _extractCallArgs(stripped, match.end - 1);
            if (args == null) continue;
            final titleExpr = _extractTitleArgument(args);
            if (titleExpr == null) continue;
            final line = _lineAt(lineStarts, match.start);
            for (final literal in extractLiterals(titleExpr)) {
              found.add((
                file: relPath,
                line: line,
                widget: widgetName,
                literal: literal,
              ));
              final missing = [
                for (final rune in literal.runes)
                  if (rune != 0x20 && !allowed.contains(rune))
                    String.fromCharCode(rune),
              ];
              if (missing.isNotEmpty) {
                violations.add(
                  '  $relPath:$line [$widgetName] "$literal" missing: '
                  '${missing.toSet().join()}',
                );
              }
            }
          }
        }

        checkCalls(_rootHeadingCall, 'RootHeading', _topLevelStringLiterals);
        checkCalls(
          _rootBarCall,
          'AppPageBar.root',
          (expr) => [
            for (final m in _textWithLiteral.allMatches(expr))
              m.group(1) ?? m.group(2)!,
          ],
        );
      }

      expect(
        found,
        isNotEmpty,
        reason: 'Expected to find root title literals in lib/.',
      );
      if (violations.isNotEmpty) {
        fail(
          'Root title literals contain characters absent from '
          'AppTheme.titleGlyphs (append them and re-run '
          'tool/fonts/subset_title.py):\n${violations.join('\n')}',
        );
      }
    },
  );
}
