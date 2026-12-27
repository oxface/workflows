# Adopting the shared CI shape

Gloaming validates through the reusable workflow of this repository. Umbrine does not use
it yet and adopts it on its own card. This page gives the shape, the commands each repository provides, a caller
per repository, and what happens to every workflow and job that Umbrine has on `origin/main` today.

| File | What it is |
| --- | --- |
| `.github/workflows/ci.yml` | Reusable validation: `checks`, `build`, `test`, `integration`, `app`, `package`, and the aggregate `required` |

## The shape

- **Jobs.** `checks` (pull request title, commit messages, then `run verify`), `build` (`run build`, once), `test`,
  `integration` and `app` (each restores the build and runs its command), `package` (only with `package: true`),
  and `required`, which passes only when every other job passed. `required` is the one check a ruleset names. On a
  caller job called `ci` it is reported as **`ci / required`**, so adding or renaming a job never changes a ruleset.
- **Triggers.** Pull requests that are ready for review, and every push to `main`. A draft runs nothing: the caller
  job is skipped, so the run reports one skipped check named `ci` and never `ci / required`; the ruleset therefore
  sees no result for that head until the pull request is ready. Editing a pull request starts no run, so callers leave
  `edited` out of the trigger: GitHub
  [evaluates only the latest check suite of a workflow](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks),
  and a run that an edit starts and the caller job skips would hide a passed `ci / required` and block the merge. After
  correcting a title that failed `checks`, rerun the failed jobs; they read the current title.
- **Cancelling.** A newer run of the same pull request cancels the older one. Runs of pushes to `main` are never
  cancelled, so every merge gets its own verdict (XP-02). The concurrency group sits on the caller job, not the
  workflow, so a skipped event (a draft push) never cancels a run in progress.
