# Laboratory Deployment Runbook

This runbook prepares a trusted Ubuntu host and repository for the checked-in workflows. It is instructional only: no runner, GitHub setting, firewall, VM, or deployment was changed during local validation.

## 1. Confirm the server

Ask the lab administrator for the Ubuntu VM hostname/IP, Ubuntu release, architecture, SSH account, permitted inbound port, and TLS/reverse-proxy plan. Confirm that the VM is dedicated to this repository's trusted deployment work. Do not register a shared host that runs untrusted jobs. The local environment contains Docker Desktop and a WSL Ubuntu distro, but no identified lab server or SSH target.

## 2. Install Docker Engine and Compose on Ubuntu

Use an administrator account on a supported 64-bit Ubuntu release. The commands below follow Docker's official Ubuntu APT repository setup; review the current Docker instructions before installing packages.

```bash
sudo apt update
sudo apt install -y ca-certificates curl git unzip
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo docker run --rm hello-world
docker compose version
```

The runner job needs Docker daemon access. Create a dedicated account for this single-purpose runner and grant it Docker access only after the administrator accepts that Docker-group access is effectively root access on the host:

```bash
sudo useradd --create-home --shell /bin/bash actions-runner
sudo usermod -aG docker actions-runner
sudo install -d -o actions-runner -g actions-runner -m 0750 /home/actions-runner/invasion-deploy
```

Do not run this account's workflows for pull requests, forks, or unrelated projects. Apply host patches, restrict SSH, and configure the firewall so only intended networks can reach the selected site port. Docker port publishing may bypass some host firewall front ends; validate the final `DOCKER-USER`/firewall rules with the lab administrator.

## 3. Register the repository-scoped runner

1. In `SafeWorm59/Invasion`, open **Settings → Actions → Runners → New self-hosted runner**. Select Linux x64 and follow the page's current download and checksum instructions.
2. Download and configure the runner as `actions-runner`. Use the repository URL and the short-lived registration token shown on that page. Never paste the token into a document, issue, command transcript, or this repository.
3. Add the exact labels `linux` and `invasion-deploy`; GitHub supplies `self-hosted` automatically. The workflow requires all three labels: `self-hosted`, `linux`, and `invasion-deploy`.
4. Use the current runner release (minimum 2.327.1 for the Node 24 actions) and configure it as a service using the commands provided by the downloaded runner package. Verify it is online in **Settings → Actions → Runners**.
5. If GitHub offers runner groups for this account, allow only this repository and limit the group to the deployment workflow. A single-project runner is preferred. The local CI workflow itself uses hosted Ubuntu runners only.

On the server, verify the `actions-runner` account can run `docker version` and `docker compose version`. Do not register a runner if the host cannot be isolated from untrusted workflows.

## 4. Enable Actions and protect `main`

1. In **Settings → Actions → General**, enable repository workflows, allow only the required official `actions/checkout`, `actions/upload-artifact`, and `actions/download-artifact` actions, and require full-length SHA pins. Keep workflow token permissions read-only; the YAML sets `contents: read` for CI and `actions: read` plus `contents: read` for deployment.
2. In **Settings → Rules → Rulesets**, create an active branch ruleset targeting `main`.
3. Require pull requests and at least one review; require code-owner review for `.github/workflows/`, `scripts/deploy/`, and `deploy/` per `.github/CODEOWNERS`. Require conversation resolution and up-to-date branches. Block force pushes and deletion, and disable bypass for routine contributors.
4. After the first trusted workflow run has published the check names, require both **Godot regression tests** and **Export Godot Web build** before merging. The export job depends on the regression job.
5. Review the deploy workflow's exact gates before permitting the runner: the completed workflow must be successful, have event type `push`, originate from the same repository, and run on branch `main`. It checks out `workflow_run.head_sha` and fetches the Web artifact by that same SHA and exact workflow run ID. Pull-request runs and artifacts cannot satisfy this gate.
6. If approval before production deployment is required, configure a protected GitHub Environment with named reviewers before adding any environment reference to the workflow. No environment or approval policy is inferred here.

The repository is currently public. The public Actions page had no visible workflow run history during this audit. The checked-in workflow files are local changes and were not pushed, so GitHub has not evaluated them or the branch ruleset.

### Public-repository threat boundary

