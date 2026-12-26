# Testing rules (mandatory)

To deviate from a rule, write a new ADR first.

## Levels

- Unit tests cover pure logic, with no process and no file system. They are in `test/unit_*_test.dart` and use `package:test`.
- Integration tests run real laws through the `lexlegis` command, in a throwaway project that the test writes under `.dart_tool/cases/` of the package, so that `package:lexlegis` resolves. A test must not change the working directory, because the test files of one run share it.
- The [wallet case](https://github.com/quodlex/lexlegis-spec/blob/main/doc/conformance/wallet.md) and the [behavior cases](https://github.com/quodlex/lexlegis-spec/blob/main/doc/conformance/behavior.md) are tests of this package. The wallet case runs in CI (continuous integration).
- A test of a golden value holds the value that the TypeScript package gives for the same seed, when the algorithm is shared. A change to a golden value is a change of what a seed gives, so it needs a line in the changelog.

## PRD, user story and test

- A PRD states each requirement as a user story with Given, When and Then acceptance criteria.
- Each user story maps to at least one integration test.
- The plan has a table that maps each story to its test file.
- A phase is complete only when those tests exist and pass.

## Order and tools

- Write the tests first. Run them and see them fail. Then write the code.
- Run every Dart command through `scripts/dart.sh`. A test run is `scripts/dart.sh dart test`. Also run `dart analyze --fatal-infos` and `dart format --set-exit-if-changed .`.
- A test run must pass on the stable SDK and on the minimum SDK of `pubspec.yaml` (`DART_IMAGE=dart:3.5`).
- No Dart tool for mutation testing exists, so the package has none.

## Bug fixes

- Write a failing test first, then fix the bug.

---

**Verification tag:** `SQTEPF`
