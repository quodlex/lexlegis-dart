# lexlegis for Dart

lexlegis is a Dart package, `lexlegis`, that searches for a sequence of calls that breaks a rule of your application. You write a law: a rule that must always hold, with the setup and the actions that test it. The library runs many random sequences of the actions and checks the rule after each step. If the rule breaks, it makes the sequence smaller and shows it with a seed that repeats it.

An example test checks only the sequences that you thought of. Many bugs need a sequence that you did not think of, for example a refund after a cancel, or a second withdrawal after a deposit. With lexlegis, you list the possible calls, and the library chooses the sequences. This method is known as stateful property-based testing.

**A pass is not proof.** It means only that the search found no failure.

lexlegis follows the [lexlegis specification](https://github.com/quodlex/lexlegis-spec/blob/main/doc/spec/lexlegis.md), which is a draft. It runs laws under `package:test`. The package has no release yet. It uses the [MIT licence](LICENSE).

## State of the package

The package is in development. The search, the replay, the shrinking and the `lexlegis` command exist, and the wallet case and the behavior cases pass. See the [limits](doc/guide/limits.md), the [verification guide](doc/guide/verification.md) and the [reset guide](doc/guide/reset.md). These parts exist:

| Part | What it does |
| --- | --- |
| `Gen.int`, `Gen.bool`, `Gen.string`, `Gen.choice` | Describe the values of an input |
| `Law`, `action`, `Action.when`, `C`, `reject` | Declare a law: its actions, conditions, limits and rejections |
| `lawTest(factory)` in `package:lexlegis/test.dart` | Register a law as a test. Call it from `main()` in a file `laws/**/*_test.dart` |
| `dart run lexlegis [--json=<file>] [--law=<name>] [--timeout=<seconds>]` | Run all laws, print the text report, and exit with 0 (all passed), 1 (a law failed) or 2 (the laws did not run) |
| `ConfigurationError` | A wrong declaration, for example `Gen.int(1, 0)` |
| `lib/src/prng.dart`, `lib/src/draw.dart` | The seeded random source and the draws of each generator. They are internal |
| `lib/src/name.dart`, `lib/src/validate.dart` | The law name (`BalanceNeverNegativeLaw` becomes `balance_never_negative`) and the checks of a law. They are internal |

`Gen.int` gives a bound or zero (if the range holds zero) one time in five. `Gen.string` gives an empty string one time in five. The same seed gives the same values in every SDK version.

## Run the laws

```dart
// laws/wallet_test.dart
import 'package:lexlegis/test.dart';

void main() => lawTest(() => WalletLaw());
```

```sh
dart run lexlegis --json=report.json
```

The command runs `dart test` on `laws/**/*_test.dart`, one process, and reads the result of each law. A failure prints the shrunk steps and a line to replay it, for example `LEXLEGIS_SEED=48213 dart run lexlegis --law=wallet`. The JSON report can hold secrets or personal data, so protect it. The command removes an earlier lexlegis report at the `--json` path before it runs. If another file is at that path, the command keeps it, runs no law and exits with 2.

`--timeout=<seconds>` limits the whole run. The default is 600, and 0 means no limit. At the limit the command stops the test process (SIGTERM, then SIGKILL after 5 seconds), prints the text report, writes no JSON and exits with 2. The first SIGINT or SIGTERM does the same. A second signal after 500 ms kills the test process at once and prints no report. The command always removes its temporary directory. See the [limits](doc/guide/limits.md) for a grandchild process.

## Requirements

- Dart 3.5 or later, on the Dart VM, on Linux or macOS. Windows and dart2js are not supported.
- One runtime dependency, `package:test`. Only `lib/test.dart` imports it.
- The `ln` and `chmod` programs, for `--json`.

## Development

You need Docker. Dart is not installed on the host. `scripts/dart.sh` runs a command in the `dart:stable` image as your user:

```sh
scripts/dart.sh dart pub get
scripts/dart.sh dart test
scripts/dart.sh dart analyze --fatal-infos
```

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [documentation index](doc/documentation_index.md).
