import 'package:flutter/painting.dart';

/// [text] with each match of [keyword], ignoring case, in [mark]: a search
/// result shows what it was found by. Left plain when there is no keyword,
/// or when lower case would change the text's length and so its places.
TextSpan keywordMarks(String text, String? keyword, TextStyle mark) {
  final needle = keyword?.trim().toLowerCase() ?? '';
  final lower = text.toLowerCase();
  if (needle.isEmpty || lower.length != text.length) {
    return TextSpan(text: text);
  }
  final spans = <TextSpan>[];
  var at = 0;
  for (
    var found = lower.indexOf(needle);
    found >= 0;
    found = lower.indexOf(needle, at)
  ) {
    if (found > at) spans.add(TextSpan(text: text.substring(at, found)));
    at = found + needle.length;
    spans.add(TextSpan(text: text.substring(found, at), style: mark));
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(children: spans);
}
