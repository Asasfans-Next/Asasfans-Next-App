import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// Solves a Cap proof-of-work challenge (format 1) off the UI isolate.
///
/// Puzzle `i` (1 to [count]) asks for a whole number whose SHA-256 over
/// salt + number, in hex, starts with the target. Salt and target both come
/// from [capPrng] seeded with the challenge [token], so every side derives
/// the same puzzles. Returns one number per puzzle, in order.
Future<List<int>> solveCap(String token, int count, int size, int difficulty) =>
    Isolate.run(
      () => [
        for (var i = 1; i <= count; i++)
          _solve(capPrng('$token$i', size), capPrng('$token${i}d', difficulty)),
      ],
    );

int _solve(String salt, String target) {
  // Compares digest bytes, not hex text: whole bytes, then a last half byte
  // when the target has an odd number of digits.
  final whole = target.length ~/ 2;
  final bytes = [
    for (var i = 0; i < whole; i++)
      int.parse(target.substring(i * 2, i * 2 + 2), radix: 16),
  ];
  final half = target.length.isOdd
      ? int.parse(target[target.length - 1], radix: 16)
      : null;
  for (var n = 0; ; n++) {
    final digest = sha256.convert(utf8.encode('$salt$n')).bytes;
    var i = 0;
    while (i < whole && digest[i] == bytes[i]) {
      i++;
    }
    if (i == whole && (half == null || digest[whole] >> 4 == half)) return n;
  }
}

/// The Cap seed stream: FNV-1a over the seed's UTF-16 code units, then
/// xorshift32, written out as [length] lowercase hex digits. Every step
/// stays in 32 bits, as the protocol's JavaScript does.
String capPrng(String seed, int length) {
  var hash = 2166136261;
  for (final unit in seed.codeUnits) {
    hash = (hash ^ unit) & 0xffffffff;
    hash =
        (hash +
            (hash << 1) +
            (hash << 4) +
            (hash << 7) +
            (hash << 8) +
            (hash << 24)) &
        0xffffffff;
  }
  var state = hash;
  final out = StringBuffer();
  while (out.length < length) {
    state ^= (state << 13) & 0xffffffff;
    state ^= state >> 17;
    state ^= (state << 5) & 0xffffffff;
    out.write(state.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString().substring(0, length);
}
