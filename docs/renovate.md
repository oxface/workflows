# Renovate

One shared [Renovate](https://docs.renovatebot.com/) preset, [`default.json`](../default.json) in this repository, is
used today by Gloaming and by this repository. A repository extends it as `github>oxface/workflows` and adds its own
groups. Renovate, run as the Mend Renovate GitHub App, opens pull requests; the maintainer reviews and merges every one
of them. Nothing merges automatically.

## The policy the preset sets

- **Latest stable versions.** Renovate proposes only stable releases. A dependency already on a preview gets newer
  previews of the same version only, and the first stable release. `Aspire.Hosting.Keycloak` has never had a stable
  release, so the preset lets it follow previews across versions; delete that rule when a stable version ships.
- **Weekly, on Monday.** New branches are created on Mondays from 09:00 UTC. Existing pull requests are kept up to
  date at any time.
- **Release age.** A release is proposed 7 days after it was published, a major 30 days after, and an action or a
  reusable workflow 30 days after whatever its update type. When the newest release is too young, Renovate proposes
  the newest one that is old enough.
- **Three open pull requests per repository.** Everything else waits in the Dependency Dashboard, an issue Renovate
  keeps open in each repository.
- **Our own workflows** (`oxface/workflows`) skip the wait: a new release is proposed on the next Monday. The pin needs
  its version comment (`@<sha> # vX.Y.Z`); Renovate never updates a bare SHA.
- **Commit messages** are `chore(deps): update ...`, so they pass the conventional-commit checks.
- **Security fixes** come from GitHub's Dependabot alerts. Renovate opens them at once: no schedule, no release age,
  no pull request limit ([what they need and don't cover](#security-and-urgent-fixes)).
- **Groups.** Packages that must move together arrive in one pull request. A group's majors arrive in a second pull
  request of their own (branch `renovate/major-<group>`), so a minor update never waits for a major.

| Group | What it holds |
| --- | --- |
| `dotnet` | The .NET release train and the packages built on it (ASP.NET Core, EF Core, `Microsoft.Extensions.*` except the AI packages, `Microsoft.Bcl.*`, `Microsoft.Data.Sqlite`, Npgsql, `System.Security.Cryptography.*`, `dotnet-ef`), and the SDK major |
| `agent-framework` | `Microsoft.Agents.AI`, `Microsoft.Extensions.AI`, everything under both, and `OpenAI`. Majors arrive in the same pull request, because an Agent Framework minor can require an evaluation major |
| `aspire` | `Aspire.*`, `CommunityToolkit.Aspire.*` and the Aspire CLI, majors included |
| `opentelemetry` | `OpenTelemetry` and `OpenTelemetry.*` |
| `testcontainers` | `Testcontainers` and `Testcontainers.*` |
| `xunit` | `xunit.v3` and `xunit.v3.*`: `xunit.v3.mtp-v2` pins its assert and extensibility packages to its own version |
| `nx` | `nx` and `@nx/*` |
| `gloaming` | `Gloaming.*`. Minor and major updates wait for approval in the Dependency Dashboard |
| `github-actions` | Minor, patch and digest updates of every action and reusable workflow; a major arrives on its own |
| `oxface-workflows` | The reusable workflow of this repository |

The SDK's feature bands and patches arrive in their own pull request. Its major joins the `dotnet` major pull
request, because the tests run on the runtime the SDK installs. Renovate does not change `TargetFramework` or code, so
that pull request is where the manual retarget is added.

**A Gloaming release** is taken whole, because mixed versions are unsupported. Patches arrive on their own, without
approval. A minor or major is listed in the Dependency Dashboard and opens one pull request when the maintainer ticks
it, which starts the adaptation work: Gloaming is pre-1.0, so a minor can break a consumer. The preset sets
`separateMinorPatch` for these packages; without it, Renovate offers only the newest version, so a waiting minor would
hide the patches.

Not updated: `csharpier`, which is upgraded on purpose with the reformat in the same pull request, and majors of
`@types/node`, which stay on the major of the supported Node.js runtime.

Renovate also proposes what Dependabot did not: the Node.js version in `.node-version` and the `engines` range, and
container images that workflows start as services. Without a group, each dependency gets its own pull request.

**Image versions in C# code** are updated in two forms. A literal that holds the whole reference,
`"name:tag@sha256:digest"`, needs nothing else. A tag upgrade writes the new tag with its digest, and a digest that
changes under the same tag is updated too. The name is lower-case and may carry a registry host, such as
`ghcr.io/owner/image`, but not a port; the digest is 64 lower-case hex digits. A commented-out literal is read and
updated too.

```csharp
new PostgreSqlBuilder("postgres:18.6@sha256:<64 hex digits>")
```

A version on its own needs a comment on the line above that names the image:

```csharp
// renovate: datasource=docker depName=postgres
.WithImageTag("18.6")
```

Renovate takes the first quoted text after the comment as the version, so nothing else in quotes may stand between
them. A whole `name:tag@sha256:digest` literal takes no `// renovate:` comment: with one, the comment's pattern reads
the whole literal as a version as well. Keycloak's own registry gives no publication dates, so its comment names the
GitHub releases instead: `datasource=github-releases depName=keycloak/keycloak`.

A repository's own `customManagers` are added to the preset's. A copy of the literal manager therefore needs the same
`autoReplaceStringTemplate`: without it, an update of a short tag such as `8` can end in `update failure`.

**Folders that are read.** [`config:recommended`](https://docs.renovatebot.com/presets-default/#ignoremodulesandtests)
skips `node_modules`, `bower_components`, `vendor`, `examples`, `__tests__`, `test`, `tests`, `__fixtures__`,
`.mise/locks` and `.config/mise/locks`. Testcontainers images and the k6 image version live in `tests`. The preset's
[`ignorePaths`](https://docs.renovatebot.com/configuration-options/#ignorepaths) replaces that list with
`**/node_modules/**` alone. NuGet files are the exception: `config:recommended` gives that manager its own list, the
same without `__tests__`, `test` and `tests`, which the preset leaves in place. A repository that writes its own
`ignorePaths` replaces the preset's list, so it names `node_modules` again.

## What the wait does not do

- **A release without a publication date never arrives by itself.** It stays in the Dependency Dashboard until someone
  ticks it. Images on `mcr.microsoft.com`, such as SQL Server, have no date.
- **A family can be split.** When some packages of a group are old enough and others are not, Renovate sends the ready
  ones. The rest join that pull request later, or come in a new one if it has merged. If a family looks incomplete,
  wait a week before merging.
- **NuGet packages pulled in indirectly** are not covered by the wait.

## Security and urgent fixes

Security fixes need the dependency graph and Dependabot alerts turned on in the repository, and the Renovate app's
permission to read the alerts. They do not cover:

- packages that are only pulled in indirectly, for npm, pnpm or NuGet; these need a manual override;
- updates that a rule turns off: `csharpier` and majors of `@types/node`.

A security fix also ignores groups: it arrives alone, without the rest of its family.

**An urgent fix that has no advisory** waits like any other release. Tick it in the Dependency Dashboard, which skips
the wait, the schedule and the limit. That works only when its whole pull request is waiting. If an older version or
another package of the group is already offered, open a pull request by hand, or add a temporary rule at the end of
the repository's `packageRules`:

```json
{ "matchPackageNames": ["the-package"], "minimumReleaseAge": null }
```

## Lock files

**Renovate refreshes `packages.lock.json`.** When an update changes `Directory.Packages.props`, a project file,
`Directory.Build.props` or `global.json`, its NuGet manager restores the projects that depend on the changed file
(`dotnet restore --force-evaluate`) with the SDK that `global.json` names, and commits every lock file that changed.

Run on 18 December 2026, Renovate 45.43.1 (`ghcr.io/renovatebot/renovate:45.43.1`, tools installed by the image from
`global.json`), against a scratch repository on a local Gitea that copies Umbrine's layout: central package
management with exact versions (`[x.y.z]`) and one version held in an MSBuild property, `RestorePackagesWithLockFile`
in `Directory.Build.props`, SDK 10.0.405 with `net10.0`, three projects with lock files chained by project references
(the last under `tests/`, so most of its changes are transitive), a `dotnet-tools.json` and one Aspire preview. The
repository extended this preset.

| Branch Renovate pushed | Files it changed | `dotnet restore --locked-mode --force` on the branch |
| --- | --- | --- |
| `dotnet` (`Microsoft.Extensions.Logging` and `dotnet-ef` 10.0.1 to 10.0.16) | props, tool manifest, 3 lock files | passes |
| `major-dotnet` (the same to 11.0.0, SDK 10.0.405 to 11.0.100) | props, tool manifest, `global.json`, 3 lock files | passes |
| `aspire` (Keycloak 13.6.4-preview to 13.6.5-preview) | props, 2 lock files | passes |
| `major-aspire` (Keycloak 13.6.4-preview to 17.0.0-preview) | props, 2 lock files | passes |
| `newtonsoft.json-13.x` (exact pin 13.0.3 to 13.0.4) | props, 3 lock files | passes |
| `dapperversion` (version held in an MSBuild property) | props, 2 lock files | passes |

Control: on the `dotnet` branch with `main`'s lock files put back, the same restore fails with `NU1004`. A second
run, after a new commit on `main`, rebased every branch and regenerated its lock files; all of them passed again. That
run also showed a rule that turned `Gloaming.*` minors off: from `0.1.0`, Renovate proposed only `0.1.2`.

Not run: the Mend-hosted app itself, which needs the installation below. The first NuGet pull request it opens in
Umbrine confirms the result there.

## Adopting it in a repository

One pull request per repository, on its own card:

1. Add `.github/renovate.json` (below). Renovate reads that path as well as the root, and the root stays small.
2. Delete `.github/dependabot.yml`. It holds only version updates; a second bot would open the same pull requests.
3. Keep the dependency graph and Dependabot alerts on in the repository's security settings: Renovate reads the alerts
   to open security fixes. Turn Dependabot security updates off, so each fix arrives once and with its lock files.
4. Delete what existed only for Dependabot. In Umbrine: `.github/workflows/nuget-lockfiles.yml`,
   `eng/repository/nuget-locks/`, and `eng/repository/workflows/dependabot-gloaming.test.mjs`.
5. Check the file with the validator from the Renovate image:

   ```sh
   docker run --rm -v "$PWD:/work:ro" -w /work ghcr.io/renovatebot/renovate:45.43.1 \
     renovate-config-validator --strict
   ```

### Gloaming

The preset reads image literals in C# only: while `eng/repository/images.ts` holds an image, Gloaming also keeps a copy
of the preset's literal manager with that one file in `managerFilePatterns`.

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>oxface/workflows"],
  "packageRules": [
    {
      "description": "An Agent Framework or AI evaluation release can raise the Microsoft.Extensions major, so they move with the .NET release train.",
      "matchPackageNames": [
        "Microsoft.Agents.AI",
        "Microsoft.Agents.AI.*",
        "Microsoft.Extensions.AI",
        "Microsoft.Extensions.AI.*"
      ],
      "groupName": "dotnet",
      "separateMajorMinor": false
    },
    {
      "description": "Minor and patch updates of every npm manifest arrive in one PR; Nx keeps its own.",
      "matchManagers": ["npm"],
      "matchPackageNames": ["!nx", "!@nx/*"],
      "matchUpdateTypes": ["minor", "patch"],
      "groupName": "npm tools"
    }
  ]
}
```

### Umbrine

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>oxface/workflows"],
  "packageRules": [
    {
      "matchPackageNames": ["@tanstack/*"],
      "groupName": "tanstack"
    },
    {
      "matchPackageNames": ["react", "react-dom", "@types/react", "@types/react-dom"],
      "groupName": "react"
    },
    {
      "matchPackageNames": ["oxlint", "oxlint-tsgolint"],
      "groupName": "oxlint"
    },
    {
      "description": "The local orchestration tools take minor and patch updates in one PR; the Aspire CLI stays with Aspire.",
      "matchFileNames": ["orchestration/local/package.json"],
      "matchPackageNames": ["!@microsoft/aspire-cli"],
      "matchUpdateTypes": ["minor", "patch"],
      "groupName": "orchestration-tools"
    },
    {
      "matchPackageNames": ["i18next", "react-i18next"],
      "groupName": "i18next"
    },
    {
      "matchPackageNames": ["vite", "@vitejs/*", "@rolldown/*", "@babel/core", "@types/babel__core"],
      "groupName": "vite"
    },
    {
      "description": "Also covers @typescript/native, an alias of the same package.",
      "matchPackageNames": ["typescript"],
      "groupName": "typescript"
    },
    {
      "matchPackageNames": ["openapi-fetch", "openapi-typescript"],
      "groupName": "openapi-ts"
    },
    {
      "matchPackageNames": ["unified", "remark-*", "react-markdown", "mdast-*", "@types/mdast", "unist-*"],
      "groupName": "markdown"
    },
    {
      "matchDepNames": ["/(^|>)minimatch$/"],
      "groupName": "minimatch"
    },
    {
      "matchDepNames": ["/(^|>)cross-spawn$/"],
      "groupName": "cross-spawn"
    }
  ]
}
```

`Gloaming.*` needs no rule of its own: [the preset has it](#the-policy-the-preset-sets).

## The owner's step

Install the [Mend Renovate app](https://github.com/apps/renovate) for the `oxface` account with **Only select
repositories**: `workflows`, `gloaming` and `umbrine`. Selected repositories run in Interactive mode; an installation
on all repositories would leave them in Silent mode, which opens nothing. Install once the adoption pull requests have
merged, or add each repository as its adoption merges: a repository that already has `.github/renovate.json` starts at
once, while one without it gets an onboarding pull request first.

The preset works without an installation on this repository, because it is public. The installation here is what
updates the actions its own workflows pin. Those updates are `fix(deps)` commits, so they cause a release and reach the
callers.

## Changing the preset

A change reaches every repository at its next Renovate run after it merges here: repositories extend `main`, not a
pinned commit. Validate it before the pull request:

```sh
docker run --rm -v "$PWD:/work:ro" -w /work ghcr.io/renovatebot/renovate:45.43.1 \
  renovate-config-validator --strict --no-global default.json
```

To see what a change would propose without opening anything, run Renovate with `RENOVATE_PLATFORM=local` and
`RENOVATE_DRY_RUN=lookup` in a checkout whose `.github/renovate.json` extends the branch under review
(`github>oxface/workflows#<branch>`), with a GitHub token for the lookups.
