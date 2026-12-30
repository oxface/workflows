# Renovate

One shared [Renovate](https://docs.renovatebot.com/) preset, [`default.json`](../default.json) in this repository, is
used by Gloaming and by this repository. A repository extends it as `github>oxface/workflows` and adds its own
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
- **Node.js** updates within a major version, in `.node-version` and `package.json`, skip the wait too and arrive on the
  next Monday. Node.js security releases have no Dependabot alert, so they would otherwise wait like any other release.
  A new major waits 30 days.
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

Renovate also proposes the Node.js version in `.node-version` and the `engines` range, and container images that
workflows start as services. Without a group, each dependency gets its own pull request.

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
`.mise/locks` and `.config/mise/locks`. Image versions of test containers often live in `tests`. The preset's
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

The refreshed lock files pass `dotnet restore --locked-mode`. This also holds for exact versions (`[x.y.z]`), for a
version held in an MSBuild property, and for a project that gets the package only through a project reference.
Check this on the first NuGet pull request that the hosted app opens, with a `build` command that restores in locked
mode, before you delete a workflow that repairs lock files.

## Adopting it in a repository

In one pull request:

1. Add `.github/renovate.json` (below). Renovate reads that path as well as the root, and the root stays small.
2. Delete `.github/dependabot.yml` if it holds only version updates: with both, two bots open the same pull requests.
   Workflows and scripts whose only use was to repair the lock files of Dependabot's pull requests have no use after
   that.
3. Keep the dependency graph and Dependabot alerts on in the repository's security settings: Renovate reads the alerts
   to open security fixes. Turn Dependabot security updates off, so each fix arrives once and with its lock files.
4. Check the file with the validator from the Renovate image:

   ```sh
   docker run --rm -v "$PWD:/work:ro" -w /work ghcr.io/renovatebot/renovate:45.43.1 \
     renovate-config-validator --strict
   ```

The file extends the preset and holds only what is particular to the repository:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>oxface/workflows"],
  "packageRules": [
    {
      "description": "SQL Server 2022 is the oldest version Gloaming supports, so the tests stay on it.",
      "matchPackageNames": ["mcr.microsoft.com/mssql/server"],
      "matchUpdateTypes": ["major"],
      "enabled": false
    },
    {
      "description": "Minor and patch updates of every npm manifest arrive in one PR.",
      "matchManagers": ["npm"],
      "matchUpdateTypes": ["minor", "patch"],
      "groupName": "npm tools"
    }
  ]
}
```

Both rules are from [Gloaming's file](https://github.com/oxface/gloaming/blob/main/.github/renovate.json), which has
more. A repository's `packageRules` come after the preset's, and where two rules set the same option,
[the later one wins](https://docs.renovatebot.com/configuration-options/#packagerules). The `npm tools` rule therefore
also takes the minor and patch updates of `nx` and the Aspire CLI out of the preset's groups; a repository that wants
them there excludes them with `"matchPackageNames": ["!nx", "!@nx/*", "!@microsoft/aspire-cli"]`.

`Gloaming.*` packages need no rule: [the preset has it](#the-policy-the-preset-sets). The preset reads image literals in
C# only. For another kind of file, copy the preset's manager for them and name that file in `managerFilePatterns`.

## The owner's step

Install the [Mend Renovate app](https://github.com/apps/renovate) for the account with **Only select repositories**, and
select those that extend the preset, and this one. Selected repositories run in Interactive mode; an installation on all
repositories would leave them in
[Silent mode](https://docs.renovatebot.com/mend-hosted/hosted-apps-config/#installing-renovate-into-all-repositories-leads-to-silent-mode),
which opens nothing. Add a repository when its `.github/renovate.json` has merged: it then starts at once, while one
without the file gets an onboarding pull request first.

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
