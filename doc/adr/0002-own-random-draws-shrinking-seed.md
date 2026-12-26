# ADR: Own random source, draws, shrinking and seed handling

## Status

ACCEPTED (2026-12-24) for the random source, the draws and the seed rules. The shrinking part is ACCEPTED too, since it is built and tested.

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

A seed from 0 to 9223372036854775807 must repeat a sequence. The same seed, code and library version must give the same sequence. A candidate in shrinking must run through the same code as a search run. The TypeScript package (its ADR 0002) made the same decisions with `BigInt`. The Dart VM has 64-bit `int` with wrapping multiplication, so splitmix64 needs no `BigInt` for its steps. `dart:math` Random has no stable algorithm across SDK versions, and its seed is 32 bits.

## Decision

### Random source

- `Rng` is splitmix64 on native VM `int`, with `>>>` and wrapping multiplication. An output is 64 bits, so `next()` can be negative. The unsigned value is `BigInt.from(x).toUnsigned(64)`.
- `below(n)` uses rejection sampling with the unsigned limit `2^64 - (2^64 mod n)`. The compare and the modulo use `BigInt` inside `below` and `belowBig` only.
- Golden tests hold the TypeScript outputs for the seeds 0, 1, 12345 and 9223372036854775807, and `Rng(7)` gives `below(10)`, `below(10)`, `below(1000)`, `below(3)` = 7, 4, 346, 0. They pass on the stable SDK and on 3.5.
- The VM is the only platform. A 64-bit `int` is part of the contract (ADR 0006).

### Seed

- `LEXLEGIS_SEED` must match `^[0-9]+$`. The check runs first, because `int.parse` accepts `+5` and `-1`. Leading zeros are valid. A set but empty value is an error.
- Then `int.tryParse` gives the value. A `null` result means a number above 2^63 - 1, which is an error. This needs no `BigInt`.
- The error text is the TypeScript text: `LEXLEGIS_SEED is "<value>", want ASCII digits only, a whole number from 0 to 9223372036854775807`.
- Without the variable, the library builds a 63-bit seed from two `Random.secure().nextInt(1 << 32)` calls. A set variable applies to every law, and each law starts its own fresh stream.

### Draws

| Generator | Value |
| --- | --- |
| `Gen.int` | With a chance of 1 in 5, one of the distinct special values: `min`, `max`, and `0` only if the range contains it. Otherwise any value of the range. The span `max - min + 1` can need 65 bits, so it is a `BigInt`, and the result is converted back to `int` |
| `Gen.bool` | `false` or `true` |
| `Gen.string` | With a chance of 1 in 5, the empty string. Otherwise 1 to 32 code points. Each is printable ASCII (32 to 126), or with a chance of 1 in 10 one of `é ß € 😀 \n \t NUL space`. The generator never gives a lone surrogate. The string is built from runes, so a surrogate pair is never cut |
| `Gen.choice` | The position in the list. The shrinker moves the position, not the value |

The chances and the string rules are design choices. No measurement supports them. Golden tests hold `Rng(1)` bool x 12 = `110110110010`, `Gen.int(-10, 200)` x 8 = `200, 0, 175, -10, 200, -4, 54, 106`, and four `Gen.string` values.

### Steps and runs

- A step first picks an available action with `below(count)`. Then it draws each input in declared order. A choice list that a function computes is evaluated for each available action, and an empty list makes the action unavailable.
- The order of a run is: factory, `beforeRun`, `given`, `actions()`, `check` once, then up to `maxActions()` times (action, `check`), then `afterRun` always.
- The declarations of every later run must equal those of the first run. Otherwise the law stops with a `ConfigurationError`.
- The engine encodes each input to JSON text before the call, so a call that changes its argument does not change the report.
- `runs` counts every run that started: the search, the repeat and each candidate. A factory call that only reads the declarations is not a run.

### Shrinking

- Shrinking is deterministic and does not use the random source.
- The library first repeats the recorded steps once. If the failure does not repeat, it reports the original steps and ends the message with `; the failure did not repeat, so these are the original steps`.
- A candidate is accepted only if it has the same failure and is smaller. The same failure means the same `reason`, and for `error` the same error type. The message is not compared. Dart has no cause chain, so the error type is the one string `runtimeType.toString()`. This differs from TypeScript, which follows `cause`.
- Smaller means fewer steps, or the same number of steps and a smaller sum of distances from the targets. The distances use `BigInt`.
- The target of an integer is `0` if the range contains it, else the nearest bound.
- A candidate step whose action is not available, or whose choice position is outside the list, is skipped. The candidate result holds only the steps that ran, as in TypeScript.
- At most 1000 candidates start. A candidate that equals an earlier one is skipped and not counted.
- The passes run in this order, and the loop repeats until a full round changes nothing: blocks of steps (large first); single values (a bool becomes `false`, a string becomes shorter by whole code points, an int moves towards its target by bisection, a choice moves to an earlier position); pairs of integers. The pair pass takes every two integers in step order and input order. For a pair, both must be on the same side of their own targets and not at them, else the pair is skipped. The pass lowers both by the same amount: the smaller of their two distances, halved after each rejected candidate. After an accepted candidate it tries the pair again. A candidate with fewer steps restarts the pass. The golden path for `700` with a failure at `>= 10` tries 0, 350, 175, 87, 43, 21, 10, 5, 7, 8, 9, and a unit test checks it.
- A hook failure or a configuration error in the repeat or in a candidate stops shrinking. The error keeps the best failure found so far, so the report shows it.

## Consequences

- A seed gives the same values as the TypeScript package for the draws above, but replay between libraries is not required.
- A change of a draw or a pass changes what a seed gives. The changelog says so.
- Without a cause chain, an error that wraps another error in Dart counts as one type. A shrink can then accept a candidate that fails with the same wrapper but another inner error.
