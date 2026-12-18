import 'dart:math' as math;

/// The session meter sees the signal after mpv's software volume. Keep the
/// listener's slider out of feedback and hold peaks between meter readings.
class WindowsMusicLevel {
  double _adjustDb = 0;
  double _envelope = 0;

  void reset() {
    _adjustDb = 0;
    _envelope = 0;
  }

  // mpv's software volume has a cubic response. Reserve headroom on Windows
  // where the meter only sees peaks after they have reached the audio mixer.
  double volume(double slider, double preDb) => math
      .pow(
        (slider * math.pow(10, (preDb + _adjustDb) / 20)).clamp(0.0, 1.0),
        1 / 3,
      )
      .toDouble();

  void sample(double peak, double slider, int range) {
    if (slider <= 0 || peak < 0.0056 * slider) return;
    final relative = peak / slider;
    _envelope = math.max(relative, _envelope * .94);
    final error = 20 * math.log(.65 / _envelope) / math.ln10;
    if (error.abs() < .5) return;
    final delta = (error * .35).clamp(-3.0, .12);
    final bound = range.toDouble();
    _adjustDb = (_adjustDb + delta).clamp(-bound, bound);
    _envelope *= math.pow(10, delta / 20);
  }
}
