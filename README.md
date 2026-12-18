# oxface/workflows

Reusable GitHub Actions workflows and the shared Renovate preset for Gloaming, Umbrine and FullParty.

The CI shape, the commands each repository provides, and a caller per repository are in
[docs/adoption.md](docs/adoption.md). The dependency policy, the Renovate configuration each repository adds, and the
owner's installation step are in [docs/renovate.md](docs/renovate.md).

The repository is public so that public repositories can call its workflows. The agent setup that uses them lives in
the private `oxface/oxface-agents`.

Changes arrive as pull requests; `main` is never pushed to directly.
