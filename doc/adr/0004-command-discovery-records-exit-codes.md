# ADR: Command, discovery, records and exit codes

## Status

PROPOSED. The facts below come from trials in the dart:stable image (test runner 1.34.0). A CI test pins the event schema and the hidden flag.

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

The specification asks for a `lexlegis` command with the options `--json` and `--law`, the exit codes 0, 1 and 2, and unique law names. Plain `dart test` cannot give these. The command therefore runs `dart test` as a child process and reads its JSON events. A law reports to the command through a record file.

## Decision

### Command

- `dart run lexlegis [--json=<file>] [--law=<name>] [--timeout=<seconds>]`. The form is `--option=value` only. An unknown option, a repeated option, an empty value, a positional argument, `--` and `--help` print the usage to standard error and exit with 2.
- Flow: parse the options; check the `--json` path; find the law files; make the temporary directory; start the runner; read the events; decide; write the JSON; print the text report to standard output and the causes to standard error as `lexlegis: ...`; remove the temporary directory in a `finally` block.
- `bin/lexlegis.dart` only calls `runCommand(args, stdout, stderr, env, cwd)`, which returns an `int`. It flushes both streams and calls `exit`.

### Discovery

- Law files are `laws/**/*_test.dart`, which is the pattern that `package:test` uses. Each file has `main()` with one `lawTest(() => XLaw())` per law.
- The command walks `laws/` recursively and sorts by path. It skips directories named `.dart_tool` or `packages`, and any name that starts with `.`. It follows a symbolic link to a directory once, and uses the real path to stop loops. A broken link that looks like a law file gives exit 2.
- There is no registry and no reflection. A file with another ending, or a law class that no `lawTest` call receives, is invisible. The guide lists this.

### Runner

- The child is `Platform.resolvedExecutable test --reporter=json -j 1 --no-retry --configuration=<empty file> <files>`. The empty configuration replaces `dart_test.yaml`, so no tag filter, skip or retry setting hides a law. The option is hidden from `--help`, so a CI test checks that it still works.
- The child inherits the environment. The command removes `LEXLEGIS_REPORT_DIR` and `LEXLEGIS_LAW` from it and sets `LEXLEGIS_REPORT_DIR`. It sets `LEXLEGIS_LAW` only for `--law`. `LEXLEGIS_SEED` passes through.
- The command drains standard error of the child, or forwards it, so a full pipe cannot block the child. It reads standard output line by line and ignores a line that is not JSON.
- The project must have `test` in its dependencies. If `dart test` cannot start, the command gives exit 2 with the output of the child. A Flutter project cannot run its laws under `dart test`.

### Events (from the trial)

- Events seen: `start`, `suite`, `testStart`, `group`, `print`, `error`, `testDone`, `allSuites`, `done`.
- A skipped test gives `testDone` with `skipped: true` and `result: "success"`. The command treats it as did not run.
- A test removed by a tag filter gives no event. The empty configuration prevents this. A law that registered a record but has no `testStart` is a did-not-run cause.
- A load failure gives a `testStart` named `loading <file>`, an `error` event and a `testDone` with `result: "error"` and `hidden: false`. A loading test that succeeds has `hidden: true`. The command skips only hidden tests. Any `error` event, or any result that is not success, on a loading test gives exit 2.
- `exit(3)` inside a test ends `dart test` itself, with no `done` event.
- A test with `retried: true` gives exit 2.

### Records

- `lawTest` writes a record at registration (state `registered`) for every law, with its name. A law that `--law` does not select registers no test. At the start of a law the state is `started`, and at the end it is `passed`, `failed` or `did not run`.
- A test is linked to its record by the law name, which is the test name. The suite path of the event gives the file. A file with no record is a file whose suite reports no test that links to a record. A whole file that never runs `main()` (for example a `@Skip` annotation on the library) is invisible to the events, but the command knows its file list, so it finds the missing record.
- A record file is written to a `.tmp` file in the temporary directory and then renamed, which is atomic. The directory is created with mode 0700 by `Directory.systemTemp.createTemp`. `dart:io` has no `chmod`, so the files rely on the directory.
- The stop file after a hook failure is created with `File.create(exclusive: true)`. A reader treats an empty file as present. A trial must confirm that the exclusive create is atomic.

### `decide()`

`decide()` is a pure function. Exit 2 wins over 1, and 1 wins over 0. These are the causes of exit 2:

- an unreadable record;
- a duplicate law name (only a duplicate of the selected name when `--law` is set);
- a `started` record (the process ended);
- a `did not run` record;
- a `registered` record that the runner never reported;
- a skipped test;
- a reported test with no record;
- a failed test that no failed record explains;
- a runner error outside a test, any `error` event on a loading test, or a `retried` result;
- a law file with no record;
- no `done` event;
- the runner exited with a non-zero code while every reported test passed (for example no test ran, or `pub` failed);
- no law, or an unknown `--law` (the message lists the known laws).

### JSON report

- The command writes the JSON only for exit 0 or 1.
- Before any law runs, `FileSystemEntity.typeSync(path, followLinks: false)` checks the path. A symbolic link counts as another file. A missing path is fine. A directory, an unreadable file or a file larger than a fixed limit is another file. A report to remove has the keys `laws` and `spec`, a string `spec` and a list `laws`. Anything else stays, no law runs, and the exit code is 2.
- The directory must exist and accept a file. A probe that creates and removes a file checks this, because `dart:io` has no `access`.
- The report is written with `JsonEncoder.withIndent('  ')`. Key order is kept, and an `int` prints exactly. The value encoder handles `NaN`, infinity and keys that are not strings.
- To publish without a replace, the command writes `.name.<random>.tmp` in the same directory and runs `ln -- <tmp> <path>`. `ln` fails if the path exists, which gives exit 2. The `--` stops a path that starts with `-` from being an option. `dart:io` has no hard link, so this needs the `ln` program. This gives the never-replace guarantee of the TypeScript package, on Linux and macOS only.
- The temporary file gets mode 0600 from `chmod 600` before the text is written, and `ln` keeps that mode. The report can still hold secrets, so the guide says to protect it.

## Consequences

- Plain `dart test laws/` works, but it has its own exit codes, no duplicate check, no JSON and no stop after a hook failure (ADR 0006).
- The command depends on the event schema of `package:test` and on one hidden option. A CI test pins both.
- The command needs `ln`. The `dart:stable` image has it.
