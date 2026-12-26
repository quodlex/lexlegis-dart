# Architecture rules (mandatory)

To deviate from a rule, write a new ADR first.

## Specification

- The package must follow the specification in `lexlegis-spec`, including its [shape](https://github.com/quodlex/lexlegis-spec/blob/main/doc/spec/lexlegis.md#shape).
- If the package cannot follow a requirement, change the specification first.

## Boundaries

- The core must not import `package:test`, database code or an application framework. Only `lib/test.dart` imports `package:test`.
- The core must not use `dart:mirrors`. It is not available in AOT builds.
- The core never imports `lib/test.dart` or anything in `lib/src/cli/`.
- An adapter is optional and has its own entry point.

## Structure

- Keep `lib/src/` flat. Do not add layer folders such as `domain/` or `infrastructure/`. The command is in `lib/src/cli/`.
- Dependencies point to the core. The command and the test entry point import the core, and the core never imports them.
- A public name is exported from `lib/lexlegis.dart` or `lib/test.dart`. Any other module is internal, and a user must not import it.
- Declare a small interface in the module that uses it. Return concrete types.
- Pass dependencies, such as the random source, output writers and the environment, as arguments. Do not use mutable top-level variables.
- Keep logic free of input and output where possible, so that a unit test can run it alone.
- `bin/lexlegis.dart` only calls a function that takes arguments, writers and the environment and returns the exit code. It then flushes the streams and calls `exit`.
- The package supports the Dart VM on Linux and macOS. It does not support Windows or dart2js. Code may use 64-bit `int`, file modes and the `ln` program. Each such use names the limit in a comment.
- Inside `Gen`, the static members `int` and `bool` hide the types. `lib/src/gen.dart` imports `dart:core` twice, with and without a prefix, and uses `core.int` there.
- In tests, use hand-written fakes. Do not use a mock framework.

## Public API

- Keep the public API small.
- Each change to the public API needs an ADR.

## Simplicity

- Do not add an abstraction before a second real use exists.
- Do not add a dependency for a few lines of code. The only runtime dependency is `package:test`, and only `lib/test.dart` imports it.
- Do not use `dart:math` Random for generation. Its algorithm can change between SDK versions.

## Environment

- Run Dart in Docker through `scripts/dart.sh`.

---

**Verification tag:** `DGYHME`
