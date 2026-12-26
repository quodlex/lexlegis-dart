import 'package:lexlegis/src/draw.dart';
import 'package:lexlegis/src/gen.dart';
import 'package:lexlegis/src/shrink.dart';
import 'package:lexlegis/src/types.dart';
import 'package:test/test.dart';

// The shrinker with a hand-written fake run function.

const _minInt = -9223372036854775808;
const _maxInt = 9223372036854775807;

Arg int_(int v, [int min = 0, int max = 1000]) => Arg(IntSpec(min, max), v);
Arg bool_(bool v) => Arg(const BoolSpec(), v);
Arg str(String v) => Arg(const StringSpec(), v);
Arg choice(int v) => Arg(const ChoiceSpec.fixed([]), v);
Recorded step(List<Arg> args) => Recorded(0, args);

final check = Failure(Reason.check, 'bad');

typedef Fails = bool Function(List<Recorded> taken);
typedef Ran = List<Recorded> Function(List<Recorded> steps);

class Fake {
  Fake(this.fails, [this.ran]);
  final Fails fails;
  final Ran? ran;
  final calls = <List<Recorded>>[];

  Future<Outcome> run(List<Recorded> steps) async {
    calls.add(steps);
    final taken = (ran ?? (s) => s)(steps);
    final o = Outcome()..taken.addAll(taken);
    if (fails(taken)) o.failure = Failure(Reason.check, 'bad ${taken.length}');
    return o;
  }
}

Outcome failed(List<Recorded> input) => Outcome()
  ..taken.addAll(input)
  ..failure = check;

class Result {
  Result(this.shrunk, this.calls);
  final Shrunk shrunk;
  final List<List<Recorded>> calls;
  List<List<Object?>> get values => [
        for (final s in shrunk.best.taken) [for (final a in s.args) a.v],
      ];
}

Future<Result> shrinkAll(List<Recorded> input, Fails fails, [Ran? ran]) async {
  final f = Fake(fails, ran);
  return Result(await shrink(f.run, input, failed(input)), f.calls);
}

List<List<List<Object?>>> vals(List<List<Recorded>> calls) => [
      for (final c in calls)
        [
          for (final s in c) [for (final a in s.args) a.v],
        ],
    ];

Object? first(Result r, int i) => vals(r.calls)[i][0][0];

