import 'dart:convert';
import 'dart:math';

import 'draw.dart';
import 'gen.dart';
import 'types.dart';

// The shrinking passes. Their details fix what a seed gives, so a change needs a release note.
// The shrinker does no input or output: it gets a run function.

/// At most this many candidate runs after the repeat.
const shrinkLimit = 1000;

/// Runs recorded steps, as a repeat or a candidate. It throws on a hook failure or a configuration error.
typedef Run = Future<Outcome> Function(List<Recorded> steps);

class Shrunk {
  Shrunk(this.best, [this.stop]);

  /// The last accepted candidate, or the repeat if none was accepted. It has a failure.
  final Outcome best;

  /// What a candidate threw. No further candidate ran.
  final Object? stop;
}

/// The same failure: the same reason and, for `error`, the same error type. Messages can differ.
bool sameFailure(Failure? f, Failure t) =>
    f != null &&
    f.reason == t.reason &&
    (t.reason != Reason.error || f.errType == t.errType);

/// How far a value is from its shrink target.
BigInt distance(Arg a) => switch (a.spec) {
      IntSpec s => (BigInt.from(a.v! as int) - BigInt.from(target(s))).abs(),
      BoolSpec() => a.v == true ? BigInt.one : BigInt.zero,
      StringSpec() => BigInt.from((a.v! as String).runes.length),
      ChoiceSpec() => BigInt.from(a.v! as int),
    };

/// The sum of the distances of all values. A BigInt, because a sum of 64-bit ints can pass 2^64.
BigInt measure(List<Recorded> steps) => [
      for (final s in steps)
        for (final a in s.args) distance(a),
    ].fold(BigInt.zero, (m, d) => m + d);

String _key(List<Recorded> steps) => jsonEncode([
      for (final s in steps) [s.a, for (final a in s.args) a.v],
    ]);

class _LimitReached implements Exception {}

