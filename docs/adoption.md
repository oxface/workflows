# Adopting the shared CI workflow

[`ci.yml`](../.github/workflows/ci.yml) is a [reusable workflow](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows)
that validates a repository built on .NET and Node.js. The repository provides commands, and the
workflow runs them.

- [What the workflow does](#what-the-workflow-does)
- [The commands a repository provides](#the-commands-a-repository-provides)
- [The caller](#the-caller)
- [Inputs and variables](#inputs-and-variables)
- [Test suites and shards](#test-suites-and-shards)
- [Repository settings](#repository-settings)
- [Commit messages and pull request titles](#commit-messages-and-pull-request-titles)
- [Renovate](#renovate)
- [What stays in each repository](#what-stays-in-each-repository)
- [Adopting it step by step](#adopting-it-step-by-step)
- [Moving to a new version](#moving-to-a-new-version)

## What the workflow does

| Job | Reported as | What it does | Time limit |
| --- | --- | --- | ---: |
| `checks` | `ci / checks` | Checks the pull request title and the commit messages, then runs `verify` | 30 min |
| `build` | `ci / build` | Runs `build` once and archives the outputs for the test jobs | 30 min |
| `test` | `ci / test` | Restores the build outputs and runs `test` | 45 min |
| `integration` | `ci / integration` | Restores the build outputs and runs `test:integration`, in one or more shards | 60 min |
| `app` | `ci / system tests` | Restores the build outputs and runs `test:app`, in one or more shards | 60 min |
| `package` | `ci / package` | Runs `package`. Skipped unless the caller sets `package: true` | 30 min |
| `required` | `ci / required` | Passes only when every other job passed; `package` may be skipped when it is off | 5 min |

The third column names root scripts of `package.json`. The names in the second column start with the
ID of the caller's job, which is `ci` in this guide.

`checks`, `build` and `package` start at once, and the three test jobs wait for `build`. Every job
runs on `ubuntu-latest`, on a runner of its own.

**When it is worth calling.** One repository needs only one workflow of its own that calls its root
commands. The shared workflow earns its place with a second repository on the same stack, which
would otherwise copy the first one's jobs and drift from them. The commands are the same in both
cases, so a repository that starts alone loses nothing when it adopts the workflow later.

It does not release, deploy or run on a schedule ([what stays](#what-stays-in-each-repository)).

## The commands a repository provides

The commands are scripts in the root `package.json`. The workflow runs them with `npm run` or
`pnpm run`.

| Command | It must | It must not |
| --- | --- | --- |
| `verify` | Check formatting, lint and the repository's own rules | Expect build outputs: it runs without `build` before it, and builds what it needs |
| `build` | Restore and build everything that the test commands use | Leave a needed output where Git does not ignore it, or outside the repository |
| `test` | Run the unit tests and the other fast tests | Build in CI |
| `test:integration` | Run the tests that start a broker, several containers or other processes, or its share of them when there are several shards | Build in CI, or pass when it did not run its share |
| `test:app` | Run the system tests, or its share of them when there are several shards | Build in CI, or pass when it did not run its share |
| `package` | Pack the packages, check them, and copy them to `CI_PACKAGES_DIR`. Only for a library, with `package: true` | Expect the outputs of `build`: it restores and builds by itself |

The first five commands always run, so each of them must exist. One with nothing to do exits with 0.

**What the test jobs get from `build`.** The archive holds every file in the repository that Git
ignores after the build, such as `bin`, `obj` and generated sources, except `node_modules` and `.nx`.
A file that Git does not ignore is not in it. Neither is anything outside the repository: a command
that needs a browser, a trusted certificate or a global tool installs it itself, in the job that uses
it. The NuGet packages folder is cached separately.

**Local runs.** GitHub sets [`CI`](https://docs.github.com/en/actions/reference/workflows-and-actions/variables#default-environment-variables)
to `true`, so a test command can build first on a developer's machine and skip that in CI.

The workflow also reads these files in the root of the repository:

| File | Why |
| --- | --- |
| `.node-version` | The Node.js version to install |
| `global.json` | The .NET SDK version to install |
| `package-lock.json`, for npm | `npm ci --ignore-scripts` runs in every job that runs a command and [needs it](https://docs.npmjs.com/cli/commands/npm-ci/), also when the root has no dependencies |
| `pnpm-lock.yaml`, for pnpm | `pnpm install --frozen-lockfile` runs in every job that runs a command |
| `packageManager` in `package.json`, for pnpm | [`pnpm/action-setup`](https://github.com/pnpm/action-setup#version) takes the pnpm version from it |
| `commitlint.config.mjs`, optional | [Commit message rules](#commit-messages-and-pull-request-titles) |

With npm, no lifecycle script runs on install. With pnpm, the repository's own ones do, such as
`prepare`, because the workflow does not pass
[`--ignore-scripts`](https://pnpm.io/cli/install#--ignore-scripts).

## The caller

The caller is one file, `.github/workflows/ci.yml`. In both examples, `<sha>` stands for the full
commit SHA of a [release of this repository](https://github.com/oxface/workflows/releases) and
`<version>` for its tag, in the form `v1.2.3`. This prints the SHA of a tag:

```sh
gh api repos/oxface/workflows/commits/<version> --jq .sha
```

Keep the comment with the version: Renovate updates a pinned SHA
[only with it](https://docs.renovatebot.com/modules/manager/github-actions/).

### A library, with npm

[Gloaming's caller](https://github.com/oxface/gloaming/blob/main/.github/workflows/ci.yml) has this
form.

```yaml
name: CI

on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
  push:
    branches: [main]

permissions:
  contents: read
  pull-requests: read

jobs:
  ci:
    # Drafts run nothing.
    if: github.event_name == 'push' || !github.event.pull_request.draft
    # A newer push to a pull request cancels its older run. Pushes to main always finish.
    concurrency:
      group: ci-${{ github.event.pull_request.number || github.sha }}
      cancel-in-progress: ${{ github.event_name == 'pull_request' }}
    uses: oxface/workflows/.github/workflows/ci.yml@<sha> # <version>
    with:
      package: true
```

### An application, with pnpm

Only the `with` block differs. An application that uses npm and one shard needs no `with` at all.

```yaml
name: CI

on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
  push:
    branches: [main]

permissions:
  contents: read
  pull-requests: read

jobs:
  ci:
    # Drafts run nothing.
    if: github.event_name == 'push' || !github.event.pull_request.draft
    # A newer push to a pull request cancels its older run. Pushes to main always finish.
    concurrency:
      group: ci-${{ github.event.pull_request.number || github.sha }}
      cancel-in-progress: ${{ github.event_name == 'pull_request' }}
    uses: oxface/workflows/.github/workflows/ci.yml@<sha> # <version>
    with:
      package-manager: pnpm
      app-shards: 3
```

### Why the caller looks like this

- **The draft gate is in the caller** so that a draft reports one skipped check named `ci` and never
  `ci / required`. Inside the shared workflow it would skip `ci / required` itself, and GitHub
  [counts a skipped job as passed](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks#handling-skipped-but-required-checks).
  On a draft the required check therefore waits. `ready_for_review` in the triggers starts the run that
  reports it, so keep it.
- **The concurrency group is in the caller** because it follows from the triggers, which the caller
  owns. GitHub also warns against
  [the same group in a caller and in the workflow it calls](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations#supported-keywords-for-jobs-that-call-a-reusable-workflow).
  It is on the job, because a group on the workflow would include the runs of drafts: a push to a draft,
  which runs nothing, would cancel a run in progress.
- **Each push to `main` has a group of its own**, its commit SHA, so every merge gets a result.
- **`edited` is not a trigger.** GitHub reads a required check
  [from the newest run of a workflow only](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks).
  A run for every edit of the description would replace a finished result and start everything again.
- **Both permissions are needed.** `checks` reads the pull request, and a called workflow
  [cannot raise the permissions that its caller grants](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations#supported-keywords-for-jobs-that-call-a-reusable-workflow).
  With less, the run fails at the start, without any job, and actionlint does not report it.

## Inputs and variables

| Input | Default | Meaning |
| --- | --- | --- |
| `package-manager` | `npm` | Exactly `npm` or `pnpm`, in lower case. Any other value fails before a command runs |
| `package` | `false` | `true` runs the `package` job |
| `app-shards` | `1` | The number of parallel system test jobs, a whole number from 1 to 99 |
| `integration-shards` | `1` | The number of parallel integration test jobs, a whole number from 1 to 99 |

The commands receive these variables:

| Variable | Where | Meaning |
| --- | --- | --- |
| `CI_REPORTS_DIR` | `test`, `test:integration`, `test:app`, `package` | A directory for reports. What a command writes there is kept as an artifact for 7 days, also when the command fails |
| `CI_SHARD_INDEX` | `test:integration`, `test:app` | The number of this shard, counted from 1 |
| `CI_SHARD_TOTAL` | `test:integration`, `test:app` | The number of shards: `integration-shards` in `test:integration`, `app-shards` in `test:app` |
| `CI_PACKAGES_DIR` | `package` | The directory for the finished packages, kept as an artifact for 7 days. The job fails when it is empty |
| `GITHUB_BASE_REF`, `GITHUB_HEAD_REF` | every command | On a pull request, the names of the target and the source branch. [GitHub sets them](https://docs.github.com/en/actions/reference/workflows-and-actions/variables#default-environment-variables) |
| `ASPIRE_CONTAINER_RUNTIME` | every command | `docker` |

- The two directories do not exist yet when a command starts, so it creates the one it writes to.
- The workflow declares no secrets, and the commands receive no GitHub token.
- An `env` block in the caller
  [does not reach the commands](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations#limitations-of-reusable-workflows).
  A setting that a command needs belongs in the command.
- The workflow also sets `DOTNET_NOLOGO`, `DOTNET_CLI_TELEMETRY_OPTOUT` and `PACKAGE_MANAGER` for its own
  steps. Do not read them in a command.

**Selecting tests by change.** The workflow selects nothing: each command decides what it runs. Start
with everything on every run. A command that selects by change follows these rules:

- It compares `HEAD` with `origin/$GITHUB_BASE_REF`. The checkout has the full history. The two
  variables hold branch names, not commit IDs.
- It runs everything on a push, where both variables have no value. It tests for a value that is not
  empty, not for a variable that exists.
- It runs everything on a Release Please pull request, whose `GITHUB_HEAD_REF` starts with
  `release-please--`. That run is the validation of the release.

## Test suites and shards

### A suffix for each suite

The name of a test project selects its suite. The suffix says what the suite starts, not how long it
takes:

| Suffix | The suite starts | Command |
| --- | --- | --- |
| `.Tests` | Nothing, or at most one database container | `test` |
| `.IntegrationTests` | A broker, several containers or other processes | `test:integration` |
| `.SystemTests` | The whole application, often with a browser | `test:app` |

One line then runs a suite, and a new test project needs no change in CI:

```sh
dotnet test --test-modules '**/bin/Debug/net11.0/*.Tests.dll'
dotnet test --test-modules '**/bin/Debug/net11.0/*.IntegrationTests.dll'
dotnet test --test-modules '**/bin/Debug/net11.0/*.SystemTests.dll'
```

- [`--test-modules`](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-mtp#options) runs
  test assemblies that are already built, so it fits the restored build outputs. It needs
  Microsoft.Testing.Platform as the
  [test runner in `global.json`](https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-with-dotnet-test).
- The folder names the build configuration and the target framework. Change both with the build.
- `*.Tests.dll` does not match `App.IntegrationTests.dll`, because the dot is part of the pattern.
- No pattern runs a test project without a known suffix. Add a test that fails for such a project.
- A line that matches no assembly fails. Until a repository has a suite, its command is `exit 0`.

[Gloaming's `package.json`](https://github.com/oxface/gloaming/blob/main/package.json) has the first two
commands with their report options, and
[`test-suite.ts`](https://github.com/oxface/gloaming/blob/main/eng/repository/test-suite.ts) has the
third, with the browser and the certificate it needs. Its
[test strategy](https://github.com/oxface/gloaming/blob/main/tests/STRATEGY.md#suite-suffixes) says
what each suite may start.

### The number of shards

Each shard is a job that runs `test:integration` or `test:app` with its own `CI_SHARD_INDEX`.
`integration-shards` and `app-shards` set the two numbers, each for its own command. The workflow
does not divide the tests; the command does. A command that ignores the two variables runs
everything in every shard. When a suite has several shards, each command must fail if it has no
share or runs no tests.

- `test:integration` can give each shard its own
  [`--test-modules` patterns](#a-suffix-for-each-suite). Together they must match every integration
  test project, so that a new project is not left out.
- Playwright's test runner, for example, takes
  [`--shard=$CI_SHARD_INDEX/$CI_SHARD_TOTAL`](https://playwright.dev/docs/test-sharding).

Choose each number from a measured run:

1. Run with one shard. From the `ci / integration` or `ci / system tests` job, take the minutes of
   its test step, `Test with containers on Docker` or `Test the application` (*T*), and of all other
   steps together (*S*). If one shard does not finish within the limit of 60 minutes, start with
   more and add up their test steps.
2. With *N* shards, a job takes about *S + T / N* minutes, and all of them together *N × S + T*.
3. Take the smallest *N* that brings a job under the time you accept for a pull request, with room to
   spare.
4. Measure again. Shards can take different times, and the slowest takes at least as long as the
   longest test or project that runs as a unit.

### The job names

These are the names that [`gh pr checks`](https://cli.github.com/manual/gh_pr_checks) lists. With one
shard, the integration tests and the system tests have no number:

```text
ci / checks
ci / build
ci / test
ci / integration
ci / system tests
ci / package
ci / required
```

With `integration-shards: 2`, two jobs take the place of `ci / integration`:

```text
ci / integration (1)
ci / integration (2)
```

With `app-shards: 3`, three jobs take the place of `ci / system tests`:

```text
ci / system tests (1)
ci / system tests (2)
ci / system tests (3)
```

`ci / package` is listed as skipped when `package` is off.

## Repository settings

- **Require only `ci / required`.** Add it to the ruleset of `main` as a
  [required status check](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-status-checks-to-pass-before-merging),
  with GitHub Actions as its source. It covers every other job, so a new job or another number of
  shards changes no setting. Do not require `ci`: that is the name of the skipped check of a draft.
- **Pin actions to a commit.** Turn on
  [Require actions to be pinned to a full-length commit SHA](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository).
  The shared workflow pins every action it uses. The setting does not cover reusable workflows, so pin
  this one yourself, as in the examples.
- **Allowed actions.** A repository that
  [allows only selected actions and reusable workflows](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#allowing-select-actions-and-reusable-workflows-to-run)
  allows `oxface/workflows/.github/workflows/ci.yml@*` and the actions that
  [`ci.yml`](../.github/workflows/ci.yml) uses.
- **Dependabot alerts.** Keep the dependency graph and
  [Dependabot alerts](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-alerts)
  on. Renovate opens security fixes from them
  ([what they cover](renovate.md#security-and-urgent-fixes)).

## Commit messages and pull request titles

`checks` holds both to [Conventional Commits](https://www.conventionalcommits.org/):

- [`action-semantic-pull-request`](https://github.com/amannn/action-semantic-pull-request) checks the
  title of a pull request. A repository can
  [use the title as the message of a squash merge](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/configuring-commit-squashing-for-pull-requests).
- [commitlint](https://commitlint.js.org/) checks the commits of a pull request, and on `main` the
  commits of the push. It reads the first 100, merge commits included. By default it passes the
  messages that Git and GitHub write for merges and reverts.

An edit of the title starts no run. After you correct a title, rerun `checks`: it reads the current one.

**Which commitlint runs.** When `node_modules/.bin/commitlint` exists after the install, the workflow runs
it and downloads no other version. That is the case when the root `package.json` has `@commitlint/cli` or
`commitlint`. With npm workspaces it is also the case when only a member has one of them, because npm puts
the command in the root. Otherwise the workflow runs commitlint 19 from the image of
[`commitlint-github-action`](https://github.com/wagoid/commitlint-github-action) 6.2.1, which brings the usual
shared configurations.

- Install `@commitlint/cli` together with any configuration package, in the same version. commitlint 19
  fails on a configuration with newer rules, such as `@commitlint/config-conventional` 21.3.0.
- With your own commitlint, use version 19 or newer, and install every configuration and plugin that
  your configuration names. Without a `commitlint.config.mjs`, install `@commitlint/config-conventional`.

commitlint reads `commitlint.config.mjs` in the root and uses
[`@commitlint/config-conventional`](https://github.com/conventional-changelog/commitlint/tree/master/%40commitlint/config-conventional)
when there is none. That configuration limits the first line to 100 characters. The title check has no
limit, so a long title can pass on the pull request and fail on `main`. This configuration turns the
limit off:

```js
export default {
  extends: ["@commitlint/config-conventional"],
  rules: { "header-max-length": [0] },
};
```

## Renovate

This repository also holds a [Renovate](https://docs.renovatebot.com/) preset. Extend it in
`.github/renovate.json` and add only the groups that are your own:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>oxface/workflows"]
}
```

[The Renovate guide](renovate.md) has the policy, the groups in the preset and the steps to adopt it.
The preset and the workflow do not depend on each other.

## What stays in each repository

- **The release.** It depends on what the repository ships and where.
- **Time budgets.** How long a run may take follows from the repository's tests. The limits of the jobs
  only stop a run that hangs.
- **Runs on a schedule.** A check that is too slow for every pull request gets a workflow of its own.
- **Git hooks.** They serve the people who commit. CI does not read them or rely on them.
- **Instructions for agents.** They describe how work is done in one repository. The commands are the
  same for agents, people and CI.

The workflow runs only the root commands. It neither needs nor looks for a task runner, a hook manager
or a test planner behind them.

Four principles carry over to every release workflow:

1. **Tag first.** The tag names the commit that is released, before anything is built.
2. **Build from the tag.** Check out the tag, and publish exactly the files that were built and checked
   from it.
3. **Wait for a person before anything irreversible.** An
   [environment with required reviewers](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments#required-reviewers)
   does that for the job that publishes.
4. **Announce last.** Publish the GitHub release only after the files are available.

[Gloaming's release workflow](https://github.com/oxface/gloaming/blob/main/.github/workflows/release.yml)
is an example for NuGet packages.

A release pull request must pass `ci / required` like any other. When a workflow opens it with
`GITHUB_TOKEN`, GitHub starts its runs only after someone with write access
[approves them](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs).
The repository must also
[allow GitHub Actions to create pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository).
Release Please must open it ready for review, because a draft runs nothing.

## Adopting it step by step

1. **The commands.** Add [the commands and files](#the-commands-a-repository-provides), and run the
   commands in a fresh clone. The old workflow can call them too.
2. **The caller, beside the old workflow.** Give it a file name that is free. Its concurrency group must
   differ from the old one's, because
   [a group spans the whole repository](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#concurrency).
   Compare both on a few pull requests, and [choose the number of shards](#the-number-of-shards).
3. **The required check.** Require `ci / required` in place of the old checks. GitHub accepts a check as
   required only when it
   [has passed in the last seven days](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks).
   A pull request that has no run of the caller yet gets one from its next push, or when it is closed and
   reopened.
4. **The old files.** Delete the old workflow, and the scripts and actions that only it used.

The order of the last two steps matters: a check that is still required but that no workflow reports
blocks every merge.

## Moving to a new version

Renovate proposes each release as a pull request of its own
([the policy](renovate.md#the-policy-the-preset-sets)). Without Renovate, change the SHA and the comment
together. That pull request already runs the new version, so its `ci / required` is the test.

A new major version means that a caller must change something. Its
[release notes](https://github.com/oxface/workflows/releases) say what, and the
[README](../README.md#releases) says what counts as such a change.

### From 2.x to 3.0.0

The commit messages are checked with the repository's own commitlint when it has one
([how the workflow decides](#commit-messages-and-pull-request-titles)). A caller without one changes only the
pin. So does a caller with one, unless one of these applies:

| The repository's own commitlint | What the repository changes |
| --- | --- |
| Its configuration names a package that is not installed, which the old check brought | It installs that package |
| It has no `commitlint.config.mjs`, and `@commitlint/config-conventional` is not installed | It installs that package, in the version of its commitlint |
| It is older than 19 | It updates commitlint to 19 or newer |

### From 1.0.0 to 2.0.0

A caller of `ci.yml` changes only the pin, unless one of these applies:

| 2.0.0 | What the repository changes |
| --- | --- |
| The check `ci / app (1)` is named `ci / system tests` | A ruleset that requires the old name requires `ci / required` instead |
| `NX_BASE` and `NX_HEAD` are no longer set | A command that reads them reads `GITHUB_BASE_REF` and `GITHUB_HEAD_REF`, which are branch names, and [decides itself when to run everything](#inputs-and-variables) |
| `NX_DAEMON` and `NX_NO_CLOUD` are no longer set | A repository that wants the Nx daemon or Nx Cloud off sets that itself |
| The reusable `release.yml` and `nightly.yml` and the action `nuget-publish` are gone | A caller moves those steps into its own workflow first. With `release.yml` go its outputs and the variable `CI_RELEASE_VERSION` |

The inputs of `ci.yml`, the permissions and the check `ci / required` are the same in both versions.
