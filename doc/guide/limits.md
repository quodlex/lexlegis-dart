# Language limits

In some cases a Dart library cannot meet a rule of the specification. This page lists each case and its effect on the exit code. The command is `dart run lexlegis`. It runs `dart test` on the files `laws/**/*_test.dart`, in one process, and reads one record from each law.

## Cases of the specification

| Case | What happens in Dart | Exit code |
| --- | --- | --- |
| The test process ends before the report | A crash outside the call, `exit()` inside an action, or the time limit of the command (`--timeout`, 600 seconds by default). The record of the law stays `started`. The command stops the test process, prints the text report and exits. If a tool outside kills the command with SIGKILL, no report exists | 2 for a crash, for `exit()` and for the time limit. No code for a SIGKILL from outside |
| The runner runs laws without the command | Plain `dart test laws/` gives its own exit codes. It has no check for duplicate names, no JSON report and no stop after a hook failure | The code of `dart test` |
| The runner skips a law without a signal | A skipped test is seen in the runner events. A tag filter or a `skip` in `dart_test.yaml` is removed by the command. A law that registered but was not reported is seen from its record. A file with another ending than `_test.dart` is invisible, and so is a file in which `main` does not run the law | 2 when seen. 0 for a law that is invisible |
| The tool fails to build or start the command | `dart run lexlegis` cannot compile or start. No library code runs. Dart gives the exit code 255 for a compile error and for a missing executable | 255, not 2 |
| A hook reports an error only through a state of the runner that was already set | The hook failure is seen through the record of the law | The code of the runner |
| The runner cannot stop other laws after a hook failure | The other laws go on. This holds for plain `dart test` and for laws that run in parallel | The code of the runner |
| The runner never gives a law to the library | A law class that no `lawTest` call receives is invisible. The command cannot see it | 0 if no other law fails |
| Project code imitates or changes the runner output or filters | Output that looks like runner events cannot be told from real events. Lines that are not JSON are ignored | Can be wrong |
| Output of project code looks like the end of a test run | If the process dies, the exit code can be 1 | 1 |

## Limits that only Dart has

- An error thrown in a `Timer` or another async callback after the law ended cannot be given to a law. The command sees a failed test with no failed record, and exits with 2.
- A `Future` that never completes blocks the law. The command stops the run at `--timeout` (600 seconds by default, 0 means no limit), prints the text report with the law as "DID NOT RUN", writes no JSON and exits with 2.
- The first `SIGINT` or `SIGTERM` stops the run in the same way. A second signal after 500 ms kills the test process at once, prints no report and exits with 2. The command removes its temporary directory in each case.
- Dart has no process group API, so the command ends the test process only. A grandchild process that project code started can stay alive. Stop it in your own code, for example in `afterRun`.
- The package supports the Dart VM on Linux and macOS. It needs a 64-bit `int` and directory modes. Windows and dart2js are not supported.
- A Flutter project cannot run its laws under `dart test`. Use a Dart package for the laws.
- A project must have `test` as a dependency. If `dart test` cannot start, the command exits with 2.
- A generic or private law name, for example `Foo<int>`, is a configuration error.

## Secrets

The text report and the JSON report can hold secrets or personal data. They show the inputs of each step and the message of the failure. Do not publish a report. Protect the file of `--json`.
