# oxface/workflows

Reusable GitHub Actions workflows and the shared Renovate preset for Gloaming and Umbrine.

The CI shape, the commands each repository provides, and a caller per repository are in
[docs/adoption.md](docs/adoption.md). The dependency policy, the Renovate configuration each repository adds, and the
owner's installation step are in [docs/renovate.md](docs/renovate.md).

The repository is public so that public repositories can call its workflows. The agent setup that uses them lives in
the private `oxface/oxface-agents`.

Changes arrive as pull requests; `main` is never pushed to directly.

## Releases

The repository has one version for everything, tagged `vX.Y.Z`. Release Please keeps a release pull request open, and
merging it publishes the release. `feat` and `fix` commits cause one; `docs`, `chore` and `ci` commits do not.

A change is breaking (`feat!:` or `fix!:`, a new major) when a caller must change something to keep working:

- a workflow, action, input, output or secret is removed or renamed, or an input becomes required or changes meaning;
- the check `ci / required` gets another name;
- callers must grant more permissions, or provide a new repository command or file.

A new optional input is a minor release. Fixes and updates of the actions used inside are patches. The Renovate preset
is not pinned: repositories read it from `main`, so its changes reach them without a release.
