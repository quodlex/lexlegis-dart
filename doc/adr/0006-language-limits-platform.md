# ADR: Language limits and platform support

## Status

PROPOSED

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

The specification lists nine cases where a library can differ, and it requires the library to document each case and its effect on the exit code. A build must never be green because of a case that the library can detect.

## Decision

The guide documents each case below. The command is the way to run laws.

| Case of the specification | Dart | Exit code |
| --- | --- | --- |
| The process ends before the report | A crash outside the call, `exit()` in an action or a timeout. The record stays `started`. A `Timer` error that fires after the law ended is not attributable to a law, so the command sees a failed test with no failed record | 2 |
| The runner runs laws without the command | Plain `dart test laws/` gives its own exit codes, no duplicate check, no JSON and no stop after a hook failure | The runner code |
| The runner skips a law without a signal | A skipped test shows in the events. A tag filter removes a test with no event, so the command neutralises `dart_test.yaml` (ADR 0004). A file whose `main()` never runs has no records, so the command finds it | 2 when seen. 0 for an invisible file that the command cannot see, for example a file with another ending |
| The tool fails to build or start the command | `dart run lexlegis` cannot compile or start. No library code runs. A trial gave the code 255 for a compile error and for a missing executable | 255, not 2 |
| A hook reports an error only through a runner state that was already set | Only through a failure state of `package:test` that was set before | The runner code |
| The runner cannot stop other laws after a hook failure | Under plain `dart test` or in parallel, other laws go on | The runner code |
| The runner never gives a law to the library | A law class that no `lawTest` call receives is invisible | 0 if no other law fails |
| Project code imitates or changes the runner output or filters | Output that looks like runner events. The command ignores lines that are not JSON, but a forged event line cannot be told apart | Can be wrong |
| Output of project code looks like the end of a test run | When the process dies, the exit code can be 1 | 1 |

Dart-only limits:

- A `Future` that never completes needs `--timeout`.
- The package supports the Dart VM on Linux and macOS. It needs a 64-bit `int`, the `ln` program and directory modes. Windows and dart2js are not supported.
- The hook `Future` that nobody awaits cannot be detected (ADR 0001).
- A Flutter project cannot run its laws under `dart test`.
- The reset guide has a table of what a reset does not undo: HTTP requests, queues, files, global state, other connections, the clock and randomness. The guide must contain the phrase "does not undo". A docs test enforces this.
- The report can hold secrets or personal data. The guide must say so.

## Consequences

- Each limit has a test through the real command, in a throwaway project, when the command exists.
- The behavior cases of the specification are 14, plus the wallet case. A test checks that all 15 case names exist.
