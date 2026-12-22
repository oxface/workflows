# Adopting the shared CI shape

Gloaming, Umbrine and FullParty validate, run nightly suites and release through the reusable workflows of this
repository. This page gives the shape, the commands each repository provides, a caller per repository, and what
happens to every workflow and job that Gloaming and Umbrine have on `origin/main` today. Adoption is one card per
repository.

| File | What it is |
| --- | --- |
| `.github/workflows/ci.yml` | Reusable validation: `checks`, `build`, `test`, `integration`, `app`, `package`, and the aggregate `required` |
| `.github/workflows/nightly.yml` | Reusable nightly: builds, then runs one slow command (`test:extended` by default) |
| `.github/workflows/release.yml` | Reusable release: Release Please, tag selection, and packing the tagged source |
| `.github/actions/nuget-publish` | Composite action: pushes packages to nuget.org with trusted publishing, from the caller's own job |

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
- **Scope.** On an ordinary pull request the workflow sets `NX_BASE` to the pull request's base commit and `NX_HEAD`
  to the commit under test, and each command runs what Nx finds affected. On a push to `main` and on a Release
  Please pull request (`release-please--` branch) `NX_BASE` is empty, and each command runs everything. That makes
  the release pull request's run the release validation.
- **Build once.** `build` archives everything the build wrote that Git ignores (`bin`, `obj`, generated files),
  except `node_modules` and `.nx`, and the test jobs extract it before their command. The NuGet packages folder is
  cached by the build and restored by the test jobs. Test commands therefore do not build (CI-102).
- **Nightly.** The slow suites (system tests at full scope, coverage, performance) run on a schedule, not on pull
  requests.
- **Release.** Release Please keeps a release pull request open. Its CI run, under the same required check, is the
  validation; merging it is the decision to publish. The release workflow then tags, packs the tagged source when
  the repository ships packages, and the caller publishes with nuget.org trusted publishing (OIDC) and publishes the
  draft GitHub Release. This is Gloaming's current contract, kept. The reusable release workflow runs one release at
  a time and never cancels a running one (concurrency group `release-<repository>`), so callers set no concurrency.
- **Environment.** Every job sets `ASPIRE_CONTAINER_RUNTIME=docker`: Docker is the only container runtime in the three
  repositories (CI-101). Runners are `ubuntu-latest`; a label cannot pin an image build.

## Repository commands

CI calls only these scripts of the root `package.json`, with `npm run` or `pnpm run` (input `package-manager`).
Every repository provides all of them; a command with nothing to do exits 0.

| Command | Job | What it must do |
| --- | --- | --- |
| `verify` | `checks` | Formatting, lint and repository rules. Runs without `build` before it; may build what it needs |
| `build` | `build` | Restore and build everything the test commands use, once |
| `test` | `test` | Unit and other fast tests, without building |
| `test:integration` | `integration` | Tests that start containers on Docker, without building |
| `test:app` | `app` | The application end to end: Wholesale in Gloaming, browser journeys in Umbrine. Without building |
| `package` | `package` | Pack, check the package set and smoke-test it. Only where `package: true` |
| `test:extended` | nightly | The slow suites. `build` has run before it |

Environment the workflows provide to the commands:

| Variable | When | Meaning |
| --- | --- | --- |
| `NX_BASE`, `NX_HEAD` | every CI job | Nx reads both natively. Empty `NX_BASE` means run everything; set means run what is affected between them |
| `CI_REPORTS_DIR` | test jobs, `package`, nightly | Directory for reports; retained for 7 days when not empty |
| `CI_SHARD_INDEX`, `CI_SHARD_TOTAL` | `app` | This job's shard (from 1) and the number of shards (input `app-shards`) |
| `CI_PACKAGES_DIR` | `package` | Where the command writes the `.nupkg` and `.snupkg` files; uploaded as an artifact |
| `CI_RELEASE_VERSION` | `package` in a release | The version the tag names; the command fails if the committed version differs |
| `ASPIRE_CONTAINER_RUNTIME` | every job | `docker` |