- Pull-request code is untrusted and CI runs it only on GitHub-hosted ephemeral runners with `contents: read`; the workflow has no deployment job or configured secrets.
- Deployment is a separate `workflow_run` job gated to successful same-repository `push` runs on `main`. It retrieves the artifact for that run's exact SHA and checks out that same SHA. This gate is a code-level safeguard, not a replacement for protected `main`.
- The workflow actions are pinned to full commit SHAs and annotated with the release tags. `.github/CODEOWNERS` assigns workflow, deployment-script, and container changes to `@SafeWorm59`. Require code-owner review for those paths and require both CI checks before merge.
- Because the repository is public, do not use `pull_request_target`, do not expose secrets to PR code, and never run public PR jobs on the deployment host. Keep that host repository-scoped, dedicated, patched, firewall-restricted, and free of unrelated credentials. Docker access is root-equivalent. If the host cannot be isolated, use GitHub-hosted deployment or stop before runner registration.
- In Actions settings, prefer an allowlist of only the required official actions and enable the full-length SHA pinning policy. Review action updates before changing pins. No remote setting or runner change was performed locally.

## 5. Demonstrate a successful deployment

1. From a feature branch, make a small visible game change and open a pull request to `main`.
2. Capture both required hosted checks passing. Confirm the Web artifact is named `invasion-web-<full-tested-sha>`.
3. Merge only after branch protection accepts the checks. The resulting `push` to `main` runs CI and Web export; only the successful completed run can trigger the separate deployment workflow.
4. Capture the deployment run URL, source SHA, artifact name, container image label, health response, and timings. On the server, verify:

   ```bash
   curl --fail --silent http://127.0.0.1:8080/health
   cat "$HOME/invasion-deploy/.current-image"
   docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' \
     "invasion-web:$(cat "$HOME/invasion-deploy/.current-image")"
   ```

   The body is `revision=<full-sha>` and should match both the image label and the successful CI run's `head_sha`.
5. Open the configured HTTPS site in a browser and verify the menu and single-player path. Deployment serves static assets only; multiplayer networking still requires separate reachable services and is not provided by this container.

## 6. Demonstrate failed-test protection

1. On a temporary feature branch, introduce one deliberately failing GDScript assertion and open a pull request. Do not put the intentional failure on `main`.
2. Capture the failing **Godot regression tests** job, **Export Godot Web build** skipped because it needs the test job, and the merge button blocked by required checks.
3. Verify that the deploy workflow did not run. Its `workflow_run` gate requires a successful `push` event from the same repository's `main`; a pull-request event is excluded even if its branch is named `main`.
4. Revert the intentional assertion on the feature branch and show CI passing before merging.

## 7. Demonstrate rollback

Keep the prior SHA-tagged image on the runner host. Read its SHA from the release/deployment record or from `docker image ls`; do not guess a tag. From a trusted checkout, set the same deployment directory/port used by the deploy workflow and run:

```bash
export INVASION_DEPLOY_DIR="$HOME/invasion-deploy"
export INVASION_HTTP_PORT=8080
bash scripts/deploy/rollback.sh <previous-full-40-character-sha>
curl --fail --silent http://127.0.0.1:8080/health
cat "$INVASION_DEPLOY_DIR/.current-image"
```

Capture the SHA before and after, `/health` body, rollback duration, and successful image label. The script restores only an image already cached on that host. If the image is missing, first use the trusted pipeline to build it; do not pull an unverified substitute.

## 8. Collect genuine lab evidence

Save original screenshots/log exports with timestamps and commit/run identity. Capture:

- Ubuntu release, Docker/Compose versions, and successful `hello-world` output (hide IPs and account names if the lab requires it).
- Repository workflow files and `main` ruleset/check requirements.
- Passing PR CI and Web artifact SHA/name.
- Runner online state and successful trusted-main deployment, with the runner registration token and secrets never visible.
- `/health` revision, image revision label, and the same tested source SHA.
- Failed-test PR with export skipped, merge blocked, and no deployment workflow run.
- Rollback source SHA, restored health revision, and duration.
- Manual browser and Android gameplay evidence, with device model/build and FPS sampling method recorded.

Use `docs/screenshots/CHECKLIST.md` to track captures. Do not fabricate screenshots or remove warning/error details from evidence.