/// Shrinks the steps of a failure that repeated. `input` is the list of steps that the repeat ran from, and
/// `repeat` its result. A candidate is accepted only if it gives the same failure and is smaller.
Future<Shrunk> shrink(Run run, List<Recorded> input, Outcome repeat) async {
  final want = repeat.failure!;
  final seen = {_key(input)};
  var left = shrinkLimit;
  var best = repeat;

  // Runs one candidate. An identical candidate does not run again, is not counted and is rejected.
  Future<bool> attempt(List<Recorded> cand) async {
    final k = _key(cand);
    if (seen.contains(k)) return false;
    if (left == 0) throw _LimitReached();
    seen.add(k);
    left--;
    final o = await run(cand);
    if (!sameFailure(o.failure, want)) return false;
    final smaller = o.taken.length < best.taken.length ||
        (o.taken.length == best.taken.length &&
            measure(o.taken) < measure(best.taken));
    if (!smaller) return false;
    best = o;
    return true;
  }

  // The current steps with input `j` of step `s` set to `v`.
  List<Recorded> withValue(int s, int j, Object? v) => [
        for (var x = 0; x < best.taken.length; x++)
          x != s
              ? best.taken[x]
              : Recorded(best.taken[x].a, [
                  for (var y = 0; y < best.taken[x].args.length; y++)
                    y == j
                        ? Arg(best.taken[x].args[y].spec, v)
                        : best.taken[x].args[y],
                ]),
      ];

  // Pass 1: remove blocks of n, n/2, ... 1 steps. An accepted removal tries the same index again.
  Future<void> blocks() async {
    for (var k = best.taken.length; k >= 1; k ~/= 2) {
      for (var i = 0; i < best.taken.length;) {
        final t = best.taken;
        final removed = [
          ...t.sublist(0, i),
          ...t.sublist(min(i + k, t.length)),
        ];
        if (!await attempt(removed)) i += k;
      }
    }
  }

  // Makes input `j` of step `s` smaller. Stops when an accepted candidate has fewer steps.
  Future<void> value(int s, int j) async {
    final n = best.taken.length;
    bool shorter() => best.taken.length < n;
    Future<bool> put(Object? v) => attempt(withValue(s, j, v));
    final a = best.taken[s].args[j];
    switch (a.spec) {
      case BoolSpec():
        if (a.v == true) await put(false);
      case StringSpec():
        await _shrinkString(
          a.v! as String,
          () => best.taken[s].args[j].v! as String,
          put,
          shorter,
        );
      default:
        await _shrinkNumber(a, put, shorter);
    }
  }

  // Pass 2: each value in step order, then in declared input order. After fewer steps, the same place again.
  Future<void> values() async {
    var s = 0;
    var j = 0;
    while (s < best.taken.length) {
      if (j >= best.taken[s].args.length) {
        s++;
        j = 0;
        continue;
      }
      final n = best.taken.length;
      await value(s, j);
      if (best.taken.length == n) j++;
    }
  }

  // Lowers both ints by the same amount, halving it until a candidate is accepted.
  Future<bool> lower(_Place p, _Place q, Arg a, Arg b, int sign) async {
    final da = distance(a);
    final db = distance(b);
    var d = da < db ? da : db;
    int move(Arg x) =>
        (BigInt.from(x.v! as int) - BigInt.from(sign) * d).toInt();
    while (d > BigInt.zero) {
      final one = withValue(p.$1, p.$2, move(a));
      final cand = [
        for (var x = 0; x < one.length; x++)
          x != q.$1
              ? one[x]
              : Recorded(one[x].a, [
                  for (var m = 0; m < one[x].args.length; m++)
                    m == q.$2
                        ? Arg(one[x].args[m].spec, move(b))
                        : one[x].args[m],
                ]),
      ];
      if (await attempt(cand)) return true;
      d ~/= BigInt.two;
    }
    return false;
  }

  // Lowers one pair until it cannot. Returns true if an accepted candidate has fewer than `n` steps.
  Future<bool> pair(_Place p, _Place q, int n) async {
    for (;;) {
      final a = best.taken[p.$1].args[p.$2];
      final b = best.taken[q.$1].args[q.$2];
      final sa = (a.v! as int).compareTo(target(a.spec as IntSpec));
      final sb = (b.v! as int).compareTo(target(b.spec as IntSpec));
      if (sa == 0 || sa != sb) return false; // at its target, or opposite sides
      if (!await lower(p, q, a, b, sa)) return false;
      if (best.taken.length < n) return true;
    }
  }

  // One sweep over all pairs of ints. Returns true if it must start again, after fewer steps.
  Future<bool> pairRound() async {
    final n = best.taken.length;
    final ints = <_Place>[
      for (var s = 0; s < best.taken.length; s++)
        for (var j = 0; j < best.taken[s].args.length; j++)
          if (best.taken[s].args[j].spec is IntSpec) (s, j),
    ];
    for (var p = 0; p < ints.length; p++) {
      for (var q = p + 1; q < ints.length; q++) {
        if (await pair(ints[p], ints[q], n)) return true;
      }
    }
    return false;
  }

  // Pass 3: lower two ints by the same amount, each towards its own target. After fewer steps, start again.
  Future<void> pairs() async {
    while (await pairRound()) {}
  }

  try {
    // Rounds of the three passes, until one full round changes nothing.
    Outcome? before;
    while (!identical(before, best)) {
      before = best;
      await blocks();
      await values();
      await pairs();
    }
    return Shrunk(best);
  } on _LimitReached {
    return Shrunk(best);
  } catch (e) {
    return Shrunk(best, e);
  }
}

/// The step index and input index of a value.
typedef _Place = (int, int);

/// A candidate with the current value set to `v`. Returns whether it was accepted.
typedef _Put = Future<bool> Function(Object? v);

/// Makes a string smaller: first to '', then without blocks of code points, so a surrogate pair is never cut.
Future<void> _shrinkString(
  String start,
  String Function() current,
  _Put put,
  bool Function() shorter,
) async {
  if (start.isEmpty || await put('')) return;
  for (var k = start.runes.length ~/ 2; k >= 1; k ~/= 2) {
    for (var i = 0;;) {
      final cps = current().runes.toList();
      if (i >= cps.length) break;
      final cut = [
        ...cps.sublist(0, i),
        ...cps.sublist(min(i + k, cps.length)),
      ];
      if (!await put(String.fromCharCodes(cut))) {
        i += k;
      } else if (shorter()) {
        return;
      }
    }
  }
}

/// Moves an int towards its target, a choice towards position 0, on the side of the current value.
Future<void> _shrinkNumber(Arg a, _Put put, bool Function() shorter) async {
  final spec = a.spec;
  final t = spec is IntSpec ? target(spec) : 0;
  final v = a.v! as int;
  if (v == t) return;
  int at(BigInt d) => (BigInt.from(t) + (v > t ? d : -d)).toInt();
  if (await put(at(BigInt.zero))) return;
  var lo = BigInt.zero;
  var hi = distance(a);
  while (hi - lo > BigInt.one) {
    final mid = lo + (hi - lo) ~/ BigInt.two;
    if (await put(at(mid))) {
      if (shorter()) return;
      hi = mid;
    } else {
      lo = mid;
    }
  }
}
