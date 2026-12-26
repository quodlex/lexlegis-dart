# ADR: What a verification is

## Status

PROPOSED

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

Specification rule 7 says that the test runner defines what a verification is. A law that verifies nothing in any run is vacuous. In Dart, the usual check is `expect(actual, matcher)` from `package:matcher`. The core must not import `package:test`. `package:matcher` has no counter of passed `expect` calls. A trial found none, and a later trial must confirm this.

## Decision

- `c.verify(true, message)` is a passed verification. `c.verify(false, message)` is a failed one. The check keeps running, and the first failed message is kept.
- The first argument must be exactly a `bool`. Anything else is a `ConfigurationError`. A `Future` there usually means a missing `await`.
- A thrown `AssertionError` is a failed verification with reason `check`. It counts also when application code throws it inside `check`. This is a design choice.
- A thrown value whose `runtimeType.toString()` is `TestFailure` is a failed verification too. Matching by name keeps the core free of `package:test`. A failed `expect` throws a `TestFailure`.
- The message is `AssertionError.message` or `TestFailure.message`. It is never `toString()`, which holds a file URI and is not the same on every machine.
- Any other thrown value in `check` has reason `error`, also after a failed `c.verify`.
- After a check settles, later `c.verify` calls are ignored.
- A passing `expect` is not a verification, because nothing can count it. A law with only passing `expect` calls is vacuous. The message says so. Its last sentence is: `Call c.verify in check. A passing expect is not a verification.`
- The library judges vacuity only if no run failed. The messages are the TypeScript messages with that last sentence.
- An action that no run accepted is vacuous. The library tallies, for each action, whether a call was made and not rejected at least once. An action that was never available was never accepted. An action that is always available but always rejected is vacuous too.

## Consequences

- Idiomatic `expect(balance, greaterThanOrEqualTo(0))` alone makes a law vacuous. The guide and the error message show `c.verify`.
- An option for later is `c.expect(actual, matcher)` in `lib/test.dart`, which would count and delegate to `package:matcher`. It is not in version 0.1. It needs a new ADR.
