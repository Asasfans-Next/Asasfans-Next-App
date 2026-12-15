import 'package:asasfans_next/features/music/domain/listen_tally.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

/// Plays [id] from [from] to [to] ms in 250 ms steps; the positions at which
/// the round counted.
List<int> _play(ListenTally tally, String id, int from, int to) => [
  for (var at = from; at <= to; at += 250)
    if (tally.progress(id, _ms(at))) at,
];

void main() {
  test('a round counts once at 10 seconds of playing', () {
    final tally = ListenTally();
    expect(_play(tally, 'a', 0, 9750), isEmpty);
    expect(_play(tally, 'a', 10000, 60000), [10000]);
  });

  test('a pause or a stall adds nothing; playing on carries the round', () {
    final tally = ListenTally();
    _play(tally, 'a', 0, 4000);
    expect(tally.pause('a', _ms(4125)), isFalse);
    for (var i = 0; i < 20; i++) {
      expect(tally.progress('a', _ms(4125)), isFalse);
    }
    expect(_play(tally, 'a', 4375, 9875), isEmpty);
    expect(tally.progress('a', _ms(10125)), isTrue);
  });

  test('a seek skips what it jumps over, either way', () {
    final tally = ListenTally();
    _play(tally, 'a', 0, 5000);
    tally.jump();
    expect(_play(tally, 'a', 120000, 124750), isEmpty);
    tally.jump();
    expect(tally.progress('a', _ms(30000)), isFalse);
    expect(tally.progress('a', _ms(2000)), isFalse);
    expect(tally.progress('a', _ms(2250)), isTrue);
  });

  test('another song starts over; playing to the end starts a new round', () {
    final tally = ListenTally();
    _play(tally, 'a', 0, 9000);
    tally.reset();
    expect(_play(tally, 'a', 0, 9750), isEmpty);
    expect(_play(tally, 'a', 10000, 30000), [10000]);
    expect(tally.finish('a', _ms(30000), _ms(30000)), isFalse);
    tally.jump();
    expect(_play(tally, 'a', 0, 10000), [10000]);
  });

  test('a song under 10 seconds counts when it plays to its end', () {
    final tally = ListenTally();
    _play(tally, 'a', 0, 5750);
    expect(tally.finish('a', _ms(6000), _ms(6000)), isTrue);
    tally.jump();
    tally.progress('a', _ms(0));
    tally.jump();
    expect(tally.finish('a', _ms(6000), _ms(6000)), isFalse);
  });
}
