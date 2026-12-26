import 'package:lexlegis/src/prng.dart';
import 'package:test/test.dart';

const maxSeed = 9223372036854775807;

/// The unsigned value of a 64-bit output, to compare with the TypeScript vectors.
BigInt unsigned(int x) => BigInt.from(x).toUnsigned(64);

List<BigInt> take3(int seed) {
  final r = Rng(seed);
  return [for (var i = 0; i < 3; i++) unsigned(r.next())];
}

class Scripted extends Rng {
  Scripted(this.queue) : super(0);
  final List<int> queue;
  @override
  int next() => queue.removeAt(0);
}

void main() {
  test('Rng: fixed outputs for fixed seeds (splitmix64)', () {
    final b = BigInt.parse;
    expect(take3(0), [
      b('16294208416658607535'),
      b('7960286522194355700'),
      b('487617019471545679'),
    ]);
    expect(take3(1), [
      b('10451216379200822465'),
      b('13757245211066428519'),
      b('17911839290282890590'),
    ]);
    expect(take3(12345), [
      b('2454886589211414944'),
      b('3778200017661327597'),
      b('2205171434679333405'),
    ]);
    expect(take3(maxSeed), [
      b('3055647633038352039'),
      b('17441316833444690247'),
      b('17011665146503905680'),
    ]);
  });

  test('Rng: below maps to fixed values', () {
    final r = Rng(7);
    expect(
      [r.below(10), r.below(10), r.below(1000), r.below(3)],
      [7, 4, 346, 0],
    );
  });

  test('Rng: the same seed gives the same sequence, another seed does not', () {
    final a = Rng(42);
    final b = Rng(42);
    final c = Rng(43);
    final sa = [for (var i = 0; i < 20; i++) a.next()];
    expect([for (var i = 0; i < 20; i++) b.next()], sa);
    expect([for (var i = 0; i < 20; i++) c.next()], isNot(sa));
  });

  test(
      'Rng.below rejects values at or above the largest multiple of n (no modulo bias)',
      () {
    // For n = 3 the limit is 2^64 - 1, so 2^64 - 1 (bits of -1) is rejected and the next value is used.
    expect(Scripted([-1, 5]).below(3), 2);
    // Just under the limit is accepted: 2^64 - 2 is -2 in bits.
    expect(
      Scripted([-2, 5]).below(3),
      (((BigInt.one << 64) - BigInt.two) % BigInt.from(3)).toInt(),
    );
  });

  test('Rng.belowBig: a span of 2^64 accepts every output', () {
    final r = Scripted([-1]);
    expect(r.belowBig(BigInt.one << 64), (BigInt.one << 64) - BigInt.one);
  });

  test('Rng.below: n must be positive', () {
    expect(() => Rng(1).below(0), throwsArgumentError);
    expect(() => Rng(1).below(-3), throwsArgumentError);
  });
}