- **Scope.** Each command decides what it runs; the workflow sets no variable for it. A command that selects by change
  can read `GITHUB_BASE_REF` and `GITHUB_HEAD_REF`, which
  [GitHub sets](https://docs.github.com/en/actions/reference/workflows-and-actions/variables#default-environment-variables)
  for a pull request. They are the names of the target and source branch, not commit IDs. On a push they are empty, so
  the command tests for a value that is not empty. The checkout has the full history, so it can compare `HEAD` with
  `origin/$GITHUB_BASE_REF`. It must run everything on a push to `main` and on a Release Please pull request, which has
  both names too: its `GITHUB_HEAD_REF` starts with `release-please--`. That makes the release pull request's run the
  release validation.
- **Build once.** `build` archives everything the build wrote that Git ignores (`bin`, `obj`, generated files),
  except `node_modules` and `.nx`, and the test jobs extract it before their command. The NuGet packages folder is
  cached by the build and restored by the test jobs. Test commands therefore do not build (CI-102).
- **System tests** run in `app`, on pull requests and on `main`. On a caller job called `ci` it is reported as
  `ci / system tests`; with more than one shard the shard number follows, as in `ci / system tests (2)`.
- **Release.** Release Please keeps a release pull request open. Its CI run, under the same required check, is the
  validation; merging it is the decision to publish. The release workflow is each repository's own.
- **Environment.** Every job sets `ASPIRE_CONTAINER_RUNTIME=docker`: Docker is the only container runtime the callers
  use (CI-101). Runners are `ubuntu-latest`; a label cannot pin an image build.

## Repository commands

CI calls only these scripts of the root `package.json`, with `npm run` or `pnpm run` (input `package-manager`;
any value but exactly `npm` or `pnpm` fails before a command runs, and `ci / required` fails with it).
Every repository provides the commands of the jobs it runs; a command with nothing to do exits 0.

| Command | Job | What it must do |
| --- | --- | --- |
| `verify` | `checks` | Formatting, lint and repository rules. Runs without `build` before it; may build what it needs |
| `build` | `build` | Restore and build everything the test commands use, once |
| `test` | `test` | Unit and other fast tests, without building |
| `test:integration` | `integration` | Tests that start containers on Docker, without building |
| `test:app` | `app` | The application end to end: Wholesale in Gloaming, browser journeys in Umbrine. Without building |
| `package` | `package` | Pack, check the package set and smoke-test it. Only where `package: true` |

Environment the workflow provides to the commands:

| Variable | When | Meaning |
| --- | --- | --- |
| `CI_REPORTS_DIR` | test jobs, `package` | Directory for reports; retained for 7 days when not empty |
| `CI_SHARD_INDEX`, `CI_SHARD_TOTAL` | `app` | This job's shard (from 1) and the number of shards (input `app-shards`, 1 by default; more shards finish sooner but cost more minutes) |
| `CI_PACKAGES_DIR` | `package` | Where the command writes the `.nupkg` and `.snupkg` files; uploaded as an artifact |
| `ASPIRE_CONTAINER_RUNTIME` | every job | `docker` |

Not commands: the pull request title is checked by
[`amannn/action-semantic-pull-request`](https://github.com/amannn/action-semantic-pull-request), and commit
messages by [`wagoid/commitlint-github-action`](https://github.com/wagoid/commitlint-github-action), which reads the
repository's root `commitlint.config.mjs` and falls back to `@commitlint/config-conventional` when there is none.

## Callers

Callers pin a release of this repository by its full commit SHA, with the version in a comment
(`@<sha> # vX.Y.Z`). The comment lets Renovate propose the next release; it never updates a bare SHA. Every caller
grants the permissions the reusable jobs ask for; a caller that grants less fails at start-up.

### Gloaming

`.github/workflows/ci.yml`:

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
    # Per job, so that a skipped event never cancels a run. Pushes to main always finish.
    concurrency:
      group: ci-${{ github.event.pull_request.number || github.sha }}
      cancel-in-progress: ${{ github.event_name == 'pull_request' }}
    uses: oxface/workflows/.github/workflows/ci.yml@<sha> # vX.Y.Z
    with:
      package: true
```

### Umbrine

`.github/workflows/ci.yml` is Gloaming's caller with a different `with`:

```yaml
    uses: oxface/workflows/.github/workflows/ci.yml@<sha> # vX.Y.Z
    with:
      package-manager: pnpm
      # A starting value; the adoption card sets it from the measured browser time.
      app-shards: 2
```

## Commit IDs: SHA-1 and SHA-256

A SHA-256 repository has commit IDs of 64 hexadecimal characters; Gloaming's and Umbrine's have 40. The shared
workflow is written for both: no step parses a commit ID.

Not run on a SHA-256 repository: the two lint actions. Run a one-job workflow
that checks out and reads a 64-character `HEAD` before adding a caller to such a repository.

## Settings each repository changes with its caller

- The `main` ruleset requires `ci / required` (in Umbrine today: `Repository integrity`), bound to the GitHub Actions
  app.
- Actions setting `sha_pinning_required: true`, which replaces the pin test listed below.
- With a Release Please workflow: permission for the workflow token to create pull requests.

## Umbrine: what happens to each workflow and job

| Today (`origin/main`) | New shape | Disposition |
| --- | --- | --- |
| `ci.yml`, pull request types without `edited`, push to `main`, `workflow_dispatch` | CI caller | Kept, with Gloaming's shape; `workflow_dispatch` goes with the lockfile workflow (below) |
| `ci.yml` job `repository` (deferred name for drafts) | `required` and the caller's draft gate | Replaced by `re-actors/alls-green` |
| `validation.yml` (reusable job graph) | Reusable `ci.yml` | Replaced |
| `ci-plan.yml` and `eng/repository/ci/plan.mjs`, `selection.mjs` (path planner, `nrwl/nx-set-shas`) | `GITHUB_BASE_REF`, read by the commands | Replaced: each command runs `nx affected` against the base branch on a pull request; `main` and the release pull request run everything |
| `validation.yml` job `verify` and `ci/verify.mjs` (reconciles plan, job results and browser reports) | `required`, and `test:app` | Replaced: alls-green checks job results; `test:app` must fail when a selected journey did not run, the guarantee `verify.mjs` gives today |
| `ci-release-build.yml` (Release build archived by path) | `build` | Replaced by the shared archive of ignored build outputs |
| `repository-checks.yml`: Prettier, CSharpier, oxlint, `version:check`, Roslyn style, `generate:api:check`, `ci:web`, `check:e2e` | `checks`, `run verify` | Moved into a repository command; `test:affected --backend-only` moves to `test` and `test:integration` |
| `repository-checks.yml`: commitlint on PR commits (no title check) | `checks` | Replaced by the two Marketplace actions; the root `commitlint.config.mjs` stays and is read by the action |
| `validation.yml` job `tests` (`test:repository`) | `run verify` | Moved into a repository command |
| `ci-browsers.yml` (matrix from the planner) | `app` with `app-shards` | Replaced: `test:app` shards with `CI_SHARD_INDEX` and `CI_SHARD_TOTAL` (Playwright `--shard`) |
| `.github/actions/setup` (Node, .NET, pnpm, locked restore) | Setup steps of the reusable workflow | Replaced; `dotnet restore --locked-mode` moves into `run build` |
| `.github/actions/release-build` (artifact restore, certificate trust, Aspire runtime) | Build archive, `run test:app` | Replaced for the artifact; certificate trust and Aspire preparation move into the commands that need them |
| `extended-validation.yml`: job `coverage` (looks up a verified night and skips), `validation`, and the `Extended validation` gate | The repository's own nightly workflow | Kept as nightly, one job running `test:extended`; the browser suite moves to `test:app`, which runs it in full on every push to `main`; the lookup and the gate are deleted: the repository is public, so a repeated night costs no money, and nothing requires the nightly check |
| `performance.yml` (k6 profile on dispatch) | Manual dispatch of that nightly workflow | Replaced: dispatch `test:performance:smoke`, `baseline` or `steady` |
| `release.yml` jobs `release-please`, `select` | The repository's own `release.yml` | Kept |
| `release.yml` `select`: validated-run lookup (lines 95-119) | Required check on the release pull request | Deleted: the release pull request's run (everything, on a `release-please--` branch) is the validation, and the ruleset does not let it merge without `ci / required`. Remove `draft-pull-request` from `release-please-config.json`, because a draft runs nothing |
| `release.yml` job `announce` | The repository's own `release.yml` | Kept |
| `nuget-lockfiles.yml` (Dependabot lock repair on `pull_request_target`, then dispatches CI) | Renovate | Deleted with `eng/repository/nuget-locks/`: Renovate refreshes `packages.lock.json` itself ([renovate.md](renovate.md#lock-files)) |
| `eng/repository/workflows/action-pins.test.mjs` | Setting `sha_pinning_required` | Replaced by the repository setting |
| `eng/repository/workflows/validation-workflow.test.mjs`, `release-workflow.test.mjs`, and the tests of the deleted `ci/*.mjs` | Nothing | Deleted with the YAML and scripts they test |
| `eng/repository/workflows/dependabot-gloaming.test.mjs`, `.github/dependabot.yml` | Renovate preset | Replaced by `.github/renovate.json`, which extends the preset, where the `Gloaming.*` rule lives ([renovate.md](renovate.md)) |
| `runs-on: ubuntu-26.04` | `ubuntu-latest` | Replaced (CI-101: a label does not pin an image) |

## Commands each repository adds or changes

### Umbrine (`pnpm`)

| Command | Today | Change |
| --- | --- | --- |
| `build` | `build:dotnet`, `generate:api`, `build:web` | Restore with `--locked-mode`; build everything the tests use |
| `test` | `run-suites.mjs backend` | Affected on ordinary pull requests, full on `main` and release pull requests; no build |
| `test:integration` | `run-suites.mjs integration` | Affected on ordinary pull requests, full on `main` and release pull requests; no build |
| `test:app` | `test:e2e`, `ci:browser` | Add: affected journeys, sharded by `CI_SHARD_INDEX` and `CI_SHARD_TOTAL`; certificate trust, Aspire runtime, Chromium |
| `verify` | `format:check`, `lint`, `version:check`, `generate:api:check`, `check:e2e`, `test:repository`, `ci:web` | Add as one command |
| `test:extended` | `extended-validation.yml` | Add: performance, and coverage once it exists. The full browser suite runs in `test:app`, the offline evaluations in `test` |
| `ci:plan`, `ci:verify`, `ci:browser`, `ci:web` | planner scripts | Delete with the planner; keep what `test:app` and `verify` reuse |
