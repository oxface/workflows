# oxface/workflows

A reusable CI workflow and a shared Renovate preset for repositories built on .NET and Node.js.
[Gloaming](https://github.com/oxface/gloaming) uses both.

- [Adopting the shared CI workflow](docs/adoption.md): the commands a repository provides, the caller, the settings, and
  how to move to a new version.
- [Renovate](docs/renovate.md): the dependency policy, the configuration a repository adds, and how to install the app.

The repository is public so that public repositories can call its workflow.

Changes arrive as pull requests; `main` is never pushed to directly.

## Releases

The repository has one version for everything, tagged `vX.Y.Z`. Release Please keeps a release pull request open, and
merging it publishes the release. `feat` and `fix` commits cause one; `docs`, `chore` and `ci` commits do not.

A change is breaking (`feat!:` or `fix!:`, a new major) when a caller must change something to keep working:

- a workflow or an input is removed or renamed, or an input becomes required or changes meaning;
- the check `ci / required` gets another name;
- callers must grant more permissions, or provide a new repository command or file;
- a variable that the commands read is removed or changes meaning.

A new optional input is a minor release. Fixes and updates of the actions used inside are patches. Callers pin the
workflow to the commit of a release. The Renovate preset is not pinned: repositories read it from `main`, so its changes
reach them without a release.
