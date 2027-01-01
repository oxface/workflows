# Changelog

## [3.0.0](https://github.com/oxface/workflows/compare/v2.1.1...v3.0.0) (2027-01-01)


### ⚠ BREAKING CHANGES

* A repository that has its own commitlint needs version 19 or newer and installs every package that its commitlint configuration names. Without a `commitlint.config.mjs` it installs `@commitlint/config-conventional`. Repositories without their own commitlint change nothing.

### Features

* propose Node.js updates within a major without the wait ([6dc3371](https://github.com/oxface/workflows/commit/6dc337179c16bd5f55c56dfa7c03ea635ed0ca9a))


### Bug Fixes

* check commit messages with the repository's own commitlint ([a2054aa](https://github.com/oxface/workflows/commit/a2054aa5831ca2e7160f48d183148897e51a8f8e))

## [2.1.1](https://github.com/oxface/workflows/compare/v2.1.0...v2.1.1) (2026-12-28)


### Bug Fixes

* compress repeated files in the build outputs once ([9b26c5f](https://github.com/oxface/workflows/commit/9b26c5f37b494512673074a17166675b552c08c9))

## [2.1.0](https://github.com/oxface/workflows/compare/v2.0.0...v2.1.0) (2026-12-28)


### Features

* run the integration tests in parallel shards ([c923bd6](https://github.com/oxface/workflows/commit/c923bd683e6795883b0fa03a1074013c997f577f))

## [2.0.0](https://github.com/oxface/workflows/compare/v1.0.0...v2.0.0) (2026-12-27)


### ⚠ BREAKING CHANGES

* The reusable workflows release.yml and nightly.yml and the action nuget-publish are removed, so a caller of one moves those steps into its own workflow before it takes this version. The reusable ci.yml no longer sets NX_BASE, NX_HEAD, NX_DAEMON and NX_NO_CLOUD, so a command that selects tests by change reads the branch names GITHUB_BASE_REF and GITHUB_HEAD_REF, which GitHub sets for a pull request, and runs everything on a push and on a Release Please pull request, and a repository that wants the Nx daemon or Nx Cloud off sets that itself. The check `ci / app (1)` of v1.0.0 is now `ci / system tests`, so a ruleset that names it requires `ci / required` instead. The inputs of ci.yml and the check `ci / required` stay the same.

### Features

* keep only what a caller uses in the shared workflows ([d69bf9a](https://github.com/oxface/workflows/commit/d69bf9a2ecd9bc721519db85b7cbf7eb661555b1))


### Bug Fixes

* name the application test job for what it runs ([f485690](https://github.com/oxface/workflows/commit/f4856902643c6440c53db8ddfef87c3f3bd983f8))

## 1.0.0 (2026-12-22)


### Features

* add reusable CI, nightly and release workflows ([145f577](https://github.com/oxface/workflows/commit/145f577bd5d984952dc8aedbfe8dc8a557b5325f))
* add the shared Renovate preset ([5b96b5f](https://github.com/oxface/workflows/commit/5b96b5f0158a2df05250de0ee5e5ce99216e4384))
* group the Agent Framework packages and add Microsoft.Data.Sqlite to .NET ([2850399](https://github.com/oxface/workflows/commit/2850399c293e4130381d34df1f0551c64d807770))
* group the Aspire CLI with Aspire and keep Npgsql.OpenTelemetry with Npgsql ([e42f214](https://github.com/oxface/workflows/commit/e42f2146ae0cd50ac2b61902b5d4d2bdf5fd1f8b))
* limit the GitHub Actions group and release age to actions and reusable workflows ([2aab3ad](https://github.com/oxface/workflows/commit/2aab3ad770318e1d540624479c7ba42398bea42b))
* propose releases of oxface/workflows without a waiting time ([48f4b5c](https://github.com/oxface/workflows/commit/48f4b5c0eaa12fff6616b49a1445f7d9d88c5b4f))
* update image versions in C# code that a comment marks ([9cd5bee](https://github.com/oxface/workflows/commit/9cd5bee6cd621a1230c38a55e553ffc08b12cdd3))


### Bug Fixes

* set the container runtime in the release workflow ([bbb85a4](https://github.com/oxface/workflows/commit/bbb85a48b3f4b9f4a7a6058a83512d4b50435948))
