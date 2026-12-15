import 'package:asasfans_next/features/account/data/cap_solver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const token = '0f1e2d3c4b5a69788796a5b4c3d2e1f00112233445566778899';

  test('the seed stream matches the protocol reference', () {
    expect(capPrng('${token}1', 32), '321248af1bf530ac01fd25dc0d98189f');
    expect(capPrng('${token}1d', 4), '4df5');
    expect(capPrng('${token}2', 32), 'a10851e9cd91aa13e2a5793afdc1e09b');
    expect(capPrng('${token}2d', 4), 'f3f7');
    expect(capPrng('${token}3', 32), '4427121f6af0848d36422e1d03b74c7d');
    expect(capPrng('${token}3d', 4), '5429');
  });

  test('solves to the first number the reference accepts', () async {
    expect(await solveCap(token, 1, 32, 4), [352373]);
    // An odd target length compares the last half byte.
    expect(await solveCap(token, 2, 32, 3), [2704, 11776]);
  });
}
