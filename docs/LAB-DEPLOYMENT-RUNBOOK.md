# Laboratory Deployment Runbook

This runbook prepares an isolated Ubuntu deployment host and a trusted deployment workflow. It is instructional only: no runner, GitHub setting, firewall, VM, repository visibility, or deployment was changed during this audit. Live CI is verified on `Sertin`; the repository is public and no deployment runner is registered.

## 1. Confirm the server

Ask the lab administrator for the Ubuntu VM hostname/IP, Ubuntu release, architecture, SSH account, permitted inbound port, and TLS/reverse-proxy plan. Confirm that the VM is dedicated to trusted deployment work. Do not register a shared host that runs untrusted jobs.

### Local audit result and VM availability

- VirtualBox 7.1.6 is installed. `VBoxManage list vms` reports three `"<inaccessible>"` entries and one running Kali VM; there is no usable Ubuntu VM.
- WSL has Ubuntu 26.04.1 LTS (stopped at initial inventory; started for read-only inspection) and `docker-desktop`. WSL reports 7.4 GiB memory and about 955 GiB free in its virtual filesystem. Ubuntu WSL has Git, curl, and SSH, but Docker Desktop WSL integration is unavailable there (`docker` command not found). This is not a dedicated deployment server and is not Ubuntu 24.04.
- Windows has Docker Desktop 4.100.1 / Engine 29.9.3 and Compose v5.7.1; the Docker daemon is reachable from Windows. The checked-in Compose file validates with an explicit full-SHA `IMAGE_TAG`; `docker build --check -f deploy/Dockerfile deploy` passes. The deploy and rollback scripts pass `bash -n` in WSL. No container was launched and no deployment was performed during this audit.
- Windows OpenSSH client (`ssh`, `scp`, `sftp`), Git 2.47.0, and curl 8.22.0 are installed. No SSH target/credentials were supplied, so remote connectivity cannot be tested. The `ssh-agent` service is stopped; this does not prevent using SSH keys directly.
- Updated storage audit: C: is 475.67 GiB total, 465.30 GiB used, and 10.37 GiB free (11.14 GB decimal). The only other visible volume is a 1 GiB Recovery partition with 0.19 GiB free; it is not deployment storage. Reaching the requested 40 GB decimal target requires 26.88 GiB more; a conservative 40 GiB target requires 29.63 GiB more. Host RAM is 15.34 GiB with 16 logical processors, but only 574 MiB was available at measurement time while the existing Kali VM was running.
- VirtualBox reports firmware hardware virtualization and nested paging supported; the running Kali VM confirms both are enabled for a 2-vCPU, 4-GiB guest. Windows has a hypervisor active. Kali's current `VBox.log` says `NEMR3Init: Snail execution mode is active` and VirtualBox cannot run at full potential in this mode. WSL2/Docker Desktop are using the Windows hypervisor; do not disable Hyper-V as an audit shortcut because it can disrupt those services. Do not start another 4-GiB guest with only 574 MiB available; use a separate lab host or wait until host memory is available without stopping Kali.
- Storage audit details: the running Kali VDI has an 82,015 MB virtual capacity and occupies 27.321 GiB on C:; preserve the VM and disk. WSL Ubuntu's `ext4.vhdx` occupies 1.704 GiB; Docker Desktop's data VHDX occupies 4.523 GiB and its main WSL VHDX 0.094 GiB. Do not compact or modify WSL disks for this task. Godot 4.7 templates use 444.87 MiB and are needed for Android/Web builds. The two diagnostic APKs use 62.98 MiB and are to be retained.
- Docker reports 1.958 GB of images with only 4.59 MB reclaimable, five active containers, three active volumes, and 597.1 MB reclaimable build cache (1.005 GB total cache). No Docker images, containers, volumes, or cache were removed. The cache is a possible approval-gated cleanup candidate, not free space already recovered.
- In `Downloads`, three older non-diagnostic APK builds in `Invasion-Builds` total 94.38 MiB; three more non-diagnostic project-root APKs total 92.35 MiB. A 31.46 MiB temp APK is hash-identical to one of those older APKs (SHA-256 begins `CD2A98B8`); deleting one copy would preserve the other. Two 91,951,920-byte video files are exact duplicates by SHA-256, so one copy represents 87.69 MiB of candidate recovery. These files remain untouched pending owner approval. A 6.32 MiB temporary `.tmp` file has unknown purpose and is not counted as safely recoverable. `C:\\Windows\\Temp` had no immediate files; the recursive Temp tree was not cleared or fully inventoried.
- A targeted scan of the named Invasion output folders found 5.2 MiB each in two source backup folders, 0.1 MiB in the navigation audit folder, and 95.1 MiB in the older APK build folder. Keep project/source backups. Downloads also contains a 498.8 MiB video and 148.2 MiB PDF; ownership/value was not inferred. The full Downloads recursive size scan was stopped after it ran slowly; no files were modified.
- If owner-approved, pruning the Docker build cache, removing five unique non-diagnostic old APKs (155.27 MiB) and one of the two exact duplicate APK copies (31.46 MiB), and removing one exact duplicate video (87.69 MiB) could recover about 0.824 GiB total. C: would then have about 12.02 GB free, still about 27.98 GB below the 40 GB target. Therefore cleanup alone is insufficient; provision an external volume with at least 40 GB free (preferably 50+ GB) or use a lab deployment server. All candidates remain untouched.
- No existing Ubuntu deployment VM, dedicated server endpoint, or self-hosted runner was identified.

