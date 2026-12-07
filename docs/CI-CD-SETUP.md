# CI/CD Setup

## Pipeline behavior

The workflows are `.github/workflows/pipeline.yml` (CI/build) and `.github/workflows/deploy.yml` (deployment).

1. Pull requests targeting `main` and pushes to `main` install Godot 4.7 Stable, import the project, and run each `tests/*_test.gd` regression plus `minion_wall_probe.gd`.
2. Web export runs only after the test job passes. Its artifact is named with the full source commit SHA and retained for seven days.
3. After the entire CI workflow completes successfully from `main`, the separate `workflow_run` workflow checks out that tested main SHA, downloads the artifact from that exact run, and deploys it. The workflow definition for deployment comes from the trusted default branch; the pull-request workflow has no self-hosted runner job.
4. Deployment builds `invasion-web:<commit-sha>`, starts it with Docker Compose, verifies `/health`, records the deployed SHA, and restores the previously recorded image when the health check fails.

## Local checks and Web export

Install Godot 4.7 Stable and its matching export templates, then run:

```sh
godot --headless --path . --editor --quit
GODOT_BIN=godot bash scripts/ci/run_godot_tests.sh
godot --headless --path . --export-release Web builds/web/index.html
```

The Web preset uses Godot's Compatibility renderer. Serve the exported directory over HTTP(S); opening `index.html` from a `file://` URL is not a valid browser test. Browser behavior, multiplayer reachability, and Android performance still require device/browser validation.

## Ubuntu deployment host

Prepare an Ubuntu Linux server with Docker Engine, Docker Compose v2, `curl`, and an inbound TCP port chosen for the site. Create a dedicated unprivileged account for the deployment runner. Install Docker from Docker's official repository and grant only that runner account access to the Docker daemon. Because Docker daemon access is effectively host-administrative, do not use a shared runner or accept untrusted pull-request jobs on this host.

Register a current self-hosted runner (at least version 2.327.1 for the pinned Node 24 Actions) in the Invasion repository or a repository-limited runner group, with the labels `self-hosted`, `linux`, and `invasion-deploy`. Keep its registration token private and remove the runner registration if the host is retired. Restrict the runner group to the deployment workflow where supported. The deploy workflow only accepts successful completed `push` CI runs from this repository's `main`; do not add `pull_request` triggers or self-hosted jobs to the CI workflow.

Create a runner-owned deployment directory and optionally configure repository Actions variables:

- `INVASION_DEPLOY_DIR`: absolute writable directory for `compose.yaml` and `.current-image`; default is `$HOME/invasion-deploy`.
- `INVASION_HTTP_PORT`: host port; default is `8080`.

The host firewall and any external reverse proxy/TLS termination must be configured by the server administrator. The application container itself listens on port 8080 and serves a local `/health` endpoint. No DNS name, TLS endpoint, firewall rule, server address, or credential is assumed by this repository.

The NGINX base image is referenced by an immutable registry digest for repeatable image builds. Review and update that digest when adopting a newer security-fixed image; the current tag can be inspected in `deploy/Dockerfile`.

## Branch protection and security controls

In GitHub repository settings, require pull requests before merging into `main`, require the `Godot regression tests` and `Export Godot Web build` checks, dismiss stale approvals as appropriate, and restrict direct pushes. Protect workflow files with `CODEOWNERS` if the team has a designated maintainer. Keep Actions permissions read-only unless a documented workflow step needs more. Do not enable deployment from forks or modify repository visibility/access as part of this setup.

`main` pushes automatically deploy after CI and Web export pass. If production approval is required by the class/team, configure a protected GitHub Environment and reviewers before enabling the runner job; that will add an explicit approval gate.

## Manual deploy and rollback

From a trusted checkout on the runner host, the scripts are:

```sh
bash scripts/deploy/deploy.sh <full-40-character-commit-sha> <web-export-directory>
bash scripts/deploy/rollback.sh <previous-full-commit-sha>
```

Rollback is available only for an image already present locally on the deployment host. The deploy script retains images so the prior deployment can be restored; image cleanup must preserve the currently deployed and intended rollback images. Alternatively, a separately authorized Git revert can be merged to `main`, tested by CI, and deployed by the same workflow.

## GitHub configuration that remains manual

The workflow files do not register a runner, create GitHub secrets/variables, protect `main`, merge pull requests, or deploy from this local workspace. Complete those steps in the repository/server administration interfaces after reviewing the implementation. Use a repository-scoped runner and do not paste runner tokens or private keys into source control.

Follow the [Laboratory Deployment Runbook](LAB-DEPLOYMENT-RUNBOOK.md) for the ordered Ubuntu host, runner, repository settings, demonstration, rollback, and screenshot steps. The local build does not establish whether the lab already has a VM or registered runner.