Not commands: the pull request title is checked by
[`amannn/action-semantic-pull-request`](https://github.com/amannn/action-semantic-pull-request), and commit
messages by [`wagoid/commitlint-github-action`](https://github.com/wagoid/commitlint-github-action), which reads the
repository's root `commitlint.config.mjs` and falls back to `@commitlint/config-conventional` when there is none.

## Callers

Callers pin this repository by full commit SHA, like any other action. Every caller grants the permissions the
reusable jobs ask for; a caller that grants less fails at start-up.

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
    uses: oxface/workflows/.github/workflows/ci.yml@<sha>
    with:
      package: true
```

`.github/workflows/nightly.yml`:

```yaml
name: Nightly
on:
  schedule:
    - cron: '23 3 * * *'
  workflow_dispatch:
    inputs:
      target:
        description: Repository command to run, for example perf:messaging
        type: string
        default: test:extended
permissions:
  contents: read
jobs:
  nightly:
    uses: oxface/workflows/.github/workflows/nightly.yml@<sha>
    with:
      target: ${{ inputs.target || 'test:extended' }}
```

`.github/workflows/release.yml` keeps its file name, so the nuget.org trusted publishing policy, which names
`release.yml`, still matches:

```yaml
name: Release
on:
  push:
    branches: [main]
  workflow_dispatch:
    inputs:
      tag:
        description: Recovery only. Publish an existing release tag (gloaming-vX.Y.Z).
        type: string
        required: true
permissions:
  contents: read
jobs:
  release:
    permissions:
      contents: write
      issues: write
      pull-requests: write
    uses: oxface/workflows/.github/workflows/release.yml@<sha>
    with:
      package: true
      tag: ${{ inputs.tag }}
    secrets:
      release-please-token: ${{ secrets.RELEASE_PLEASE_TOKEN }}

  # Here, not in the reusable workflow: nuget.org checks that the token's job_workflow_ref names this file.
  publish:
    needs: release
    if: needs.release.outputs.packages-artifact-id != ''
    runs-on: ubuntu-latest
    timeout-minutes: 20
    environment: nuget
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: oxface/workflows/.github/actions/nuget-publish@<sha>
        with:
          artifact-id: ${{ needs.release.outputs.packages-artifact-id }}
          user: ${{ vars.NUGET_USER }}

  announce:
    needs: [release, publish]
    if: ${{ !cancelled() && needs.release.outputs.tag != '' }}
    runs-on: ubuntu-latest
    timeout-minutes: 5
    permissions:
      contents: write
    steps:
      - name: Publish the draft release once its packages are on nuget.org
        env:
          GH_TOKEN: ${{ github.token }}
          PUBLISHED: ${{ needs.publish.result }}
          TAG: ${{ needs.release.outputs.tag }}
        run: |
          test "$PUBLISHED" = success
          gh release edit "$TAG" --repo "$GITHUB_REPOSITORY" --draft=false --latest
```

### Umbrine

`.github/workflows/ci.yml` is Gloaming's caller with a different `with`:

```yaml
    uses: oxface/workflows/.github/workflows/ci.yml@<sha>
    with:
      package-manager: pnpm
      # A starting value; the adoption card sets it from the measured browser time.
      app-shards: 2
```

`.github/workflows/nightly.yml` is Gloaming's with `package-manager: pnpm` and the schedule `'23 4 * * *'`; a manual
dispatch with `target: test:performance:baseline` replaces `performance.yml`.

`.github/workflows/release.yml` has no package and no publish job:

```yaml
jobs:
  release:
    permissions:
      contents: write
      issues: write
      pull-requests: write
    uses: oxface/workflows/.github/workflows/release.yml@<sha>
    with:
      package-manager: pnpm
      tag: ${{ inputs.tag }}
    secrets:
      release-please-token: ${{ secrets.RELEASE_PLEASE_TOKEN }}

  announce:
    needs: release
    if: needs.release.outputs.tag != ''
    runs-on: ubuntu-latest
    timeout-minutes: 5
    permissions:
      contents: write
    steps:
      - name: Publish the draft release
        env:
          GH_TOKEN: ${{ github.token }}
          TAG: ${{ needs.release.outputs.tag }}
        run: gh release edit "$TAG" --repo "$GITHUB_REPOSITORY" --draft=false --latest
```

### FullParty

FullParty has no workflow yet. When its code hold lifts, its CI caller is Gloaming's with the `with` block that fits
its stack (no `package`; `package-manager` and `app-shards` as for Umbrine if it uses pnpm and browser journeys). It
adds the nightly and release callers when it has slow suites and a first release. FullParty is private and pays for
its minutes: drafts run nothing, pull requests test only what is affected, superseded pull request runs are
cancelled, and `app-shards` trades minutes for wall time, so keep it at 1 until the browser suite is slow.

## Commit IDs: SHA-1 and SHA-256

FullParty's objects are SHA-256, so its commit IDs have 64 hexadecimal characters; Gloaming's and Umbrine's have 40.
Both of today's release workflows accept only 40 (XP-04). In this repository:

- The release `select` job accepts a tagged commit of 40 or 64 hexadecimal characters.
- The release `package` job checks out by tag name and compares `git rev-parse HEAD` with the selected commit, so
  nothing passes a commit ID to `actions/checkout`. Its v7.0.1 accepts either length anyway
  (`src/input-helper.ts`: `/^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$/`).
- No other step parses a commit ID. `NX_BASE` and `NX_HEAD` pass through to Git.

Not run on a SHA-256 repository: Release Please, the two lint actions, and `nx affected`. FullParty's adoption card
runs XP-04's pilot (a one-job workflow that checks out and reads a 64-character `HEAD`) before it adds a caller.

## Settings each repository changes with its caller

- The `main` ruleset requires `ci / required` (today: `Repository integrity`), bound to the GitHub Actions app.
- Actions setting `sha_pinning_required: true`, which replaces the pin tests listed below.
- FullParty only: a `main` ruleset, and permission for the workflow token to create pull requests (Release Please).

## Gloaming: what happens to each workflow and job

| Today (`origin/main`) | New shape | Disposition |
| --- | --- | --- |
| `ci.yml`, triggers `opened`, `reopened`, `synchronize`, `edited`, `ready_for_review`, `converted_to_draft` and push to `main` | CI caller | Kept, reshaped: drafts skip at the caller job; `converted_to_draft` dropped (a draft runs nothing) and `edited` dropped (next row) |
| `ci.yml`, `edited` reruns the whole workflow for any edit (CI-03) | No `edited` trigger | Deleted: a run skipped for an edit would hide a passed `ci / required` |
| `ci.yml`, workflow concurrency `ci-required-<ref>`, cancel always (XP-02) | Caller job concurrency | Replaced: grouped by pull request or commit; `main` runs never cancelled |
| `ci.yml` job `checks`: CSharpier, `dotnet format style` and `analyzers`, solution build, tooling check | `checks`, `run verify` | Moved into a repository command; the solution build moves to `build` |
| `ci.yml` job `checks`: commitlint on PR commits, PR title in two forms, pushed commit | `checks` | Replaced by Marketplace actions (`wagoid/commitlint-github-action`, `amannn/action-semantic-pull-request`). Move `eng/repository/commitlint.config.mjs` to the root so its two relaxed rules still apply |
| `ci.yml` job `tests`: 131 Nx builds, then Fast and Library tests (CI-102) | `build`, then `test` and `integration` | Replaced: one build, then tests without building, in two parallel jobs |
| `ci.yml` job `packages` (calls `nuget-packages.yml`) | `package` | Moved into a repository command |
| `ci.yml` job `wholesale`, on `release-please--` heads only | `app` | Kept as a job: runs Wholesale when affected, on every `main` push and in full on the release pull request |
| `ci.yml` job `repository` (`Repository integrity`), deferred name for drafts | `required` (alls-green) and the caller's draft gate | Replaced by `re-actors/alls-green`; the deferred name is gone because a skipped caller job never reports `ci / required` |
| `nightly.yml`: Wholesale at 03:23, performance on dispatch | Nightly caller | Kept: Wholesale moves to `app`, which runs it in full on every `main` push; the nightly runs `test:extended` (performance, and coverage once it exists), and a dispatch runs another command |
| `wholesale.yml` (reusable): Aspire CLI, dev certificate trust, Chromium, `test:wholesale`, performance | `app` job, `run test:app` | Moved into a repository command; the runtime variable now comes from the workflow |
| `nuget-packages.yml` (reusable): pack, exact package set, PostgreSQL service, PackageSmoke, version check | `package` job, `run package` | Moved into a repository command, including the version check (`CI_RELEASE_VERSION`). The PostgreSQL service becomes a container the command starts |
| `release.yml` job `release-please` | Reusable `release.yml` | Kept, shared (Release Please action v5.0.3) |
| `release.yml` job `select` (`eng/release/release.sh select`, 40-character IDs only) | Reusable `select` | Replaced: same rules (stable tag, lightweight tag of a commit on `main`), 40 or 64 characters |
| `release.yml` job `nuget` (packs the tag) | Reusable `package` | Kept, shared; checks out by tag |
| `release.yml` job `publish-nuget` (OIDC, environment `nuget`) | Caller `publish` with `nuget-publish` | Kept in the caller: nuget.org trusted publishing accepts only the publishing repository's workflow file |
| `release.yml` job `announce` (`release.sh announce`) | Caller `announce` | Kept in the caller, two lines; `release.sh` and `release.test.ts` (173 lines) are deleted |
| `eng/repository/release-workflow.test.ts` (469 lines, CI-05): job order, literal `if` strings, the expression stand-in, the gate simulation | Nothing | Deleted: the YAML it pins is no longer in Gloaming, and there is no gate to simulate. actionlint checks this repository's workflows |
| `release-workflow.test.ts`: action SHA pins | Setting `sha_pinning_required` | Replaced by the repository setting |
| `release-workflow.test.ts`: image digest rule for workflows and tests | `run verify` | Kept for the images tests start; the workflow half goes with the PostgreSQL service |
| `release-workflow.test.ts`: exact package set and publish shell cases | `run package` | Moved with the package-set check into the command and its own tests |
| `eng/repository/pull-request-title.test.ts` (102 lines) | `amannn/action-semantic-pull-request` | Deleted: the action checks the title; the `edited` assertion goes with the old trigger |
| `test-suites.test.ts`, `references.test.ts` and `check-references.ts` | `run verify` | Kept as repository rules; the `lychee` decision (D3) and the Nx spike (CI-06) are other cards |
| `.github/dependabot.yml` | Renovate preset | Replaced by `.github/renovate.json`, which extends the preset ([renovate.md](renovate.md)) |

## Umbrine: what happens to each workflow and job

| Today (`origin/main`) | New shape | Disposition |
| --- | --- | --- |
| `ci.yml`, pull request types without `edited`, push to `main`, `workflow_dispatch` | CI caller | Kept, reshaped like Gloaming's; `workflow_dispatch` goes with the lockfile workflow (below) |
| `ci.yml` job `repository` (deferred name for drafts) | `required` and the caller's draft gate | Replaced by `re-actors/alls-green` |
| `validation.yml` (reusable job graph) | Reusable `ci.yml` | Replaced |
| `ci-plan.yml` and `eng/repository/ci/plan.mjs`, `selection.mjs` (path planner, `nrwl/nx-set-shas`) | `NX_BASE` and `NX_HEAD` | Replaced: each command runs `nx affected` when `NX_BASE` is set; `main` and the release pull request run everything |
| `validation.yml` job `verify` and `ci/verify.mjs` (reconciles plan, job results and browser reports) | `required`, and `test:app` | Replaced: alls-green checks job results; `test:app` must fail when a selected journey did not run, the guarantee `verify.mjs` gives today |
| `ci-release-build.yml` (Release build archived by path) | `build` | Replaced by the shared archive of ignored build outputs |
| `repository-checks.yml`: Prettier, CSharpier, oxlint, `version:check`, Roslyn style, `generate:api:check`, `ci:web`, `check:e2e` | `checks`, `run verify` | Moved into a repository command; `test:affected --backend-only` moves to `test` and `test:integration` |
| `repository-checks.yml`: commitlint on PR commits (no title check) | `checks` | Replaced by the two Marketplace actions; the root `commitlint.config.mjs` stays and is read by the action |
| `validation.yml` job `tests` (`test:repository`) | `run verify` | Moved into a repository command |
| `ci-browsers.yml` (matrix from the planner) | `app` with `app-shards` | Replaced: `test:app` shards with `CI_SHARD_INDEX` and `CI_SHARD_TOTAL` (Playwright `--shard`) |
| `.github/actions/setup` (Node, .NET, pnpm, locked restore) | Setup steps of the reusable workflows | Replaced; `dotnet restore --locked-mode` moves into `run build` |
| `.github/actions/release-build` (artifact restore, certificate trust, Aspire runtime) | Build archive, `run test:app` | Replaced for the artifact; certificate trust and Aspire preparation move into the commands that need them |
| `extended-validation.yml`: job `coverage` (looks up a verified night and skips), `validation`, and the `Extended validation` gate | Nightly caller | Kept as nightly, one job running `test:extended`; the lookup and the gate are deleted: the repository is public, so a repeated night costs no money, and nothing requires the nightly check |
| `performance.yml` (k6 profile on dispatch) | Nightly dispatch with `target` | Replaced: dispatch `test:performance:smoke`, `baseline` or `steady` |
| `release.yml` jobs `release-please`, `select` | Reusable `release.yml` | Kept, shared |
| `release.yml` `select`: validated-run lookup (lines 95-119) | Required check on the release pull request | Deleted: the release pull request's run (everything, on a `release-please--` branch) is the validation, and the ruleset does not let it merge without `ci / required`. Remove `draft-pull-request` from `release-please-config.json`, because a draft runs nothing |
| `release.yml` job `announce` | Caller `announce` | Kept in the caller |
| `nuget-lockfiles.yml` (Dependabot lock repair on `pull_request_target`, then dispatches CI) | Renovate | Deleted with `eng/repository/nuget-locks/`: Renovate refreshes `packages.lock.json` itself ([renovate.md](renovate.md#lock-files)) |
| `eng/repository/workflows/action-pins.test.mjs` | Setting `sha_pinning_required` | Replaced by the repository setting |
| `eng/repository/workflows/validation-workflow.test.mjs`, `release-workflow.test.mjs`, and the tests of the deleted `ci/*.mjs` | Nothing | Deleted with the YAML and scripts they test |
| `eng/repository/workflows/dependabot-gloaming.test.mjs`, `.github/dependabot.yml` | Renovate preset | Replaced by `.github/renovate.json`, which extends the preset and keeps the `Gloaming.*` patch-only rule ([renovate.md](renovate.md)) |
| `runs-on: ubuntu-26.04` | `ubuntu-latest` | Replaced (CI-101: a label does not pin an image) |

## Commands each repository adds or changes

### Gloaming (`npm`)

| Command | Today | Change |
| --- | --- | --- |
| `build` | none | Add: restore and build `Gloaming.slnx` once |
| `test` | `nx run-many -t test` without integration and system tests | `nx affected` when `NX_BASE` is set, else `run-many`; `--excludeTaskDependencies`; reports to `CI_REPORTS_DIR` |
| `test:integration` | `nx run-many` over `*.IntegrationTests` | Same change as `test` |
| `test:app` | `test:wholesale` | Rename; install the Aspire CLI, trust the development certificate and install Chromium before the system tests |
| `verify` | `npm test` and the tooling check | Formatting, style and analyzers, the tooling check; no tests |
| `package` | none (`nuget-packages.yml`) | Add: pack, exact package set, PackageSmoke against a PostgreSQL container, version check |
| `test:extended` | none (`perf` on dispatch) | Add: performance and, when it exists, coverage |
| `lint:commits` | commitlint | Delete; move the config to the root |

### Umbrine (`pnpm`)

| Command | Today | Change |
| --- | --- | --- |
| `build` | `build:dotnet`, `generate:api`, `build:web` | Restore with `--locked-mode`; build everything the tests use |
| `test` | `run-suites.mjs backend` | Affected when `NX_BASE` is set; no build |
| `test:integration` | `run-suites.mjs integration` | Affected when `NX_BASE` is set; no build |
| `test:app` | `test:e2e`, `ci:browser` | Add: affected journeys, sharded by `CI_SHARD_INDEX` and `CI_SHARD_TOTAL`; certificate trust, Aspire runtime, Chromium |
| `verify` | `format:check`, `lint`, `version:check`, `generate:api:check`, `check:e2e`, `test:repository`, `ci:web` | Add as one command |
| `test:extended` | `extended-validation.yml` | Add: the full browser suite and the offline evaluations |
| `ci:plan`, `ci:verify`, `ci:browser`, `ci:web` | planner scripts | Delete with the planner; keep what `test:app` and `verify` reuse |

### FullParty

All seven commands, when the code hold lifts.