void main() {
  test('same: the reason, and the error type only for errors', () {
    Failure err(String t) => Failure(Reason.error, 'm', t);
    expect(sameFailure(null, check), isFalse);
    expect(sameFailure(Failure(Reason.check, 'other message'), check), isTrue);
    expect(sameFailure(err('StateError'), check), isFalse);
    expect(sameFailure(check, err('StateError')), isFalse);
    expect(sameFailure(err('RangeError'), err('RangeError')), isTrue);
    expect(sameFailure(err('TypeError'), err('RangeError')), isFalse);
    expect(
      sameFailure(
        Failure(Reason.check, 'm', 'X'),
        Failure(Reason.check, 'm', 'Y'),
      ),
      isTrue,
    );
    expect(
      sameFailure(Failure(Reason.vacuous, 'a'), Failure(Reason.vacuous, 'b')),
      isTrue,
    );
  });

  test('target is zero, or the bound nearest to zero', () {
    expect(target(const IntSpec(-5, 5)), 0);
    expect(target(const IntSpec(3, 9)), 3);
    expect(target(const IntSpec(-9, -3)), -3);
    expect(target(const IntSpec(_minInt, _maxInt)), 0);
  });

  test('distance and measure use BigInt, so large sums keep every digit', () {
    BigInt d(Arg a) => distance(a);
    expect(d(int_(7)), BigInt.from(7));
    expect(d(int_(5, 3, 9)), BigInt.from(2));
    expect(d(int_(-4, -10, 10)), BigInt.from(4));
    expect(d(int_(-7, -10, -5)), BigInt.from(2));
    expect(d(str('a😀b')), BigInt.from(3));
    expect(
      [d(bool_(true)), d(bool_(false)), d(choice(4))],
      [BigInt.one, BigInt.zero, BigInt.from(4)],
    );
    expect(d(int_(_minInt, _minInt, _maxInt)), BigInt.one << 63);
    final big = int_(_maxInt, 0, _maxInt);
    expect(
      measure([
        step([big]),
        step([big, big]),
      ]),
      BigInt.from(_maxInt) * BigInt.from(3),
    );
    expect(measure([]), BigInt.zero);
  });

  test(
      'block removal: sizes n, n/2 ... 1 from index 0, moving by k after a rejection',
      () async {
    final input = [for (var a = 0; a < 5; a++) Recorded(a, const [])];
    final r = await shrinkAll(input, (t) => t.length == 5);
    final removed = [
      for (final c in r.calls)
        [
          for (final s in input)
            if (!c.contains(s)) s.a,
        ],
    ];
    // Removing [4] at size 1 is the same candidate as at size 2, so it does not run again.
    expect(removed, [
      [0, 1, 2, 3, 4],
      [0, 1],
      [2, 3],
      [4],
      [0],
      [1],
      [2],
      [3],
    ]);
    expect(r.shrunk.best.taken.length, 5);
  });

  test(
    'block removal: an accepted removal tries the same index again',
    () async {
      final input = [for (var a = 0; a < 6; a++) Recorded(a, const [])];
      final r = await shrinkAll(input, (t) => t.any((s) => s.a == 3));
      expect(r.shrunk.best.taken.map((s) => s.a), [3]);
      final kept = r.calls.map((c) => c.map((s) => s.a).join()).toList();
      expect(kept, ['', '345', '45', '35', '3']);
    },
  );

  test(
    'value pass: 700 tries 0, 350, 175, 87, 43, 21, 10, 5, 7, 8, 9',
    () async {
      final r = await shrinkAll([
        step([int_(700)]),
      ], (t) => t.length == 1 && (t[0].args[0].v! as int) >= 10);
      expect(
        [for (var i = 1; i < r.calls.length; i++) first(r, i)],
        [0, 350, 175, 87, 43, 21, 10, 5, 7, 8, 9],
      );
      expect(r.values, [
        [10],
      ]);
    },
  );

  test('value pass: an int stays on its side of the target', () async {
    Fails fails(bool Function(int) bad) =>
        (t) => t.length == 1 && bad(t[0].args[0].v! as int);
    Future<List<List<Object?>>> go(int v, int min, int max, Fails f) async =>
        (await shrinkAll([
          step([int_(v, min, max)]),
        ], f))
            .values;
    expect(await go(-700, -1000, -5, fails((n) => n <= -10)), [
      [-10],
    ]);
    final both = fails((n) => n >= 5 || n <= -5);
    expect(await go(-73, -100, 100, both), [
      [-5],
    ]);
    expect(await go(60, -100, 100, both), [
      [5],
    ]);
    expect(await go(20, 10, 20, fails((n) => n >= 13)), [
      [13],
    ]);
  });

  test(
    'value pass: false, the empty string and position 0, then blocks',
    () async {
      final all = await shrinkAll([
        step([bool_(true), str('abc'), choice(3)]),
      ], (t) => t.length == 1);
      expect(all.values, [
        [false, '', 0],
      ]);
      final smile = await shrinkAll([
        step([str('ab😀cd😀e')]),
      ], (t) => t.length == 1 && (t[0].args[0].v! as String).contains('😀'));
      expect(smile.values, [
        ['😀'],
      ]);
      for (final c in vals(smile.calls)) {
        if (c.isEmpty) continue;
        final s = c[0][0]! as String;
        // No lone surrogate: the runes round trip.
        expect(String.fromCharCodes(s.runes), s);
        expect(
          s.codeUnits.where((u) => u >= 0xD800 && u < 0xE000).length.isEven,
          isTrue,
        );
      }
      final order = await shrinkAll([
        step([str('abcd')]),
      ], (t) => t.length == 1 && (t[0].args[0].v! as String).contains('d'));
      expect(
        [for (var i = 1; i < order.calls.length; i++) first(order, i)],
        ['', 'cd', 'd'],
      );
      final choices = await shrinkAll([
        step([choice(9)]),
      ], (t) => t.length == 1 && (t[0].args[0].v! as int) >= 4);
      expect(choices.values, [
        [4],
      ]);
    },
  );

  test(
    'value pass: one value at a time, steps first to last, inputs in order',
    () async {
      final r = await shrinkAll([
        step([bool_(true), bool_(true)]),
        step([bool_(true)]),
      ], (t) => t.length == 2);
      expect(vals(r.calls).sublist(3, 6), [
        [
          [false, true],
          [true],
        ],
        [
          [false, false],
          [true],
        ],
        [
          [false, false],
          [false],
        ],
      ]);
    },
  );

  test(
    'value pass: after fewer steps it starts again at the same place',
    () async {
      // Step 2 runs only while the value of step 1 is 3 or more.
      // Nothing runs without both steps in the list. The law fails while the value of step 1 is 1 or more.
      List<Recorded> ran(List<Recorded> steps) => steps.length < 2
          ? []
          : [
              for (var i = 0; i < steps.length; i++)
                if (i == 0 || (steps[0].args[0].v! as int) >= 3) steps[i],
            ];
      final r = await shrinkAll(
        [
          step([int_(9)]),
          step([int_(7)]),
        ],
        (t) => t.isNotEmpty && (t[0].args[0].v! as int) >= 1,
        ran,
      );
      expect(vals(r.calls).sublist(3, 7), [
        [
          [0],
          [7],
        ],
        [
          [4],
          [7],
        ],
        [
          [2],
          [7],
        ],
        [
          [0],
        ],
      ]);
      expect(r.values, [
        [2],
      ]);
    },
  );

  test(
    'pair pass: lowers two ints together, skipping opposite sides',
    () async {
      bool diff5(List<Recorded> t) =>
          t.length == 2 &&
          (t[0].args[0].v! as int) - (t[1].args[0].v! as int) == 5;
      expect(
        (await shrinkAll([
          step([int_(37)]),
          step([int_(32)]),
        ], diff5))
            .values,
        [
          [5],
          [0],
        ],
      );
      final opposite = await shrinkAll([
        step([int_(3, -10, 10)]),
        step([int_(-2, -10, 10)]),
      ], (t) => t.length == 2 && t[0].args[0].v != 0 && t[1].args[0].v != 0);
      expect(opposite.values, [
        [1],
        [-1],
      ]);
      expect(
        vals(opposite.calls)
            .any((c) => c.length == 2 && c[0][0] == 0 && c[1][0] == 0),
        isFalse,
      );
      // Pair order (1,2), (1,3), (2,3), and d halves after a rejection.
      final three = await shrinkAll(
        [
          step([int_(4), int_(4), int_(4)]),
        ],
        (t) =>
            t.length == 1 &&
            t[0].args.map((a) => a.v).toSet().length == 1 &&
            t[0].args[0].v != 0,
      );
      final pairs = [
        for (final c in vals(three.calls))
          if (c.length == 1 && c[0].where((x) => x != 4).length == 2) c[0],
      ];
      expect(pairs.sublist(0, 4), [
        [0, 0, 4],
        [2, 2, 4],
        [3, 3, 4],
        [0, 4, 0],
      ]);
    },
  );

  test('identical candidates do not run again and do not count', () async {
    final r = await shrinkAll([
      Recorded(0, const []),
      Recorded(0, const []),
    ], (t) => t.length == 2);
    expect(r.calls.map((c) => c.length), [0, 1]);
  });

  test('at most 1000 candidates, then the best so far', () async {
    final input = [
      for (var i = 0; i < 1500; i++) step([int_(i + 1)]),
    ];
    final r = await shrinkAll(input, (t) => t.length == 1500);
    expect(r.calls.length, shrinkLimit);
    expect(r.shrunk.best.taken, orderedEquals(input));
    expect(r.shrunk.stop, isNull);
  });

  test(
    'a candidate that throws stops shrinking and keeps the best so far',
    () async {
      final boom = StateError('hook');
      var n = 0;
      Future<Outcome> run(List<Recorded> steps) async {
        if (++n == 3) throw boom;
        final o = Outcome()..taken.addAll(steps);
        if (steps.length >= 2) o.failure = check;
        return o;
      }

      final input = [for (var a = 0; a < 4; a++) Recorded(a, const [])];
      final r = await shrink(run, input, failed(input));
      expect(r.stop, same(boom));
      expect(r.best.taken.map((s) => s.a), [2, 3]);
      expect(n, 3);
    },
  );

  test('the full 64-bit range: every tried value is in the range', () async {
    final r = await shrinkAll([
      step([int_(_minInt, _minInt, _maxInt)]),
      step([int_(_maxInt, _minInt, _maxInt)]),
    ], (t) => t.length == 2 && (t[1].args[0].v! as int) > 12345);
    expect(r.values, [
      [0],
      [12346],
    ]);
  });

  test('zero steps: no candidate runs', () async {
    final r = await shrinkAll([], (_) => true);
    expect(r.calls, isEmpty);
  });
}
