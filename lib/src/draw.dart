import 'dart:math';

import 'types.dart';
import 'gen.dart';
import 'prng.dart';

/// The value that shrinking moves an int towards: zero, or the bound nearest to zero.
int target(IntSpec s) => min(max(0, s.min), s.max);

const _oddChars = ['é', 'ß', '€', '😀', '\n', '\t', '\x00', ' '];

/// One value of an input. A choice gives its position in the list, so a shrinker can move it.
///
/// `list` is the list that the caller computed for a choice. A fixed list needs no `list`.
Object? draw(Rng rng, InputGen gen, [List<Object?>? list]) =>
    switch (gen.spec) {
      IntSpec s => _int(rng, s),
      BoolSpec() => rng.below(2) == 1,
      StringSpec() => _string(rng),
      ChoiceSpec s => _choice(rng, list ?? s.list),
    };

int _int(Rng rng, IntSpec s) {
  if (rng.below(5) == 0) {
    final special = <int>{
      s.min,
      s.max,
      if (s.min <= 0 && s.max >= 0) 0,
    }.toList();
    return special[rng.below(special.length)];
  }
  // The span can need 65 bits, so it is a BigInt. The result is inside the range, so it fits an int.
  final span = BigInt.from(s.max) - BigInt.from(s.min) + BigInt.one;
  return (BigInt.from(s.min) + rng.belowBig(span)).toInt();
}

/// Printable ASCII, 32 to 126, or sometimes a character of a small fixed set. It never gives a lone surrogate.
String _string(Rng rng) {
  if (rng.below(5) == 0) return '';
  final b = StringBuffer();
  for (var n = 1 + rng.below(32); n > 0; n--) {
    if (rng.below(10) == 0) {
      b.write(_oddChars[rng.below(_oddChars.length)]);
    } else {
      b.writeCharCode(32 + rng.below(95));
    }
  }
  return b.toString();
}

int _choice(Rng rng, List<Object?>? list) {
  if (list == null || list.isEmpty) {
    throw StateError('lexlegis: internal error: a choice draw has no list');
  }
  return rng.below(list.length);
}

/// Draws the next step at random: the action first, then its inputs in declared order.
Choose randomChooser(Rng rng) => (avail, actions) {
      final pick = rng.below(avail.length);
      final c = avail[pick];
      final inputs = actions[c.index].inputs;
      return NextStep(pick, [
        for (var i = 0; i < inputs.length; i++)
          Arg(inputs[i].value.spec, draw(rng, inputs[i].value, c.lists[i])),
      ]);
    };

/// Replays recorded steps. A step whose action is unavailable or whose choice is out of range is skipped.
Choose replayChooser(List<Recorded> steps) {
  var next = 0;
  return (avail, _) {
    while (next < steps.length) {
      final r = steps[next++];
      final pick = avail.indexWhere((c) => c.index == r.a);
      if (pick < 0) continue;
      final lists = avail[pick].lists;
      var inRange = true;
      for (var i = 0; i < r.args.length; i++) {
        if (r.args[i].spec is ChoiceSpec &&
            (r.args[i].v! as int) >= (lists[i]?.length ?? 0)) {
          inRange = false;
        }
      }
      if (inRange) return NextStep(pick, r.args);
    }
    return null;
  };
}
