# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## 0.1.0

The first version, planned as 0.1.0, follows version 0.1 of the specification, which is a draft. A later change of the draws or of the shrinking passes changes what a seed gives, so a seed of one version can give other steps in another version.

- New `example/` with the wallet law, a release workflow that checks `dart pub publish --dry-run`, a dependency review workflow, and package topics and an issue tracker in `pubspec.yaml`.
- New package skeleton: `pubspec.yaml`, analysis options, `scripts/dart.sh` (Dart in Docker), CI, the repository documents, the architecture and testing rules, and ADRs 0001 to 0006.
- New seeded random source, splitmix64 on native VM integers. Its outputs for the seeds 0, 1, 12345 and 9223372036854775807 equal the outputs of the TypeScript package.
- New generators `Gen.int`, `Gen.bool`, `Gen.string` and `Gen.choice`, and the draws of their values. The draws give the same values as the TypeScript package for the same seed, except for integers beyond 2^53.
- `Gen.int` accepts the whole 64-bit range. A bound, and zero if the range holds it, come one time in five.
- A wrong generator declaration throws a `ConfigurationError` whose message starts with `lexlegis: configuration error:`.
- New law model: `Law`, `action`, `Action.when`, `C` and `reject`. The law name comes from the class name, for example `BalanceNeverNegativeLaw` becomes `balance_never_negative`, with the same golden table as the TypeScript package. A private class keeps its underscore (`_FooLaw` becomes `_foo`). A generic class is a configuration error.
- New checks of a law, each a `ConfigurationError`: no action, two actions with one name, `runs()` or `maxActions()` below 1, `when` called twice, a condition or a computed list that returns a future, a declaration that changes between runs, and a factory that returns another class or the same object twice. `reject<Object>()` is a configuration error.
- New `lawTest(factory)` in `package:lexlegis/test.dart`. It registers a law as a test, runs the search, and reports to the command through a record file when `LEXLEGIS_REPORT_DIR` is set.
- New command `dart run lexlegis [--json=<file>] [--law=<name>]`. It finds `laws/**/*_test.dart`, runs `dart test` as one child process, reads its JSON events, and gives exit 0, 1 or 2. It prints the text report to standard output and each cause of exit 2 to standard error. An unknown or repeated option, an empty value, a positional argument and `--` give exit 2 with the usage. Zero law files give exit 2.
- The JSON report (`--json`) follows the specification. The command removes an earlier lexlegis report at the path before any law runs, keeps any other file, and writes no report for exit 2.
- Text and JSON output escape control and format characters of law text.
- `package:test` is now a runtime dependency, because `lib/test.dart` imports it. The core does not.
- New conformance tests: the wallet case and the 14 behavior cases of the specification, each through the real command (`test/conformance_test.dart`).
- New option `--timeout=<seconds>` (default 600, 0 means no limit). At the limit the command sends SIGTERM to the test process, SIGKILL after 5 seconds, prints the text report, writes no JSON and exits with 2. The first SIGINT or SIGTERM does the same. A second signal after 500 ms kills the test process at once and gives no report. The temporary directory is always removed. Implements ADR 0005.
- The text report of exit 2 keeps the failure and the seed of a failed law whose name another law also uses. It never shows such a law as passed.
- `Gen.choice` accepts a function whose static return type is `dynamic` or `Object?`. The run checks that the result is a list.
- New guide `doc/guide/law-protection.md`, with `doc/guide/protection/CODEOWNERS` and `doc/guide/protection/laws.yml`, and a `.github/CODEOWNERS` for this repository. `CONTRIBUTING.md` lists the three protected groups.
- New tests: the command as a process (exit codes 0, 1 and 2), the Wallet case with a library-chosen seed, the time limit, the signals and the duplicate names.
- New guides: `doc/guide/limits.md` (language limits and their exit codes), `doc/guide/verification.md` (what a verification is) and `doc/guide/reset.md` (what a reset does not undo).
