final _two64 = BigInt.one << 64;

/// splitmix64 on native VM ints. The 64 bits of an output are one unsigned value, so `next` can be negative.
///
/// It does not use `dart:math` Random, because that algorithm can change between SDK versions.
class Rng {
  Rng(int seed) : _s = seed;

  int _s;

  /// The next 64 bits. Multiplication wraps on the VM.
  int next() {
    _s += 0x9e3779b97f4a7c15;
    var z = _s;
    z = (z ^ (z >>> 30)) * 0xbf58476d1ce4e5b9;
    z = (z ^ (z >>> 27)) * 0x94d049bb133111eb;
    return z ^ (z >>> 31);
  }

  /// Uniform in [0, n), without modulo bias. The unsigned compare uses BigInt, in this method only.
  BigInt belowBig(BigInt n) {
    if (n <= BigInt.zero) throw ArgumentError.value(n, 'n', 'must be positive');
    final limit = _two64 - (_two64 % n);
    for (;;) {
      final x = BigInt.from(next()).toUnsigned(64);
      if (x < limit) return x % n;
    }
  }

  int below(int n) {
    if (n <= 0) throw ArgumentError.value(n, 'n', 'must be positive');
    return belowBig(BigInt.from(n)).toInt();
  }
}