### Alternative: use the existing Ubuntu WSL distro for a lab demonstration

This is a technically feasible **local demonstration option after instructor approval**, not an equivalent production deployment server and not ready for runner registration.

#### Read-only WSL findings

- WSL is `3.0.5.0`, kernel `6.18.58.1-microsoft-standard-WSL2`, and Ubuntu distro version 2. Ubuntu is `26.04.1 LTS` (not the specified Ubuntu Server 24.04). It was stopped before inspection and was started by the read-only commands; return it to stopped state after the audit if no longer needed.
- `/etc/wsl.conf` already has `[boot] systemd=true` and default user `sertin13`; PID 1 is `/sbin/init` and `systemctl is-system-running` returns `running`. No `.wslconfig` was present. Ubuntu reports 16 CPUs, 7.4 GiB memory (6.0 GiB available in the guest view), 2 GiB swap, and `/` with 955 GiB free in a dynamically sized WSL VHDX. That virtual free-space number is not physical capacity: the Ubuntu VHDX occupies 1.704 GiB on C:, which has only 10.37 GiB free. Windows had 346 MiB free physical RAM during this check. The host also has Docker Desktop and the Kali VM competing for resources.
- Docker Desktop 4.100.1 is running in WSL2 engine mode (`EngineTypeWindows=wsl2`), but Ubuntu's per-distro integration is not active. Ubuntu sees the Docker CLI through the Windows PATH; `docker version` cannot reach the daemon and explicitly advises enabling WSL integration. A Compose config check from WSL invoked the Windows Compose plugin and treated `/mnt/c/...` as `C:\\mnt\\c\\...`, then failed to open the file. This is an integration/path mismatch, not a Compose syntax failure. No Docker integration setting was changed.
- To enable it later (with owner approval), open Docker Desktop **Settings → Resources → WSL Integration**, turn on Ubuntu, then select **Apply**. Docker documents this flow and notes full per-distro integration requires the WSL2 engine. Afterward verify from Ubuntu with `command -v docker`, `docker version`, `docker compose version`, and `docker info`; the server section must succeed and the CLI path should be the integrated Linux command. Do not install a separate Docker Engine inside Ubuntu because it can conflict with Docker Desktop. [Docker Desktop WSL documentation](https://docs.docker.com/desktop/features/wsl).
- `localhost:8080` has no listener in Windows or Ubuntu at audit time. WSL2 localhost forwarding normally makes a service in WSL reachable from Windows at `localhost:<port>`; a lab client on the LAN is a different case and needs explicit network/firewall approval. [Microsoft WSL networking guidance](https://learn.microsoft.com/en-us/windows/dev-environment/wsl-interop).
- Ubuntu has systemd, but `openssh-server` and the `ssh.service` unit are not installed; no SSH daemon is listening. No `actions.runner.*` service is installed or registered. The Windows OpenSSH client is available, but SSH login into WSL was not tested because there is no server.

#### Compatibility with the deployment workflow

- After Docker integration is enabled, this distro can run `docker build`, the checked-in Compose service, the revision-tagged NGINX image, `/health`, and rollback while WSL and Docker Desktop remain running. These scripts use ordinary Linux shell, Docker, Compose, and curl; no Ubuntu-server-only service API is required for the container itself. The previous local Windows Docker/container/health/rollback checks validate the application container design, not this currently unintegrated WSL daemon. No WSL container was started for this audit.
- CI can remain on GitHub-hosted Ubuntu runners. Successful-main auto-deployment would work only while Docker Desktop and the Ubuntu WSL distro are running and the registered runner is online. Systemd can manage a Linux self-hosted runner service (`svc.sh`), but WSL is not a continuously available host: the distro may be stopped when idle, and Windows sleep, restart, login state, Docker Desktop startup, or WSL termination can take the runner offline. Docker Desktop's current `AutoStart` setting is false. Automating WSL startup with Windows Task Scheduler or changing startup settings would need owner/instructor approval and operational monitoring. [GitHub runner service documentation](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/configure-the-application?learnProduct=actions&platform=linux).
- Failed-test **deployment gating** remains compatible: `deploy.yml` requires the CI run to conclude successfully and match a same-repository `push` on `main`. However, the repository owner reports branch protection and required status-check enforcement are disabled, so a PR can merge without passing CI. Do not demonstrate a protected merge until an administrator enables and verifies both required CI checks. No merge or setting change was made.
- Rollback is compatible with Docker Desktop while prior SHA-tagged images remain in its image store. Since the Docker store lives on C:, its WSL VHDX will grow there. Current host free storage is far below the prior 40 GB target and WSL's guest-visible 955 GiB free is misleading; clean-up candidates remain approval-gated and insufficient. Do not treat this as durable storage for a lab deployment.

#### Compare against the ITSD 85 host specification

| Requirement | Existing WSL option | Assessment |
| --- | --- | --- |
| Ubuntu 24.04 LTS server | Ubuntu 26.04.1 WSL distro | Version/role differs; instructor approval required |
| 2 vCPUs | 16 visible CPUs, no `.wslconfig` cap | Can run work, but resource allocation is not configured to the requested 2 |
| 4 GB RAM | Guest reports 7.4 GiB; no memory cap; Windows had 346 MiB free | Technically enough in guest view, host is currently under severe memory pressure |
| 25 GB virtual storage / 40 GB available target | WSL root reports 955 GiB virtual free; host C: has 10.37 GiB free | Does not satisfy physical storage target; VHDX expansion consumes C: |
| NAT with SSH 2222→22 and web 8080→8080 | WSL2 networking/local forwarding; port 8080 is free; SSH server absent | Not equivalent; external SSH/LAN access requires extra setup and approval |
| Docker Engine and Compose on Ubuntu server | Docker Desktop daemon with Ubuntu integration disabled | Feasible after per-distro integration; not currently usable from Ubuntu |
| Always-on deployment host | User-session Windows/WSL/Docker lifecycle; Docker Desktop AutoStart false | Not reliable without approved startup supervision; unsuitable for production |

#### Public-repository runner security

Do not register a persistent WSL runner to this public repository. GitHub warns self-hosted runners should almost never be used for public repositories because untrusted code can compromise the environment, and runners are not guaranteed clean/ephemeral. WSL sharing the Windows host broadens the impact to the user's desktop environment; Docker access can control the Docker daemon. The current workflow's branch/`if` filters are defense in depth, not isolation, and `main` protections are reported disabled. Prefer GitHub-hosted CI plus a dedicated isolated deployment host and private, tightly controlled deployment repository/runner group. If a WSL rehearsal is required for coursework, obtain written instructor approval, use a disposable private lab repository with trusted contributors, and do not place personal credentials or production services in WSL. [GitHub Actions secure-use guidance](https://docs.github.com/en/actions/reference/security/secure-use).

#### WSL demonstration sequence (only after approval)

1. Instructor/repository administrator approves WSL as a substitute and establishes the private trusted deployment boundary; enable and verify `main` required checks first.
2. Owner enables Docker Desktop WSL integration for Ubuntu. From Ubuntu validate daemon and Compose versions and rerun the read-only Compose config check.
3. Prepare a WSL-native deployment workspace under the Linux filesystem (for example `~/invasion-deploy`); avoid running the Linux runner workspace from `/mnt/c` because cross-filesystem I/O is slower. Confirm C: has enough physical free space before exporting/building images.
4. Check `localhost:8080` remains unused; run the authorized isolated test deployment and verify `curl http://localhost:8080/health` returns the diagnostic/full revision. Confirm image label equals the same SHA.
5. Demonstrate passing CI then deployment, a failing regression run that blocks deployment, and rollback to a retained SHA image; capture workflow URLs, logs, image labels, health responses, and timings. Do not use the production `main` path until branch rules and runner authorization are explicitly approved.
6. Keep WSL and Docker Desktop online during the demo, record that this is workstation-local, and stop the local demo container afterward through the approved procedure.

### Create the required Ubuntu 24.04 VM (once storage and host acceleration are ready)

1. Obtain the official Ubuntu Server 24.04 LTS amd64 ISO and verify its SHA-256 against Ubuntu's published checksum file. In VirtualBox Manager create a Linux / Ubuntu (64-bit) VM named `Invasion-Deploy`, with 4096 MB RAM, 2 vCPUs, and a dynamically allocated VDI of at least 25 GiB on a volume with adequate free space.
2. Configure Adapter 1 as NAT. Under **Network → Port Forwarding**, add TCP rules: host port `2222` to guest port `22`, and host port `8080` to guest port `8080`, leaving host and guest IP blank unless the lab requires fixed addresses. Keep the web port restricted to localhost or the lab network with firewall rules; do not expose it publicly by default.
3. Attach the verified ISO and install Ubuntu Server 24.04 LTS. Use a named non-root administrator, install OpenSSH Server when prompted, enable security updates, and use the entire virtual disk. Do not install a desktop environment. Record the generated SSH host key fingerprint through the VM console.
4. After installation, remove the ISO, boot the guest, update packages, confirm Ubuntu release, 2 vCPUs, 4 GiB RAM, and at least 25 GiB disk, then verify host-to-guest SSH using `ssh -p 2222 <admin-user>@127.0.0.1`. Accept the host key only after checking its fingerprint in the console. If running on a remote lab workstation, replace `127.0.0.1` with its reachable address and have the administrator approve port exposure.
5. Configure UFW/host firewall to allow SSH only from the administrator/lab subnet and web port 8080 only from the intended lab network. NAT forwarding alone is not a firewall policy. Keep the VM isolated from unrelated credentials and workloads.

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

The repository is public. Live CI passed on `Sertin` in [run 47777528400](https://github.com/SafeWorm59/Invasion/actions/runs/47777528400); that verifies regression and Web artifact jobs, not branch protection or deployment. The repository owner reports that `main` branch protection is disabled and required status check enforcement is off; detailed administrative settings were inaccessible in the local audit (unauthenticated API returned HTTP 401). A branch filter or workflow `if` condition is not a sufficient security boundary for a persistent runner. Enable and verify protection before any trusted-main deployment setup.

### Public-repository threat boundary

- Pull-request code is untrusted and CI runs it only on GitHub-hosted ephemeral runners with `contents: read`; the workflow has no deployment job or configured secrets.
- Deployment is a separate `workflow_run` job gated to successful same-repository `push` runs on `main`. It retrieves the artifact for that run's exact SHA and checks out that same SHA. This gate is a code-level safeguard, not a replacement for protected `main`.
- The workflow actions are pinned to full commit SHAs and annotated with the release tags. `.github/CODEOWNERS` assigns workflow, deployment-script, and container changes to `@SafeWorm59`. Require code-owner review for those paths and require both CI checks before merge.
- A persistent self-hosted runner attached to a public repository is high risk. Public PR code must never reach it, and a compromised dependency/action or malicious code merged into `main` could execute with runner privileges. Workflow branch conditions alone do not protect the machine. Docker socket/group access is root-equivalent; a persistent host may retain files, credentials, and caches across jobs.
- Preferred arrangement: keep public CI on GitHub-hosted ephemeral runners and use a dedicated, patched, firewall-restricted Ubuntu VM with no unrelated credentials. For stronger trust separation, put deployment orchestration and the persistent runner in a dedicated private laboratory repository with tightly limited write access; transfer only a verified artifact and full source SHA through an authenticated, narrowly scoped mechanism. Protect the private deploy workflow and runner group, review every main change, and use deployment approval controls where available. If these boundaries cannot be maintained, do not register a persistent runner for the public repository.
- Because the repository is public, do not use `pull_request_target`, do not expose secrets to PR code, and never run public PR jobs on the deployment host. Apply Actions allowlisting/SHA pinning and code-owner review as defense in depth, not as runner isolation.
- In Actions settings, prefer an allowlist of only the required official actions and enable the full-length SHA pinning policy. Review action updates before changing pins. No remote setting or runner change was performed locally.

## 5. Demonstrate a successful deployment

1. From `Sertin` or a short-lived feature branch, create a small reviewable change and open a pull request targeting `main`. Do not merge as part of this audit.
2. Verify **Godot regression tests** and **Export Godot Web build** both pass; capture the PR URL, workflow URL, tested SHA, and artifact named `invasion-web-<full-tested-sha>`.
3. A repository administrator must first configure and verify `main` protection requiring PR review and both CI checks, and complete the runner trust-boundary review above. Until then, do not treat the merge button as protected.
4. An authorized maintainer merges the approved PR. The resulting trusted push to `main` runs CI and Web export. After the successful run completes, the separate deployment workflow may deploy that exact SHA and artifact to the configured runner.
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
2. Capture the failing **Godot regression tests** job, **Export Godot Web build** skipped because it needs the test job, and the merge button blocked by required checks. This merge block is demonstrable only after an administrator confirms required-check rules are active.
3. Verify that the deploy workflow did not run. Its `workflow_run` gate requires a successful `push` event from the same repository's `main`; a pull-request event is excluded even if its branch is named `main`.
4. Revert the intentional assertion on the feature branch and show CI passing before merging. Do not merge the failing branch or trigger deployment during the demonstration.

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

Use `docs/screenshots/CHECKLIST.md` to track captures. The successful live `Sertin` run is verified, but no screenshot was captured in this audit. Do not fabricate screenshots or remove warning/error details from evidence.
