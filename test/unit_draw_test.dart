import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/draw.dart';
import 'package:lexlegis/src/prng.dart';
import 'package:test/test.dart';

const n = 4000;
const odd = ['é', 'ß', '€', '😀', '\n', '\t', '\x00', ' '];

List<Object?> values(
  Rng rng,
  InputGen g, {
  int count = n,
  List<Object?>? list,
}) =>
    [for (var i = 0; i < count; i++) draw(rng, g, list)];
List<int> ints(Rng rng, int min, int max, {int count = n}) =>
    values(rng, Gen.int(min, max), count: count).cast<int>();
double share(List<int> v, bool Function(int) test) =>
    v.where(test).length / v.length;

void main() {
  group('draw int', () {
    test('stays in range, covers it', () {
      final v = ints(Rng(1), 100, 110);
      expect(v.every((x) => x >= 100 && x <= 110), isTrue);
      expect(v.toSet().length, greaterThanOrEqualTo(9));
    });

    test('favors the special values about 1 in 5', () {
      final wide = ints(Rng(2), 0, 1000);
      expect(
        share(wide, (x) => x == 0 || x == 1000),
        allOf(greaterThan(0.15), lessThan(0.25)),
      );
      final sym = ints(Rng(3), -10, 200);
      for (final s in [-10, 0, 200]) {
        expect(
          share(sym, (x) => x == s),
          allOf(greaterThan(0.04), lessThan(0.1)),
          reason: 'special $s',
        );
      }
    });

    test('zero is special only when the range contains it', () {
      for (final (min, max) in [(5, 10), (-10, -5)]) {
        final v = ints(Rng(4), min, max);
        expect(v.every((x) => x >= min && x <= max), isTrue);
        expect(v, isNot(contains(0)));
      }
      expect(
        share(ints(Rng(5), -1000, 0), (x) => x == 0),
        greaterThan(0.07),
      ); // zero is also a bound
      expect(share(ints(Rng(6), 0, 1000), (x) => x == 0), greaterThan(0.07));
      expect(ints(Rng(7), 5, 5, count: 50).every((x) => x == 5), isTrue);
    });

    test('the full 64-bit range gives both signs and all three specials', () {
      const min = -9223372036854775808;
      const max = 9223372036854775807;
      final v = ints(Rng(11), min, max, count: 500);
      expect(v.any((x) => x < -1000000000000000000), isTrue);
      expect(v.any((x) => x > 1000000000000000000), isTrue);
      expect(v, containsAll([min, 0, max]));
    });

    test('a range next to the limits does not overflow', () {
      final hi = ints(
        Rng(12),
        9223372036854775800,
        9223372036854775807,
        count: 500,
      );
      expect(hi.every((x) => x >= 9223372036854775800), isTrue);
      final lo = ints(
        Rng(13),
        -9223372036854775808,
        -9223372036854775801,
        count: 500,
      );
      expect(lo.every((x) => x <= -9223372036854775801), isTrue);
    });
  });

  test('draw bool: a fixed order for a fixed seed', () {
    final rng = Rng(1);
    final seq = [
      for (var i = 0; i < 12; i++) draw(rng, Gen.bool()) == true ? '1' : '0',
    ].join();
    expect(seq, '110110110010');
  });

  test('draw int and string: fixed values for a fixed seed', () {
    expect(values(Rng(1), Gen.int(-10, 200), count: 8), [
      200,
      0,
      175,
      -10,
      200,
      -4,
      54,
      106,
    ]);
    expect(values(Rng(1), Gen.string(), count: 4), [
      '',
      'gHaßé{ujq\\n\$&?dk\t(YR0s8rdX_#Cz(',
      '%<9#|i[=3F)é€H>aAfP=',
      'MRG #A (:4*"^',
    ]);
  });

  test(
      'draw string: 0 to 32 code points, empty about 1 in 5, printable ASCII with some special characters',
      () {
    final v = values(Rng(9), Gen.string()).cast<String>();
    expect(
      v.where((s) => s.isEmpty).length / n,
      allOf(greaterThan(0.15), lessThan(0.25)),
    );
    var chars = 0, oddCount = 0, longest = 0;
    final seen = <String>{};
    for (final s in v) {
      longest = longest < s.runes.length ? s.runes.length : longest;
      for (final rune in s.runes) {
        chars++;
        final ch = String.fromCharCode(rune);
        if (odd.contains(ch)) {
          oddCount++;
          seen.add(ch);
        } else {
          expect(
            rune,
            inInclusiveRange(32, 126),
            reason: 'unexpected rune $rune',
          );
        }
      }
    }
    expect(longest, 32);
    expect(seen.length, odd.length, reason: 'every special character appears');
    // Printable ASCII includes the space, so a space can also come from the plain range.
    expect(oddCount / chars, allOf(greaterThan(0.06), lessThan(0.15)));
    expect(v.any((s) => s.runes.length == 1), isTrue);
  });

  test(
      'draw string: never holds a lone surrogate, and keeps NUL and a character outside the BMP',
      () {
    final v = values(Rng(13), Gen.string()).cast<String>();
    for (final s in v) {
      final units = s.codeUnits;
      for (var i = 0; i < units.length; i++) {
        final u = units[i];
        if (u >= 0xD800 && u <= 0xDBFF) {
          expect(
            i + 1 < units.length &&
                units[i + 1] >= 0xDC00 &&
                units[i + 1] <= 0xDFFF,
            isTrue,
          );
          i++;
        } else {
          expect(
            u >= 0xDC00 && u <= 0xDFFF,
            isFalse,
            reason: 'lone low surrogate',
          );
        }
      }
    }
    expect(v.any((s) => s.contains('\x00')), isTrue);
    expect(v.any((s) => s.runes.any((r) => r > 0xFFFF)), isTrue);
  });

  group('draw choice', () {
    test('a position inside a fixed list', () {
      final v = values(Rng(10), Gen.choice([1, 2, 3]), count: 300).cast<int>();
      expect(v.every((x) => x >= 0 && x < 3), isTrue);
      expect(v.toSet().length, 3);
    });

    test('a position inside a computed list, which the caller passes in', () {
      final v = values(
        Rng(10),
        Gen.choice(() => <int>[]),
        count: 300,
        list: ['x', 'y'],
      ).cast<int>();
      expect(v.every((x) => x >= 0 && x < 2), isTrue);
      expect(v.toSet().length, 2);
    });

    test('a computed list that is missing or empty is an internal error', () {
      expect(() => draw(Rng(1), Gen.choice(() => <int>[])), throwsStateError);
      expect(
        () => draw(Rng(1), Gen.choice(() => <int>[]), const []),
        throwsStateError,
      );
    });
  });
}
