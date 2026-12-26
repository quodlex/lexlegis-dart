# ADR: Time limit, signals and process handling

## Status

PROPOSED

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

A law can run for a long time, or never end. `package:test` stops a test after 30 seconds by default. The command must always end with an exit code and a report, and it must not leave a child process.

## Decision

- `lawTest` registers its test with `timeout: Timeout.none`.
- `--timeout=<seconds>` limits the whole run of the child. The value is digits only. The default is 600. `0` means no limit. It also ends a `Future` that never completes.
- At the limit, the command kills the child and exits with 2. It sends SIGTERM first. If the child is still alive after a grace period of 5 seconds, it sends SIGKILL. A report is printed, and no JSON is written.
- The first SIGINT or SIGTERM does the same. A second signal after 500 ms removes the temporary directory and exits with 2 with no report.
- Dart has no process-group API, so the command kills the child process only. A grandchild that the project code started can stay alive. The guide says so.
- A process that ends before the report (a crash outside the call, `exit()` inside an action, a timeout) leaves the record in state `started`. The command then exits with 2.
- The command uses `Platform.resolvedExecutable` and not `dart` from the path.

## Consequences

- A law that needs more than 600 seconds needs a larger `--timeout`.
- A grandchild process can survive a kill.
