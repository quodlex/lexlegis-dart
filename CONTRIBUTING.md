# Contributing

## Before you start

For a large change, open an issue first. To report a security problem, read [SECURITY.md](SECURITY.md) and do not open an issue. All contributors follow the [code of conduct](CODE_OF_CONDUCT.md).

You need Docker. You do not need a local Dart SDK. The project runs Dart only in containers.

## Run the tests

`scripts/dart.sh <command>` runs a command in a `dart:stable` container as your user. The container has 4 CPUs and 4 GB of memory. The pub cache is in `.dart_tool/pub-cache`, so it stays between runs. The project supports the Dart SDK 3.5 and later.

```sh
scripts/dart.sh dart pub get
scripts/dart.sh dart format --output=none --set-exit-if-changed .
scripts/dart.sh dart analyze --fatal-infos
scripts/dart.sh dart test
```

To run the tests on the minimum SDK, set `DART_IMAGE`, for example `DART_IMAGE=dart:3.5 scripts/dart.sh dart test`. Before you open a pull request, run all of these on `dart:stable` and on `dart:3.5`. Run one container at a time.

## Mutation testing

No mutation testing tool exists for Dart, so the project has none.

## Lint

The lint rules are in `analysis_options.yaml`. Fix each finding in the code. Do not weaken a test to silence a linter. An `// ignore: <rule>` comment is allowed only if the code is right and the linter is wrong. Give the reason in the same comment.

## Rules for a change

- Read the [architecture rules](doc/rules/architecture.md) and the [testing rules](doc/rules/testing.md). Follow them.
- Keep the public API small. A change to the public API needs an ADR (architecture decision record) in `doc/adr/`.
- The package follows the specification in the [`lexlegis-spec` repository](https://github.com/quodlex/lexlegis-spec), which is shared by all languages. If the package cannot follow a requirement, change the specification first.
- Write the tests first. For a bug fix, write a test that fails first.
- A new requirement is a user story with Given, When and Then criteria, and each story has an integration test.
- Do not add a dependency for a few lines of code. The only runtime dependency is `package:test`.
- Add each new document to the [documentation index](doc/documentation_index.md).
- Add a line to [CHANGELOG.md](CHANGELOG.md) for each change that a user can see.
- Start the commit message with a type, such as `feat:`, `fix:`, `docs:` or `test:`.
- Write documents in plain English: short sentences, active voice, no contractions.
- Do not add private names, secrets or private paths. The project is public.

## Laws are protected

A person who is not the author must approve each change to these three groups:

- the laws, which are the files in `laws/`;
- the lexlegis configuration, which is `pubspec.yaml`, `pubspec.lock`, `pubspec_overrides.yaml` and `dart_test.yaml`;
- the CI file that runs the laws, which is each file in `.github/`.

[`.github/CODEOWNERS`](.github/CODEOWNERS) names the approvers. The host must enforce the approval: required code owner review on a protected branch, approval that new commits dismiss, no bypass for administrators, and the CI check that runs the laws as a required check. A local git hook is not enough, because the author can skip it. The [guide](doc/guide/law-protection.md) lists the host rules.

When you contribute, you agree that your work has the [MIT licence](LICENSE).
