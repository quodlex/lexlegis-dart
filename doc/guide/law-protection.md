# Protect laws from unapproved changes

A law is useful only while it still states the rule and still runs. The author of a change can make a failing law pass. The author can weaken the law, rename its file so that no runner loads it, point a package at other code in `pubspec.yaml`, or edit the CI job. A coding agent that is told to "make CI green" can do the same.

The [specification](https://github.com/quodlex/lexlegis-spec/blob/main/doc/spec/lexlegis.md#protection-of-laws) sets the rule. A person who is not the author must approve every change to `laws/`, to the lexlegis configuration and to the CI file that runs the laws. CI must enforce the approval. A local git hook is not enough, because the author can skip it. This guide shows a setup for GitHub and Dart.

**Status.** Nobody tried the GitHub setup on a real repository. Each statement about GitHub behavior is marked "(not verified)". Until a trial shows that GitHub blocks the merge in each case, this setup is not shown to meet the specification.

## What the host must do

On any code host, the setup needs these six things. A host that cannot enforce them does not meet the specification.

1. Each protected file has an owner, and a change to it needs the approval of an owner.
2. A branch that receives merges accepts changes only through a reviewed change request, never by a direct push or a force push. The law job must pass. The host accepts the result of the law job only from the CI system that runs it.
3. New commits remove earlier approvals. The approval must be for the most recent push.
4. The rules apply to administrators too, and nobody can bypass them.
5. A coding agent has its own identity. It is not an approver, has no administrator rights and does not use the token of a person.
6. The approver is not the author. A person who pushed a commit to a change is also its author. A change that an approver writes needs a second person. A project with one person cannot meet this.

A local git hook does not meet the requirement. The author can skip or remove it.

## Files to protect

| Path | Why a change matters |
| --- | --- |
| `/laws/` | The laws and their support code |
| `/pubspec.yaml` | The version of lexlegis and of each dependency. A `dependency_overrides` entry or a path dependency can replace the code that a law imports |
| `/pubspec.lock` | The exact version of each package that `dart pub get` installs. Protect it also while it does not exist |
| `/pubspec_overrides.yaml` | It replaces entries of `pubspec.yaml` on the machine that runs `dart pub get`. Protect it also while it does not exist |
| `/dart_test.yaml` | The test runner configuration, for example a tag filter or a skip. The command `dart run lexlegis` uses an empty configuration and ignores this file, but plain `dart test` reads it. Protect it also while it does not exist |
| `/.github/` | The law job, other workflows that can report a check with the same name, and the code owners file |
| Each script, setup file or configuration file that the law job or a law uses | It changes what runs |

- Add each other file that the law job or a law reads.
- The paths assume one package at the root of the repository. For another layout, such as a workspace with many packages, change the paths.
- A code owners line covers a whole file. You cannot protect one entry of `pubspec.yaml`. So each dependency change needs an approver.

## Set it up on GitHub

1. Add `lexlegis` as a dev dependency of your project.
2. Copy the lines of [`protection/CODEOWNERS`](protection/CODEOWNERS) to the **end** of `.github/CODEOWNERS`. A later matching line replaces an earlier one (not verified). If your code owners file is in another place, move it to `.github/`.
3. Replace `@your-org/law-approvers` with the people or the team who approve law changes. They need write access (not verified).
4. Copy [`protection/laws.yml`](protection/laws.yml) to `.github/workflows/laws.yml`. Set the branches that receive merges.
5. Merge these files, and let the law job run once.
6. A person, not a coding agent, turns on the host settings below.

If you already have a workflow, you can add the job to it. Keep the job name `laws` unique, and add no path filter.

### Host settings

A person changes these settings. They are not verified on GitHub.

1. Protect each branch that receives merges, with a branch protection rule or a ruleset. Require a pull request, require review from code owners, and require the status check `laws` to pass. Keep force pushes off.
2. In the required check setting, select GitHub Actions as the expected source of `laws` (not verified). Without this, another app or a token can possibly report a status with the same name.
3. Dismiss earlier approvals when new commits arrive, and require approval of the most recent push.
4. Apply the rules to administrators, and allow no bypass.
5. Give each coding agent an identity that is not a code owner, has no administrator rights and does not use the token of a person.
6. The approver must not be an author. It is not verified that GitHub blocks an approval from a code owner who pushed an earlier commit to the change. The approver must read the commit list and must not approve a change that holds their own commit.

The code owners file alone blocks nothing. The protection exists only when these settings are on.

## The law job

The example workflow runs `laws`, one job with no matrix. It:

- runs on `pull_request` for the protected branches;
- has read-only permission (`contents: read`) and uses no secret;
- checks out with `persist-credentials: false`;
- sets the Dart SDK in the workflow file, so that it needs no other protected file;
- pins each action by a full commit hash, with the version tag in a comment;
- installs with `dart pub get`;
- runs `dart run lexlegis --json=${{ runner.temp }}/lexlegis.json` from the project root. The report path is outside the checkout;
- uploads the JSON report with `if: ${{ !cancelled() }}`, `if-no-files-found: ignore` and a retention of 7 days.

Rules for the job:

- Make `laws` the required check.
- Keep the command in the workflow file, not in a script.
- Add the services that the laws need, such as a disposable database.
- Add no path filter, no condition and no `continue-on-error`. Do not add `--law` or `LEXLEGIS_SEED`: `--law` skips other laws, and a fixed seed narrows the search.
- Keep the default of `--timeout` (600 seconds) or set a larger one for slow laws. A run that reaches the limit gives exit code 2, so the job fails.
- CI uses the command, not plain `dart test`. Plain `dart test` does not detect duplicate law names, gives other exit codes and writes no JSON report.
- The exit code is 0 when each law passed, 1 when a law failed, and 2 when laws did not run. Dart gives 255 when the command cannot compile or start. The job still fails, and the merge stays blocked. See the [limits](limits.md).
- The uploaded report can hold secrets or personal data. A person with read access to the repository can download it (not verified). Use test data only.
- A project with a merge queue must also run the job for the queue (not verified).

## Limits

- An approval only shows that a person accepted the change. It does not show that the law is still strong.
- Code outside the protected files can change what a law tests. Examples are a base class or a fake outside `laws/`, or an error class that now matches a rejection. A base class outside `laws/` can also lower `runs` or `maxActions`, or replace a hook.
- The code under test runs in the same process as the law. It can behave in another way under test.
- A removed law file is invisible to the command while another law remains. So is a law file whose name does not end in `_test.dart`, and a law class with no `lawTest` call in a file that has another law. The reviewer must look for these. A law file with no `lawTest` call at all gives exit code 2.
- A person who controls the host settings can remove the protection. The package does not detect this.
- The host can possibly accept an approval from a person who pushed an earlier commit (not verified). The approver must check the commit list.
- An approved change to the law job can skip it or stop it from starting. The host can possibly count a skipped job as passed (not verified). The approver must reject a change that adds a condition to the law job, removes it or changes its trigger.
- The protection does not exist until the host settings are on. The code owners file alone blocks nothing.
- Because `pubspec.yaml` is protected, each dependency change needs an approver. This includes a pull request from a dependency bot.
- The example workflow pins each action by a commit hash. A person who updates a hash must check the new version.
