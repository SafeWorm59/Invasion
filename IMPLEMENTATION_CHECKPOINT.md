# INVASION Gameplay Audit Checkpoint

## Current checkpoint â€” 2026-12-07 (Asia/Manila)

### Executive summary
- Completed local Level 5 airway navigation optimization, minion route caching/fail-safe movement, reproducible Godot CI, Web artifact pipeline, Docker deployment/rollback scripts, Android diagnostic export, and test/runbook documentation.
- Tester manually validated the diagnostic Android build's eight Level 5 navigation/gameplay checks (wall containment, safe spawns, corners, chamber travel, obstacle recovery, multiple minions, visuals, combat). Device profiling now confirms substantial frame-time lag across Levels 1â€“5; performance remains unresolved and no optimization has been applied.
- On-device PERF captures were collected on Huawei MGA-LX9 (Android 10, 720Ã—1600, 60 Hz) with no movement and no minions. Level 1: 7.5 FPS, 136.4 ms p50, 2890 draw calls; Level 2: 12.3â€“12.8 FPS, 78.3â€“80.3 ms p50, 433 draw calls; Level 3: 7.6 FPS, 127.8 ms p50, 327 draw calls; Level 4: 15 FPS, 66.7 ms p50, 654 average / 662 peak draw calls; Level 5: 7.5 FPS, 129.6 ms p50, 146.3 ms p90/p99, 540 draw calls. Entity populations differ by level; these are observations, not a one-variable controlled comparison. Genuine screenshots are saved under `docs/screenshots/android-level*-perf*.png`.
- PERF-on/off comparison on Level 5 showed the GLThread near 96â€“105% of one CPU core in both states, so the overlay does not explain the low FPS. Thermal status was normal (0), GPU about 47 Â°C and battery about 33â€“35 Â°C; thermal throttling is not supported by this sample. Main-thread, render submission, and GPU costs are not isolated, so no primary root cause is claimed.
- Read-only source review flagged `scenes/muscle_lining.gd` as the first Level 1 candidate: it serializes polygon geometry/transforms in `_process` and draws polygon+outline per generated lining cell. This correlates with 133 ms process time / 2,890 draw calls but is unproven. Proposed approval-gated change: retain editor rebuild behavior and static visuals, but build once at runtime and skip per-frame signature serialization; see `docs/CI-CD-RESULTS.md` for validation requirements.
- Latest focused Windows regressions passed sequentially: `lungs_navigation_test.gd`, `lungs_pathfinding_test.gd` (272/272 routes; graph build 182 ms, route batch including assertions 14,408 ms), `lungs_minion_routing_test.gd` (includes Level 5 host-cell spawn/boundary checks), and `performance_diagnostics_test.gd`. The Windows host had about 0.93 GiB free RAM before this sequence; no builds or test processes ran concurrently.
- Linux's earlier inconclusive route test was caused by the WSL profile's incomplete tutorial state pausing the SceneTree. The routing fixture now sets tutorial completion explicitly and restores the original profile state.
- Intermittent multiplayer ObjectDB/audio cleanup warnings were caused by test teardown timing; MusicManager teardown now waits for release. Repeated isolated checks and both final full suites emitted no cleanup warnings.
- The real Godot Web export built into a local Docker image. Homepage/resources, revision health endpoint, and manual plus automatic rollback paths passed isolated local container checks. Hosted GitHub Actions run 47777528400 passed on `Sertin`; remote settings, lab VM deployment, interactive browser gameplay, and live multiplayer were not run.

### Gameplay changes and evidence
- `scenes/lungs_navigation.gd` now uses 16 authored airway links instead of exhaustive all-pairs graph validation while retaining 49 graph nodes and clearance checks.
- `scenes/lungs_level.gd` owns and builds one shared navigation graph per gameplay level. `scenes/minion.gd` caches routes and waypoints, preserves target refresh behavior, and guards Level 5 movement against blocked/out-of-bounds trajectories.
- `tests/lungs_minion_routing_test.gd` exercises cached routes across chambers, actual host-cell spawning at a Level 5 anatomical and physical collision boundary, rejection of invalid spawns, and out-of-bounds fail-safe behavior.
- F3 on desktop or the mobile HUD's PERF button enables a two-second aggregated diagnostic report: average/current FPS, frame-time p50/p90/p99, process/physics time, draw calls, active nodes/bodies, static/render memory, immune/minion/chemical counts, and Level 5 route/geometry query rates. Instrumentation is off by default and counters only accrue while enabled.
- Latest headless 20-minion load sample: Windows average step 87.023 ms and physics monitor 504.396 ms; Linux average step 72.759 ms and physics monitor 421.054 ms. These synthetic headless timings indicate load in the test but do not establish Android FPS or isolate the rendering/CPU bottleneck.
- Existing headless stress results are not Android rendered-FPS measurements. For 20 minions, the recent Windows run reported 87.023 ms average step and 504.396 ms average physics monitor; these synthetic headless values are workload diagnostics, not device comparisons.
- Observed local pathfinding results: baseline graph build 6,838 ms; optimized build 103 ms (98.5% lower for these single runs); 272 chamber routes plus arbitrary-position route passed. Route-call total 2,048,619 Âµs, average 7,531 Âµs; batch including geometric assertions 8,559 ms. These are desktop headless measurements, not Android performance claims.
- Review [docs/CI-CD-RESULTS.md](docs/CI-CD-RESULTS.md) for exact check results and limitations.

### CI/CD and generated artifacts
- Added hosted-only test/build workflow and a separate post-success self-hosted deployment workflow. `actionlint` passed with full-SHA action pins; `.github/CODEOWNERS` now covers workflow, deployment-script, and Docker changes. Static review confirms Web build depends on tests, deployment is limited to successful same-repository `push` on `main`, downloads the artifact for that exact tested SHA, and PR code cannot enter the self-hosted deploy job.
- Added pinned Godot 4.7 installer/checksum verification and selective Web template downloader, test runner, NGINX container, Compose service, health-checking deploy script, and rollback script.
- Windows Web export produced ignored output at `builds/web/`; actual image and isolated rollback were validated locally. Interactive browser runtime is not proven: Edge headless downloaded the complete 44,299,575-byte export, but Computer Use could not establish the current Windows browser URL and stopped.
- Prior diagnostic APK `builds/android/Invasion-diagnostic-20261207-062217.apk`: 32,998,917 bytes, SHA-256 `19AB020A7A08FB8177BBB79CB83DF4D985DFDB20FF7CD2C1538B47A149045CD0`; v2/v3 verified and installed on Huawei MGA-L29. Tester reports all eight Level 5 checks passed on that build. Latest profiling APK [builds/android/Invasion-diagnostic-20261207-083523.apk](builds/android/Invasion-diagnostic-20261207-083523.apk): 33,042,616 bytes, SHA-256 `8AB1723328F619A746887BB5DF34A5611ED48264D6C1F499E5D1FB319E5B9CED`; v2/v3 verified with matching certificate and installed via `adb install -r` without clearing data. First launch was behind the lock screen and did not reach interactive gameplay.
- No screenshots were fabricated; `docs/screenshots/CHECKLIST.md` records evidence still requiring real GitHub/host captures.

### Repository / authorization state
- Branch remains `Sertin`; no staging, commit, push, merge, tag, release, or deployment was performed.
- Pre-existing dirty files and untracked user content remain preserved. Do not reset or clean the working tree.
- Automated checks authorized by the user were run locally; hosted CI is verified in run 47777528400. No runner registration, GitHub setting change, merge, tag, or production deployment occurred. GitHub repository is public with default `main`; owner reports main protection and required-check enforcement are disabled, while detailed settings remain inaccessible. WSL Ubuntu 26.04.1 exists but Docker is not integrated; it is not identified as a dedicated deployment host. VirtualBox lists three inaccessible guest entries and a running Kali guest; no Ubuntu VM can be identified from them. No local Actions runner service was found. A dedicated Ubuntu server and remote runner status require lab/GitHub admin confirmation.

### CI workflow validation update â€” 2026-12-07 (Asia/Manila)
- Enabled push-triggered CI for `Sertin` and `main`; pull-request CI still targets `main`. Workflow changes were committed and pushed only to `Sertin`.
- The first hosted run (commit `fa8db10133a75631c7e3d8b5af002bb7062dfada`) passed regression tests but failed Web export because the clean GitHub runner did not have `builds/web`; Godot reported that the target folder did not exist or was inaccessible.
- Added a `mkdir -p builds/web` step before export in `.github/workflows/pipeline.yml`. The workflow-only fix is commit `dd3f2144f570278aaa4e451d328e630ef4b26832` (`Create Web export directory in CI`), pushed normally to `origin/Sertin`.
- Local actionlint v1.7.12 and `git diff --check` passed after the fix. The checked-in deploy workflow remains restricted to successful same-repository push runs on `main`, retrieves the artifact for the exact tested SHA, and is the only workflow using `[self-hosted, linux, invasion-deploy]`.
- Hosted rerun after the fix: [Invasion CI run 47777528400](https://github.com/SafeWorm59/Invasion/actions/runs/47777528400), push event on `Sertin`, tested SHA `dd3f2144f570278aaa4e451d328e630ef4b26832`. `Godot regression tests` and `Export Godot Web build` both completed successfully; export verification and artifact upload passed. Artifact `invasion-web-dd3f2144f570278aaa4e451d328e630ef4b26832` was created (15,074,964 bytes; SHA-256 `e3750878369f01eb543a0d98ff389b0c7cb11bc18667ef9a421073d1627cb077`). No self-hosted job or production deployment ran.
- After push and fetch, local `Sertin` and `origin/Sertin` both point to `dd3f2144f570278aaa4e451d328e630ef4b26832`. This CI validation update is local documentation and is not part of the workflow-only commit.

### Deployment infrastructure audit â€” 2026-12-07 (Asia/Manila)
- Read `docs/LAB-DEPLOYMENT-RUNBOOK.md`, `docs/CI-CD-RESULTS.md`, and the existing paper/screenshot checklists. Refreshed those documents with actual live CI evidence and current infrastructure findings; gameplay source was not modified. The earlier uncommitted checkpoint update was preserved.
- VirtualBox 7.1.6 is installed. Inventory shows three inaccessible VM registrations and one running Kali guest; no usable Ubuntu 24.04 deployment VM exists. WSL has Ubuntu 26.04.1 LTS and `docker-desktop`; Ubuntu WSL has Git, curl, and OpenSSH but no Docker command/integration. It is not a dedicated server.
- Windows has Docker Desktop 4.100.1 / Engine 29.9.3 and Compose v5.7.1; Docker daemon responds. `docker compose -f deploy/compose.yaml config` passes with explicit full SHA image tag, and `docker build --check -f deploy/Dockerfile deploy` passes. Deploy/rollback shell scripts pass `bash -n` in WSL. No production deployment or runner registration was performed.
- Windows Git 2.47.0, curl 8.22.0, and OpenSSH client 9.5 are present. No SSH endpoint/credentials were supplied, so remote connectivity remains untested. Host RAM is 16,469,532,672 bytes (~15.3 GiB), 16 logical processors; C: has 10.6 GiB free and is insufficient for a new 25 GiB VM disk. No other mounted drive was reported. WMI reports the Ryzen 7 5700U but did not expose VM monitor/SLAT support; verify VirtualBox acceleration before provisioning.
- The public repository's `main` branch protection could not be read: unauthenticated GitHub REST returned HTTP 401. Required checks/review rules are therefore unverified. Public-repository persistent-runner risk is documented in the runbook; prefer GitHub-hosted CI plus an isolated deployment VM and, where feasible, a private laboratory deployment repository.
- The available evidence supports the CI stage only: run 47777528400 on `Sertin` passed regression, export, verification, and artifact upload at SHA `dd3f2144f570278aaa4e451d328e630ef4b26832`; no PR merge, main push, runner job, or lab deployment has occurred. No screenshots were captured. Exact next human action: have the lab administrator identify/provide a suitable Ubuntu 24.04 host or approved storage/virtualization for the VM, and have a repository administrator authenticate and verify `main` protection before any runner setup.

### Task 291 â€” read-only Windows storage and virtualization audit (2026-12-07)
- C: measured 475.67 GiB total, 465.30 GiB used, 10.37 GiB free (11.14 GB decimal). The only other visible volume is the 1 GiB Recovery partition (0.19 GiB free). Reaching the requested 40 GB decimal target requires 26.88 GiB additional; a conservative 40 GiB target requires 29.63 GiB.
- VirtualBox 7.1.6 hostinfo reports hardware virtualization and nested paging support; the running Kali guest has hardware virtualization and nested paging enabled, 2 vCPUs, and 4 GiB configured RAM. Hypervisor is active in Windows. Kali's `VBox.log` reports the NEM â€œSnail execution modeâ€ and says VirtualBox cannot run at full potential. Do not disable Hyper-V casually because WSL2 and Docker Desktop rely on it. No VM setting was changed. Three inaccessible VirtualBox registrations point to missing `.vbox` configurations; `VBoxManage list hdds` lists only Kali's disk, so no recoverable storage was identified for those references.
- Preserve the running Kali VM: its VDI has 82,015 MB virtual capacity and occupies 27.321 GiB on disk. Ubuntu WSL VHDX is 1.704 GiB; Docker Desktop data VHDX 4.523 GiB and main WSL VHDX 0.094 GiB. The Ubuntu WSL filesystem has large virtual capacity but is not a separate physical disk. No WSL disk was changed or compacted.
- Downloads review identified three older APKs in `Invasion-Builds` (94.38 MiB) and three non-diagnostic project-root APKs (92.35 MiB), all with distinct hashes except one 31.46 MiB temp copy that exactly matches `Invasion-Lungs-Optimization-20261207-005229.apk` (SHA-256 `CD2A98B8...`). Two 91,951,920-byte videos are exact duplicates (SHA-256 `92EDBFF4...`), one copy represents 87.69 MiB. Project source backup folders (5.2 MiB each) and both diagnostic APKs (62.98 MiB together) are retained. A 6.32 MiB unknown temp file is not considered safe to remove. No Downloads/project/temp files were removed.
- Godot 4.7 templates occupy 444.87 MiB. Docker reports 1.958 GB images with only 4.59 MB reclaimable; build cache is 1.005 GB total, 597.1 MB reclaimable. No Docker data was removed. `C:\\Windows\\Temp` had no immediate files; recursive temporary subfolders were not cleared. A full recursive Downloads sizing scan was stopped when it ran slowly; targeted APK, Kali disk, and named project-folder measurements completed.
- Approval-gated candidate recovery: five unique non-diagnostic old APKs (155.27 MiB) plus one copy of an exact duplicate APK (31.46 MiB), one duplicate video (87.69 MiB), and reclaimable Docker build cache total about 0.824 GiB (an unidentified 6.32 MiB temp file excluded). Even that would leave about 12.02 GB free, still 27.98 GB below the requested target. It is not sufficient; use external storage with at least 40 GB free (prefer 50+ GB) or a dedicated lab Ubuntu server.
- Windows had 574 MiB free physical memory while Kali was running. Do not start a second 4 GiB guest under this pressure. Schedule VM installation only when adequate RAM is available without stopping Kali, or use a separate lab host. The host has 15.34 GiB RAM and 16 logical processors.
- The repository owner reports `main` protection is disabled and required status-check enforcement is off; detailed administrative settings were inaccessible. No runner registration, merge, branch-rule change, cleanup, disk compaction, VM stop, or deployment occurred. Exact next action: provide an approved external volume with >=40 GiB free or identify the lab server, and have a repository administrator enable and verify `main` protection and required CI checks before runner planning continues.

### Task 292 â€” alternative WSL deployment assessment (2026-12-07)
- WSL 3.0.5.0 / kernel 6.18.58.1; Ubuntu 26.04.1 LTS on WSL2, not Ubuntu Server 24.04. `/etc/wsl.conf` already enables systemd; PID 1 is systemd and `systemctl is-system-running` reports `running`. No `.wslconfig`; Ubuntu reports 16 CPUs, 7.4 GiB memory, 6.0 GiB guest-available, and 955 GiB apparent root free, while its actual C:-backed VHDX is 1.704 GiB. Windows free physical memory was 346 MiB.
- Docker Desktop 4.100.1 is running in WSL2 engine mode, but per-distro Ubuntu integration is unavailable. The Windows Docker CLI is visible in WSL PATH; `docker version` fails to connect and explicitly requests enabling integration. The WSL Compose attempt used the Windows plugin and failed mapping `/mnt/c/...` to `C:\\mnt\\c\\...`. Docker Desktop's integration has not been enabled and no packages/settings were changed. Intended user procedure is Settings â†’ Resources â†’ WSL Integration â†’ Ubuntu â†’ Apply, then verify Linux-native CLI and daemon.
- No listener is using port 8080 in Windows or Ubuntu. Ubuntu has no `openssh-server`/`ssh.service`; no Actions runner service exists. Docker Desktop's `AutoStart` is false. WSL systemd can manage a runner service, but distro lifecycle, Windows sleep/restart, Docker Desktop startup, and localhost-only default forwarding make it a fragile workstation runner. Any LAN reachability requires further network/firewall configuration.
- The existing Compose/NGINX deploy, `/health`, revision image labels, and rollback are technically compatible with WSL after Docker integration. This combination was not launched or deployed. GitHub-hosted CI and successful-main workflow gating can remain unchanged; failed-test deployment gating works, but branch protection/status checks are reported disabled, so PR merge protection does not currently work.
- Assessment: WSL is feasible for an instructor-approved local proof-of-concept only, not a compliant replacement for the specified dedicated Ubuntu 24.04 server. It misses OS/server role, 2-vCPU/4-GB caps and 25-GB dedicated disk, has no SSH server, shares Windows storage/resources, and may sleep/offline. Do not attach a persistent self-hosted runner to the public repository; use hosted CI plus an isolated private lab deployment environment. No runner registered, no merge, no deployment, no WSL configuration changes. Detailed option and exact post-approval checks are in `docs/LAB-DEPLOYMENT-RUNBOOK.md`.

### Remaining work and handoff
1. Android diagnostic profiling is now captured across all five levels. Performance remains unresolved. The user requested that code changes stop after measurement pending approval of a specific gameplay change. Next: review the evidence and approve a proposed optimization before implementation; do not describe lag/navigation as resolved until post-change gameplay is validated.
2. Use [docs/LAB-DEPLOYMENT-RUNBOOK.md](docs/LAB-DEPLOYMENT-RUNBOOK.md) to provision/identify the Ubuntu host and runner, then activate Actions and branch protection with repository-owner authorization; capture real workflow, failure-gate, deployment, and rollback evidence.
3. Manually open the Web export in a supported browser and verify single-player interaction; headless browser evidence only confirms resource download.
4. Review `docs/IEEE-PAPER-OUTLINE.md` and add verified research citations before drafting the paper; collect genuine screenshots per `docs/screenshots/CHECKLIST.md`.

## Historical checkpoint before resumed implementation

## Status
Work is paused at the user's request. No further code changes or test runs should be made until work resumes. No APK was exported, and no commit or push was made.

## Repository state
- Branch: `Sertin`
- HEAD: `31d3f81` (`Fixed Dendritic Cells`)
- Existing source/test changes are uncommitted and must be preserved.
- APKs and unrelated working-tree content were not deleted or changed.

## Original-design baseline
- `af23331` is the repository's initial project commit and the baseline candidate inspected.
- It is not a complete, approved five-level baseline: Levels 2-5 were introduced in later commits (`9dbedd0`, `351641b`, and `5c9670e`), and later commits further revised level environments.
- The history confirms substantial historical level/environment additions and revisions, but does not establish which later differences were approved versus unwanted. No level restoration or global rollback was attempted.
- Before restoring any level design, obtain approval for a per-level baseline/reference. Level 1's full approved visual/layout reference also remains unconfirmed.

## Completed fixes and findings
- Added deterministic ring-based minion formation slots and evenly spaced replication spawn angles.
- Added lightweight separation steering, sampled every 0.20 seconds and applied between samples. Coincident minions use a stable direction rather than random jitter.
- Put minions on physics layer 2 while retaining their layer-1 wall mask. The Virus remains on layer 1/mask 1, so it does not collide with allied minions but continues to collide with walls and immune bodies on layer 1.
- Expanded immune-cell collision masks to include minions on layer 2; antibody projectiles also include that layer. Group-based immune targeting and damage remain in place.
- Restored multiplayer manual host-cell exit in the shared Virus interaction path and changed the HUD back to `EXIT` while inside. Replication continues; the existing replication completion behavior remains.
- Synchronized transition type and visibility in Virus cell state.
- Confirmed a combat targeting defect in Neutrophil and Macrophage: their live `target` was refreshed during attack windup, so an attack could hit a different, newly closer entity than the one the animation began against. Both now retain the windup target; a focused regression was added.
- Required collective restraint counts remain: Neutrophil 3, Macrophage 5, Dendritic Cell 3, B Cell 4, NKT Cell 4.
- An intermediate failed combat-test fixture emitted ObjectDB/resource leak warnings because its temporary nodes were attached to a freed test scene. The fixture was isolated and the combat suite subsequently passed without leak warnings. This does not resolve the earlier reported application lifecycle warning across scene transitions/disconnects.

## Current modified files
- `IMPLEMENTATION_CHECKPOINT.md`
- `scenes/antibody_projectile.tscn`
- `scenes/b_cell.tscn`
- `scenes/cell.gd`
- `scenes/dendritic_cell.tscn`
- `scenes/hud.gd`
- `scenes/macrophage.gd`
- `scenes/macrophage.tscn`
- `scenes/minion.gd`
- `scenes/neutrophil.gd`
- `scenes/neutrophil.tscn`
- `scenes/nkt_cell.tscn`
- `scenes/player.gd`
- `scripts/multiplayer_session.gd`
- `tests/enemy_collective_combat_test.gd`
- `tests/host_cell_interaction_test.gd`
- `tests/minion_multiplayer_command_test.gd`
- `tests/minion_navigation_test.gd`

## Test status
Results below are the last observed outputs; tests are not all current against the latest edits.

| Suite/check | Last observed result |
|---|---|
| Headless editor validation | Passed before the latest collision/combat edits; must be rerun |
| `music_manager_test.gd` | Passed before latest edits |
| `minion_multiplayer_command_test.gd` | Passed after minion layer/mask changes |
| `enemy_collective_combat_test.gd` | Passed after the target-lock fix and isolated fixture; no resource warnings in that run |
| `multiplayer_arena_objective_test.gd` | Passed before latest collision/combat edits |
| `pause_menu_test.gd` | Prior checkpoint reports pass across Levels 1-5; not run for this audit |
| `exit_navigation_test.gd` | Passed before latest collision/combat edits |
| `batch_update_test.gd` | Passed before latest collision/combat edits |
| `network_performance_test.gd` | Passed before latest collision/combat edits |
| `chemical_signaling_test.gd` | Not run for this audit |
| `minion_navigation_test.gd` | Movement checks for 1, 5, 10, and 20 minions did not report failures, but the suite failed two host-area/entry-exit assertions in the custom physics fixture. The latest attempted rerun was interrupted; current result is unknown. |
| `host_cell_interaction_test.gd` | Earlier manual single-player/multiplayer transition assertions passed. An actual Area2D detection assertion was added afterward; the latest attempted run was interrupted, so its current result is unknown. |
| `performance_load_test.gd` | Prior run passed: physics averages were 1.623 ms (1 minion), 7.497 ms (5), 7.948 ms (10), and 14.016 ms (20). These are not post-fix measurements. |
| `git diff --check` | Passed after the recorded source changes; rerun after resuming edits |

The full 12-suite set has not been completed against the current tree. No before/after profile or system-level timing comparison was completed. Do not claim a measured performance improvement.

## Unresolved issues / exact remaining tasks
1. Get approval for the original per-level design baseline; compare the five levels' layouts, environments, placements, characters, animations, HUD, and gameplay against that reference. Restore only approved differences.
2. Diagnose why the custom minion physics fixture did not observe host-cell Area2D body entry; verify actual runtime area detection and manual entry/exit. Fix production code only if the defect reproduces outside the fixture.
3. Add/complete physical simulations for FOLLOW, DEFEND, CAPTURE, surrounded movement, narrow corridors, host-cell transitions, and immune attacks. Current movement assertions cover 1/5/10/20 minions; mode-specific spacing and overlap metrics remain unverified.
4. Verify real multiplayer client and host manual entry/exit over a live connection, including mobile input, eight-second replication, minion production, synchronized state, objective count, and victory gating. Current automated coverage does not prove live client networking.
5. Profile minion separation, collision, immune targeting/restraint, navigation, chemical signaling, redraws, and network synchronization under identical conditions. Compare against the prior load measurements; optimize only measured bottlenecks.
6. Reproduce and trace ObjectDB/resource warnings through level transitions, pause, restart, multiplayer disconnect, and return to menu. The isolated test-fixture leak was fixed; application lifecycle cleanup is still unverified.
7. After resuming and addressing the fixture issue, run all 12 requested suites, inspect full output for script errors/assertions/resource warnings, run headless editor validation and `git diff --check`, and record exact results.
8. Perform Android hardware testing for touch interaction, multiplayer exit, Level 5 performance, and device-specific resource cleanup. No Android performance claim is supported yet.

## Latest checkpoint â€” Task 278.1 (2026-12-07, Asia/Manila)

This update supersedes earlier statements in this file that Android profiling or optimization was still pending. The approved Level 1 runtime geometry-cache optimization and temporary debug Android comparison controls are now implemented and tested. Android lag remains unresolved; no rendering architecture rewrite was made.

### Implementation and regression

- `scenes/muscle_lining.gd` builds static lining geometry once at runtime and no longer schedules per-frame geometry-signature construction. Editor-time signature checks/rebuilds remain. `invalidate_geometry_cache()` is the explicit invalidation path if Floor/Pocket1 polygons/transforms, the lining transform, or geometry-driving exported values change at runtime. No such runtime mutation was found in current Level 1 flow. Collision/navigation sources are unchanged.
- Synthetic `_process` timing fell from 57.219 Âµs to 0.462 Âµs per explicit call (about 99.2%); runtime `_process` is now unscheduled, so this is not an app-frame measurement. Editor rebuild and explicit invalidation tests pass.
- `scenes/hud.gd` and new `scenes/performance_diagnostic_controls.gd` add reversible debug-Mobile-only modes for 75% content resolution, lining, ShaderMaterial items, immune visuals, HUD/minimap, particles, and PERF UI. Changes restore on mode switch/scene exit. PERF-UI suppression keeps sampling active and logs `ANDROID_PERF_SAMPLE`.
- New focused tests: `tests/muscle_lining_cache_test.gd` and `tests/performance_diagnostic_controls_test.gd`.
- Complete Windows suite: 20/20 scripts passed sequentially, including all 272 Level 5 routes, Level 5 routing/host-cell collision-boundary spawns, host-cell interaction/minion production, multiplayer tests, and pause tests across Levels 1â€“5. Headless editor validation passed. Focused editor-mode lining test passed. Final `git diff --check` passed; Git only reported the existing CRLF-to-LF working-copy warnings.
- Linux suite blocker: read-only Ubuntu WSL reports Ubuntu 26.04.1, but no `godot`, `godot4`, or `godot-mono` executable is on PATH. No package was installed and WSL was not changed.

### Controlled Android comparisons

Device: Huawei MGA-LX9, Android 10, 720Ã—1600 at 320 dpi, 60 Hz. Samples were stationary, at the same camera position within a level, with zero minions. Level 1 had 12 immune cells; Level 5 had 31. Each PERF window is two seconds.

| Level 1 mode | FPS avg/current | Frame p50/p90/p99 ms | Process/physics ms | Draw calls avg/peak |
|---|---:|---:|---:|---:|
| Native, PERF on | 7.5/7 | 139.6/140.0/140.0 | 136.89/1.80 | 2892/2892 |
| 75% render content size | 7.5/7 | 138.3/140.3/140.9 | 132.80/1.90 | 2888/2888 |
| Lining hidden | 60/60 | 16.7/16.7/16.7 | 15.82/4.59 | 132/132 |
| Shader items hidden | 7.5/7 | 126.6/143.1/143.8 | 136.54/2.15 | 2892/2892 |
| Immune visuals hidden | 7.5/7 | 128.6/142.4/142.4 | 138.05/2.22 | 2892/2892 |
| HUD/minimap hidden | 7.5/8 | 137.0/139.2/142.1 | 130.55/1.74 | 2808/2808 |
| Particles hidden | 7.5/7 | 135.8/136.4/136.4 | 131.36/1.72 | 2872/2872 |
| PERF UI hidden | 7.5/7 | p50 128.8â€“129.3; p90 141.7â€“144.8; p99 145.1â€“145.6 | 133.83â€“141.19 / 1.93â€“3.13 | 2886â€“2888 |

Hiding Level 1 lining removed about 2,760 draw calls and raised the observed rate from 7.5 to 60 FPS with the same level/camera/population. This is diagnostic suppression, not a proposed feature removal. Resolution, shader, immune-visual, HUD/minimap, particle, and PERF-UI modes did not materially improve Level 1 FPS. The runtime cache change alone left draw calls unchanged and did not fix lag.

| Level 5 mode | FPS avg/current | Frame p50/p90/p99 ms | Process/physics ms | Draw calls avg/peak |
|---|---:|---:|---:|---:|
| Native, PERF on | 7.5/7 | 133.3/143.8/144.2 | 27.21/33.47 | 541/541 |
| 75% render content size | 7.5/6 | 130.9/147.4/147.6 | 24.58/59.59 | 522/542 |
| Wall lining hidden | 7.5/6 | 131.2/139.7/146.0 | 25.07/46.99 | 382/517 |
| Shader items hidden | 7.5/7 | 136.4/146.3/147.4 | 20.47/29.83 | 330/541 |
| Particles hidden | 7.5/6 | 133.3/134.8/138.9 | 18.47/38.56 | 526/542 |

Level 5 lining and shader suppression changed image/draw-call load but FPS stayed about 7.5. Static wall and ShaderMaterial rendering alone therefore do not explain the lag. Later Level 5 immune/HUD windows overlapped a newly visible Android system/PiP overlay and had unstable FPS; those are excluded from causal conclusions.

A valid Level 3 native sample measured 7.5/7 FPS, frame p50/p90/p99 130.0/144.7/147.6 ms, process/physics 16.60/32.78 ms, draw calls 332 average/337 peak, 27 immune cells, zero minions, and 24 chemical signals. Later shader samples ended in Game Over and are discarded. The larynx tissue ColorRect's cavity SDF/noise shader, immune-cell physics, and minimap remain candidates; no one component is identified as the sole cause. Earlier thread profiling showed GLThread at 96â€“105% of one core and the GPU backend thread at 0â€“4%, consistent with a CPU-side rendering/driver submission candidate, not proof. Thermal status remained normal (0); latest GPU temperature was 51 Â°C.

Separate Level 1 movement windows were 7.5/7 FPS both before and after the cache change. Baseline: p50/p90/p99 128.3/144.4/144.6 ms, process/physics 136.34/3.44 ms, 2,890 draw calls. Cache APK: 130.4/145.3/148.4 ms, 156.32/4.44 ms, 2,890 draw calls. No movement improvement was measured.

### Diagnostic APK and next decision

- Final APK: `builds/android/Invasion-diagnostic-20261207-2242-controls-hudfix.apk`; 35,050,878 bytes; SHA-256 `52219CF7AC25F523A1680012CFD238C33E6569764418789F0F338E417A737F25`.
- `apksigner` verified v2 and v3. Certificate SHA-256: `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`. `adb install -r` succeeded; no uninstall or app-data clear. Previous APKs remain. Normal rendering/HUD and PERF-off state were restored after captures.
- No commit/push, CI/deployment change, pathfinding/navigation edit, or feature removal occurred.
- Evidence supports a separate Level 1 static-lining rendering experiment with batched geometry/mesh submission: current per-cell drawing accounts for most draw calls, while one-time geometry caching does not batch draw commands. This separate architecture change needs approval and must preserve visuals, anatomical boundaries, and collision behavior.
- Exact next action: approve or decline a separate Level 1 batching prototype. Android lag remains unresolved; Level 3 shader attribution and live multiplayer gameplay remain open.

### Clean Android package correction — 2026-12-08

The earlier 22:42 APK export bundled local validation/browser-profile and documentation assets. It is retained on disk but is superseded for use by the clean export below. The Android preset now excludes `builds/validation/*` and `docs/*`; `aapt list` confirms zero validation, browser-profile, and docs entries in the clean APK. Gameplay and CI workflow files were not changed by this correction.

- Clean diagnostic APK: `builds/android/Invasion-diagnostic-20261208-0004-controls-clean.apk`, 33,003,208 bytes, SHA-256 `65A1608CEF5CE8714FE4F68A3602FD38245F309F2F009959C638B71628A54FA7`.
- Signature: v2 and v3 verified; certificate SHA-256 `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`.
- Installed using `adb install -r` with success. `firstInstallTime` stayed `2026-11-25 10:17:49` and `lastUpdateTime` became `2026-12-08 00:06:02`; no uninstall or app-data clear occurred. Earlier APKs remain untouched.
- A post-install launch check is inconclusive because Android had relocked the phone and placed the app behind the keyguard/Doze. The captured black screen is not evidence of an application defect or successful gameplay launch. Wake and unlock the Huawei to complete that check.

### Task 278.2 — Level 1 batched lining prototype (2026-12-08)

The approved alternate renderer is implemented in `scenes/muscle_lining.gd`. It builds one fill mesh and one nucleus mesh plus one batched antialiased outline command from the same rounded polygons used by the retained original per-cell renderer. It preserves source Floor/Pocket1 geometry, generated cell positions and dimensions, colors, outline width/AA, nuclei geometry, and collision/navigation inputs. An explicit runtime cache invalidation method remains available for intentional Floor/Pocket1 polygon/transform or appearance/geometry export changes. The editor signature now observes all geometry and appearance inputs. The debug-mobile diagnostic controller adds a reversible `ORIGINAL LINING` mode; baseline restores the batched renderer.

This is a prototype, not yet visually or performantly validated on Android. The design reduces lining draw submissions from three draw commands per cell to two mesh submissions and one outline command in the CanvasItem draw path. Android PERF draw-call counts are pending; no FPS gain is claimed. Geometry creation and collision sources are unchanged, and no pathfinding, enemy population, multiplayer, CI/CD, or deployment code was changed for this task.

- Focused `muscle_lining_cache_test.gd`: PASS; generated mesh has matching cell count and expected 28-point rounded body outlines/fills and 12-point nucleus geometry; original and batched renderer selection both work; explicit cache invalidation and runtime no-signature behavior pass. Measured explicit runtime `_process` call average: 0.476 microseconds in the final full-suite run. This is a method microbenchmark, not an application frame-time improvement.
- Focused `performance_diagnostic_controls_test.gd`: PASS; original-renderer mode restores batched mode on baseline.
- Complete Windows regression suite after final source changes: 21/21 scripts passed sequentially, including all 272 Level 5 routes, Levels 1–5 exit/pause coverage, host-cell and minion collision checks, multiplayer command/objective/network tests, performance diagnostics/load, and minion wall probe. `git diff --check` reported no whitespace errors; Git printed only existing CRLF-to-LF warnings for previously modified checkpoint files. Headless editor import completed with pre-existing duplicate UID warnings for archived Web PNG files under `builds/validation`.
- Final diagnostic APK: `builds/android/Invasion-diagnostic-20261208-010358-L1-batched-final.apk`, 33,007,304 bytes, SHA-256 `F7912A2ED736EFF1975BF3D260FBF269C0C0AAA9F6F36982FEB91B9AD0AE694E`. `apksigner` verified v2/v3 with one signer (certificate SHA-256 `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`). Installed with `adb install -r`; no uninstall/data clear. Prior APKs retained. The earlier 00:58 build was superseded and also preserved.
- Android comparison is blocked pending an awake, unlocked handset with Invasion open on Level 1. At the last check the Huawei MGA-LX9 was connected but keyguard-locked/asleep; ADB install succeeded and the app launch stayed behind keyguard. Consequently, batched FPS, draw calls, frame percentiles, appearance parity, and Android rendering errors remain unmeasured. Existing same-device baseline remains 7.5 FPS/2,892 calls native and 60 FPS/132 calls lining hidden.
- Levels 2–5 were not changed. Previously recorded independent evidence remains: Level 2 12.3–12.8 FPS/433 calls; Level 3 7.6 FPS/327 calls; Level 4 15 FPS/654 average calls; Level 5 7.5 FPS/540 calls. The lining batching prototype is scoped only to Level 1; later level investigation is pending completion of the Level 1 on-device comparison.

Exact next human action: wake and unlock the Huawei, open this installed diagnostic build on Level 1, enable PERF, and leave the player stationary so matched original/batched captures can be taken. Do not treat the Level 1 target as met until those captures confirm FPS, frame/process/physics timing, draw calls, and visible appearance.

### Task 278.2 — actual Huawei Level 1 A/B follow-up (2026-12-08)

The installed `Invasion-diagnostic-20261208-010358-L1-batched-final.apk` was launched on the Huawei MGA-LX9 (Android 10; 1600×720 landscape). PERF remained enabled. Each valid comparison used the same stationary player/camera and 12 immune cells with zero minions. The system floating overlay remained visible outside the lining sample area. The original-renderer first transition window (average calls partially accumulated during switching) was discarded; the stable original sample is recorded below.

| Renderer state | FPS avg/current | Frame p50/p90/p99 (ms) | Process/physics (ms) | Draw calls avg/peak |
|---|---:|---:|---:|---:|
| Batched, first stationary window | 8.5/8 | 116.7/124.4/130.6 | 118.75/3.45 | 150/150 |
| Original per-cell renderer, stable | 7.5/7 | 137.5/137.9/137.9 | 132.96/2.25 | 2892/2892 |
| Lining hidden, stationary window | 8.5/8 | 117.2/118.1/124.2 | 110.75/3.45 | 147/147 |
| Batched, return-to-baseline window | 8.6/9 | 115.3/116.7/116.7 | 109.07/3.08 | 151/151 |

The stable batched/original comparison reduced recorded draw calls from 2,892 to 151 (94.8%), improved average FPS from 7.5 to 8.6 (about 14.7%), and reduced p50 frame time from 137.5 to 115.3 ms. This remains far below the required 30 FPS. Hiding lining in this session produced 8.5 FPS/147 calls, so it also did not approach the previously recorded 60 FPS/132-call hidden reference. That discrepancy means the earlier hidden reference was not reproduced under this session's runtime/device state and needs investigation; do not infer that lining batching alone resolves the Level 1 bottleneck.

Visual inspection of the stationary batched and original screenshots found the same rounded cell placement, pink fill, outline, and nuclei at the captured camera position; no obvious parity defect was seen. This is an on-device visual check, not a pixel-diff proof. No Godot rendering error was found in the captured device log window. The final game was left in batched baseline mode with PERF on. Evidence images are in `builds/validation/android-l1-batched-final-sample.png`, `android-l1-original-sample2.png`, and `android-l1-diag-mode2.png`.

Because the batched renderer did not pass 30 FPS, the condition to proceed with Levels 2–5 was not met; those level-specific investigations were not started in this follow-up. No further APK export was needed, no source changes were made during device comparison, and no commit or push occurred. Existing Level 2–5 measurements remain the prior checkpoint evidence only.

Exact next action: investigate the Level 1 residual process-time bottleneck and why the prior lining-hidden 60 FPS result did not reproduce under this session, then run another controlled L1 comparison before opening Level 2–5 optimization work.

### Task 278.3 — Android lag root-cause isolation (2026-12-08)

This checkpoint supersedes the earlier statement that Levels 2–5 profiling had not started. The approved batched Level 1 renderer remains intact. The test shows a reproducible environment/rendering-path cost, but does not identify one code component as the sole cause. No gameplay optimization was justified by the evidence, so none was added.

#### Reproducibility and device state

- Device: Huawei MGA-LX9, Android 10; package `com.example.invasion`, version 1.0.0 / versionCode 1. Physical display 720×1600 at 320 dpi, 60 Hz; game rendered landscape at 1600×720. Rendering backend is Godot Compatibility/OpenGL. No explicit project max-FPS or VSync override was found.
- The newly exported debug APK was installed with `adb install -r`; the app was force-stopped and restarted without uninstalling or clearing data. First-install timestamp was preserved. After sampling, the app was restarted to leave diagnostic suppression inactive.
- At the clean-run start: battery saver off, battery 100%, Android thermal status 0; GPU/CPU thermal sensors were in the low-to-mid 50 °C range. CPU frequency was observable (one sampled little core 960 MHz; big cores about 1.997 GHz). The window showed no Huawei floating overlay and no PiP for Invasion. Background load was not fully isolated, so it remains a condition difference that cannot be ruled out for the historical run.
- Actual game samples were stationary with no minions. Level 1 had 12 immune cells; Level 2 had 24; Level 3 had 27; Level 5 had 31. Mode transitions produced one mixed/outlier window (14.7 FPS, p50 42.1 ms, p90 136.1 ms); it is retained as a transition sample and excluded from steady-mode summaries.

#### The earlier 60 FPS result

The historical 60 FPS “lining hidden” result was **not reproduced** in the actual Level 1 scene: after restart, batched base measured 8.2–8.3 FPS across three consecutive five-second windows (p50 119.9–121.1 ms, p90 124.4–125.0 ms, p99 128.7–132.5 ms, process 110.65–115.60 ms, physics 3.35–4.25 ms, 150–151 calls). The preceding lining-hidden comparison had measured 8.5 FPS / 147 calls. The earlier 60 FPS figure is reproduced by the newly isolated **empty debug scene**, not by a gameplay scene. This makes a scene/mode/sample mismatch the leading explanation for the discrepancy, but the exact historical capture state was not recorded well enough to prove that explanation.

#### On-device minimal workload ladder

Three five-second windows were collected per ladder stage. All retain the same diagnostic control overlay; the environment uses the Level 1 scene/camera reference position. Values below are observed ranges, not a synthetic combination of independently chosen best values.

| Stage | FPS | Frame p50/p90/p99 (ms) | Process / physics (ms) | Draw calls | Result |
|---|---:|---:|---:|---:|---|
| Empty diagnostic scene | 59.8–60.0 | 16.67 / 16.67 / 16.67–18.06 | 14.8–19.0 / 0.37–1.40 | 8 | 60 FPS reproducible in isolation |
| Player only | 58.7–60.0 | 16.67 / 16.67 / 16.67–20.00 | 14.1–45.6 / 0.89–6.33 | 23 after first transition | 60 FPS after settling |
| Static Level 1 anatomy/lining, dynamics disabled | 9.13–9.55 | 104.26–107.17 / 106.06–116.67 / 109.32–141.14 | 105.84–125.94 / 0.33–5.71 | 84–86 | Largest repeatable frame-time increase: environment alone costs about 90 ms median frame time versus empty/player-only |
| Environment, immune visuals hidden and simulation disabled | 8.80–8.95 | 112.12–116.12 / 113.34–116.67 / 117.49–141.66 | 97.39–112.34 / 1.55–8.79 | 140–142 | Still near 9 FPS |
| Environment plus immune visuals, simulation disabled | 8.93–9.09 | 109.72–111.11 / 111.57–116.67 / 114.30–142.45 | 111.25–113.89 / 0.88–14.58 | 157 | Visuals add calls; small/uncertain frame change |
| Environment plus immune AI | 8.56–8.72 | 113.60–115.97 / 116.67–123.80 / 120.05–145.26 | 109.53–115.88 / 2.12–16.08 | 157 | AI adds a small further cost; not the dominant drop |
| Complete Level 1 gameplay | 8.56–8.63 | 115.28–116.67 / 118.06–118.87 / 119.64–130.89 | 110.91–115.55 / 2.73–16.89 | 157 | Consistent with real L1 base gameplay |

The `process_ms` value is not treated as script-only time. Instrumented measured scopes cover part of process/physics activity; the Godot frame metric includes synchronization/wait. On Level 5, `GLThread` used about 89.7% of one core while the Mali backend thread sampled about 2.7%. That is consistent with substantial rendering submission/driver or synchronization pressure, but is not proof of a specific GPU/driver bottleneck.

#### Per-system timings and level comparisons

- Level 1 instrumented scopes in a five-second base window: immune physics about 295–301 ms total (about 81 µs/call; 3,648–3,672 calls); target acquisition 56.7–58.0 ms total (about 15.5–15.8 µs/call); immune group scans about 27.1–27.8 ms total; player physics about 25.7–28.9 ms total; HUD process about 13.8–23.6 ms total; ambient draw about 26.5–27.3 ms total. These tracked scopes do not sum to the 110–116 ms reported per frame; frame synchronization/render wait remains material.
- Level 2: three windows at 12.4–12.6 FPS, p50 78.3–79.5 ms, p90 81.4–83.3 ms, p99 98.9–103.5 ms, process 26.50–30.64 ms, physics 27.22–29.28 ms, 434–435 calls, 24 immune cells, 0 minions.
- Level 3: three windows at 7.6–8.2 FPS, p50 132.2–135.1 ms, p90 137.9–141.0 ms, p99 141.7–143.4 ms, process 15.60–19.64 ms, physics 29.35–38.02 ms, 328–349 average calls (369 peak in the evolving third window), 27 immune cells, 0 minions. Particles increased to 24 in a later window; this population change is preserved rather than hidden.
- Level 4 was entered, but the idle run progressed to Game Over before a clean, stable three-window capture. That attempt is not accepted as a Level 4 steady-state result. The prior 15 FPS Level 4 result remains the latest valid comparison.
- Level 5: base windows repeatedly measured 7.5 FPS with 541–544 calls, p50 130.3–135.0 ms, p90 140.0–147.0 ms, p99 145.8–149.3 ms, process 25.27–29.10 ms, physics 27.83–52.93 ms, 31 immune cells, 0 minions. ShaderMaterial suppression stayed near 7.5 FPS and did not improve frame time. HUD/minimap suppression reduced calls from about 541 to 291 but remained at 7.5 FPS across steady windows (p50 134.6–137.0 ms; process 11.86–13.11 ms; physics 32.07–34.31 ms). A mixed transition window is retained separately. This makes shader and HUD/minimap rendering insufficient as sole explanations.

Across the ladder and Level 5 A/B, environment rendering is the largest common reproducible increase; immune AI contributes a smaller secondary cost. The CPU-side scopes do not account for the full frame interval. Level 3 and Level 5 remain level-specific severe cases, and the current data cannot distinguish rendering server submission, driver waits, overdraw, shader GPU time, and other synchronization effects as a single root cause. Level 5 navigation was not modified. No performance threshold was met, and no gameplay behavior was suppressed in the final app state.

#### Source, validation, and APK

- Added debug-only instrumentation and workload ladder: `scripts/performance_probe.gd`, `scenes/android_perf_baseline.gd/.tscn`, `scenes/performance_diagnostic_controls.gd`, and their Godot UID files. Added focused tests for the probe and ladder.
- Instrumented existing player, neutrophil, host cell, HUD, minimap, ambient particles, Level 1 muscle lining, and nasal-passage signal callbacks. Instrumentation is gated to debug Mobile builds and toggled for the PERF sample; it adds no shipping diagnostics. Batched lining, level content, populations, collision, navigation, combat, and multiplayer code paths remain preserved.
- Windows regression: 23/23 sequential scripts passed (21 existing plus two new diagnostic tests). Linux regression: 23/23 passed sequentially with the already installed Godot 4.7 binary under existing Ubuntu WSL; no software or WSL settings were changed. Headless editor validation passed; it emitted only pre-existing duplicate UID warnings for archived validation PNGs. `git diff --check` passed. No commit or push.
- New APK (source changed): `builds/android/Invasion-diagnostic-20261208-022242-task2783-profile.apk`; 33,028,364 bytes; SHA-256 `FEFA5E38B38208AD12A759A72BA5541887D12BA601F6FDCD49363102AD58172C`. `apksigner` v2/v3 verification passed; signer fingerprint `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`. Installed with `adb install -r`; no uninstall or data clear; previous APKs retained. Package version remains 1.0.0 / versionCode 1.
- No narrow optimization met the evidence threshold in this task. Recommended next step: use Android GPU/render-thread profiling (e.g. per-thread trace/Perfetto where supported) to separate CanvasItem command submission, fill/overdraw, minimap CanvasItem cost, and driver wait; then isolate one reproducible costly level renderer before changing it. Keep the current Android diagnostic app on the main menu after measurements; all temporary diagnostic suppression has been reset by app restart.

### Task 278.4 — Static environment rendering isolation (2026-12-08)

The approved batched Level 1 lining renderer is retained. Controlled comparisons identified its antialiased outline path as the clearest rendering bottleneck. The outline now uses one mesh generated from the same source segments, with opaque stroke quads and narrow alpha-fringe quads. Fill, nuclei, cell geometry, colors, outline path and nominal width, collision, and navigation inputs remain intact; original drawing remains available for diagnostics. The fringe is visually similar but not claimed pixel-identical.

- Geometry: 552 lining cells; fill 15,456 vertices / 14,352 triangles; nuclei 7,176 vertices / 6,072 triangles; 15,456 source outline segments. The new outline mesh has 185,472 vertices / 92,736 triangles (six per segment). No collision geometry changed. LevelBackground is one opaque quad; Level 1 has no environment ShaderMaterial. Collision-only, transparent HUD, and decorative-geometry modes individually remained near 60 FPS.
- Three five-second outline-only windows measured 58.43, 60, and 60 FPS; 16.67 ms p50/p90/p99; 9 draw calls; about 93,410 steady primitives. The old antialiased line path measured 7.48–7.50 FPS, about 278,892 primitives, and 25 calls. The mesh reduced recorded primitives by about 66.5% and calls by 64% in this mode. Corrected full-static-environment windows measured 58.26–60 FPS with collision enabled; new static mode had about 114,128 primitives and 14 calls. A component-mask reset defect in the diagnostic ladder was caught by a new test, fixed, and retested before these measurements.
- Normal Level 1 stationary gameplay, 12 immune cells and zero minions, held 60 FPS for five consecutive five-second windows; p50/p90/p99 16.7/16.7/16.7 ms, process 16.42–20.13 ms, physics 4.58–5.40 ms, 134–135 calls. This meets the target only for these stationary windows; this does not establish that Android lag is broadly resolved.
- Separate movement capture: one preceding five-second idle sample was 60 FPS / 16.7 ms percentiles / 158 calls / zero minions. The following 5.09-second movement window measured 20.4 FPS, p50/p90/p99 16.7/133.3/138.9 ms, process/physics 30.30/27.17 ms, 172 average/201 peak calls, 12 immune cells, 2 minions, and 24 particles. Since movement spawned entities within the sample, this is movement-plus-entity-load evidence, not an isolated movement-only comparison.
- Trace limitations on Huawei MGA-LX9 / Android 10: Perfetto/atrace capture failed (record-tgid out-of-memory, permissions, or disconnected service); SurfaceFlinger exposed the 16.67 ms refresh period but no frame presentation timestamps; `gfxinfo` returned no native Godot OpenGL frames; GPU counters were inaccessible. One static sample showed GLThread at 41–43% of one core and Mali backend at 17–19%, with GPU-completion/HWC about 0–2%. This is evidence of CPU-side submission/backend workload, not GPU execution or synchronization attribution. GPU frequency was 413 MHz and thermal status normal. Memory snapshot: app PSS 218,424 KiB, native heap about 68.7 MiB, graphics about 63.7 MiB.
- Level 1's lining script is only attached in Level 1. Prior measurements remain L2 12.4–12.6 FPS, L3 7.6–8.2, and L5 7.5. A valid early Level 4 sample before Game Over measured 7.7 FPS for 5.08 s at 50/100 health; p50/p90/p99 133.3/141.3/145.7 ms, process/physics 32.53/25.94 ms, 657 average/664 peak calls, 26 immune cells, zero minions. This is one short window, not a stable three-window comparison. No cross-level performance resolution is claimed; the eight prior Level 5 navigation/collision checks are preserved and navigation was not modified.
- Full suites ran sequentially: Windows 23/23 and Linux/WSL Godot 4.7 23/23, all processes exited 0. Logs: `builds/validation/task2784-windows-regression-final.log` and `builds/validation/task2784-linux-regression-final.log`. The Linux wrapper emitted CRLF/shebang/conditional warnings after the suite, but the per-test results and parsed summary are `TOTAL=23 FAILED=0`. `git diff --check` passed with existing Markdown CRLF conversion warnings.
- APK `builds/android/Invasion-diagnostic-20261208-110100-task2784-outline-mesh.apk`: 33,036,556 bytes; SHA-256 `87ECC880A55EABE7D43E2BD6A800B7BB8D116FCE6437C46FEAFDA04F1AD15A3C`. `apksigner` v2/v3 verified; certificate SHA-256 `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`. Installed with `adb install -r`, no uninstall/data clear; first-install timestamp remained 2026-11-25 10:17:49 and package update time is 2026-12-08 11:02:21. Previous APKs were retained.
- No commit/push, CI/deployment change, population change, or navigation change occurred. Next optimization: compare movement with fixed entity counts and profile render-thread waits; investigate Levels 2–5 independently before any further renderer changes.

### Step 158 — Level 3 Android profiler and retained minimap terrain (2026-12-09)

- Current branch: `Sertin`, HEAD `912c077`; pre-existing local edits in the export preset, combat scripts, generated assets, bake scripts, and pharynx cache test remain untouched and unstaged.
- Godot 4.7 headless project import passed. Full sequential suite: 26 passed, 0 failed, including the new `MINIMAP_STATIC_TERRAIN_TEST`; regression output is saved at `builds/validation/Invasion-20261209-task158-regression.log`. `git diff --check` passed.
- Initial Step 158 APK exported, SHA-256 `831165DD8B2F6767147DD4A09C2D821ACF2265AEEFB57AE5A1BF53B361E89EED`, installed and launched on Huawei MGA-LX9. Level 3 BASE stationary windows ranged 34.0–48.5 FPS. Active capture combat reached 8.6 FPS (p50/p90/p99 119.9/140.1/144.8 ms; 27 immune cells; 72 particles). This fails the sustained combat target. Detailed measurements and logs are in `docs/STEP158-ANDROID-PERF-REPORT.md` and `builds/validation/`.
- Added a retained static minimap CanvasItem in `scenes/minimap_terrain_layer.gd`; dynamic markers and legend remain on the parent minimap. Regression test proves mapped terrain remains retained through entity changes.
- Validation APK `builds/validation/Invasion-20261209-224421-level3-minimap-retained.apk`, 36,177,398 bytes, SHA-256 `129EE8A7C05070DF005DC07BD31B8249E02CF4AF771058A62CD4D36EFCDBBB1C`, exported and installed successfully. Genuine screenshot confirms the map, markers, legend and controls still render. Under similar Level 3 BASE windows, minimap draw mean fell from roughly 5.3 to 1.9 ms/call (~64%); overall FPS remained variable around 39–54, so this does not resolve combat performance. A later game-over interval was excluded.
- Dendritic cached-render activation remains unexplained: two activation messages per launch despite five planned Level 3 sentinels. Macrophage callbacks remain the largest repeated script timing scopes. Post-change combat and Level 3 completion are unverified.
- No changes have been committed or pushed. The optimization source/test/report are ready for a focused commit; do not include pre-existing user changes or APKs.
- Next executable task: inspect macrophage physics/draw and cytokine paths; explain cache coverage; make the next evidence-supported optimization, then retest active combat and complete Level 3 acceptance checks. Levels 4–5, levels 1–2 revalidation, multiplayer device matrix, Windows/Web, and repository requirement audit remain outstanding.

#### Step 158 update — 2026-12-09

- The retained minimap terrain optimization was committed and pushed on `Sertin` as `8ca1e58b2f249a399bdeb21b0618f4af0eaf2f26`. It reduced the measured minimap draw mean from about 5.3 to 1.9 ms/call in similar Level 3 stationary windows; overall FPS improvement was not stable.
- Macrophage diagnostic scopes were added locally and the sequential Windows suite passed **28/28** (`builds/validation/Invasion-20261209-task158-macrophage-regression.log`). Device profiling attributes about 0.98 seconds per 5-second stationary window to membrane outline generation. An angular/trig cache experiment produced no device-side speedup, so it was removed from the working source. The optional macrophage profiler test and diagnostic scope changes remain uncommitted within the existing dirty worktree.
- Active-combat performance remains below acceptance: the earlier valid sample was 8.6 FPS. Level 3 completion, repeat controlled combat, dendritic cache instance accounting, and the broader platform/level acceptance checks remain outstanding. See `docs/STEP158-ANDROID-PERF-REPORT.md` for measurements and limitations.

#### Step 158 resumed — 2026-12-09

- Verified branch `Sertin`; local and remote HEAD both matched `1e5e239b911cc098163714d78e65c7e10be6a19a`. Existing dirty user files were preserved. Re-ran the complete current sequential runner after removal of the macrophage cache experiment: **27 passed, 0 failed**, including all `*_test.gd` scripts plus `minion_wall_probe.gd`; the removed cache geometry test accounts for the one-test difference from the earlier 28-script run. Log: `builds/validation/Invasion-20261209-resume-full-regression.log`.
- Reproduced a diagnostic bug: selecting `PARTICLES OFF` hid existing particle nodes, but particles spawned afterward remained visible. Added a regression that first failed for the new particle and passed after the controller re-applied visibility while this mode is active.
- Added off-screen macrophage outline throttling: visible macrophages keep the prior 30 Hz outline cadence, off-screen ones rebuild at 5 Hz, and re-entry forces a fresh outline immediately. AI, movement, collision, attack timing, and visible animation cadence are unchanged. Focused off-screen and diagnostic-control tests passed.
- Re-ran the complete current suite after both changes: **28 passed, 0 failed** (27 `*_test.gd` scripts plus wall probe). Log: `builds/validation/Invasion-20261209-resume-full-regression-final.log`. Android export/device comparison is in progress; do not claim a 30 FPS combat pass until it completes.
- Exported and installed `builds/validation/Invasion-20261209-resume-task158-combat-optimized.apk` on the connected MGA-LX9 (`Q2PBB23529213401`), 36,177,398 bytes. Level 3 active-action BASE windows measured 60.0, 59.8, and 59.0 FPS, with 27 immune cells and 24 particles; screenshots around the first two windows show active play and 100/100 virus health. Macrophage outline update count fell from ~1,050 to 161 per 5-second window, and outline cost fell from ~0.98 s to ~0.15–0.19 s. The prior 72-particle / 8.6 FPS workload has not yet been reproduced with this build; no claim for that higher load.

#### Step 158 resumed — 2026-12-10

- Level 4 active BASE was 14.7–14.8 FPS at 650–665 average draw calls, 26 immune cells, zero minions/particles. `TISSUE OFF` isolation measured 38.9–39.5 FPS while the shader was hidden, with ~651–660 calls; active screenshots show 20/100 health in the first window and game-over in the later one. This isolates expensive Trachea shader work as a strong candidate, not a draw-call-count problem.
- Level 5 initial active BASE measured 30.3 FPS in two five-second windows (p90 ~34.7 ms, p99 40.0–48.5 ms; 31 immune cells, zero minions/particles). These were early gameplay windows, not intensive combat.
- The Level 3 cache audit APK logged five planned sentinels and all five reported `cached=true`, radius 30, dendrite count 7, player=false. Earlier three-line logs undercounted activation; coverage is now confirmed on this build.
- Implemented and baked a retained tiled texture for the static Trachea tissue shader (10 tiles, 1825×4428 at 0.5 px/world-unit, 1,316,587 bytes including import files); the original procedural shader remains the fallback. Red test failed before cache support; after bake, focused `TRACHEA_TISSUE_CACHE_TEST` passed and reported 10 cached tiles. Test process still emits an ObjectDB/resource cleanup warning to investigate.
- `PARTICLES OFF` regression confirms a particle added after selection becomes hidden and restores on BASE. Physical selection succeeded on Level 5, but no new particles spawned during that phone interval, so newly spawned visibility has only automated proof.
- Re-export/install and active Level 4 BASE comparison for the baked tissue, final 28-script suite, and commit/stage review remain pending. Current app/device evidence and screenshot paths are under `builds/validation/`.
- Trachea tissue cache APK `builds/validation/Invasion-20261210-task158-trachea-tissue-cache.apk` (36,974,563 bytes; SHA-256 `374C705A025AD2506C046540B7C7ACA5F2C64041FF1AA2990D6E7688D6BE0A8B`) was installed on the MGA-LX9. Runtime log confirmed `TRACHEA_TISSUE_RENDERER=CACHED tiles=10`; screenshot confirmed tissue rendering and active gameplay. Two BASE windows measured 41.0 and 39.3 FPS with 26 immune cells and 0 minions/particles. First-window screenshot shows active play at 10/100 health; later screenshot is game-over and excluded. This supports a strong tissue-shader CPU/GPU bottleneck diagnosis and clears 30 FPS for this measured workload, not full intensive combat.
- The final full regression rerun was attempted, but this Windows shell currently lacks a `godot` executable (`godot: command not found` for all 29 suite entries). Prior successful full run was 28/28 before Trachea support; focused cache test passed after implementation. Do not claim a post-Trachea full-suite pass. `git diff --check` is clean. Local and remote `Sertin` remain `1e5e239b911cc098163714d78e65c7e10be6a19a`; no new commit was made.
- Intensive 72-particle Level 3 combat was not repeated; Level 4 active BASE and Level 5 early play are the only post-optimization device workloads sampled. Continue with full regression when Godot is available, repeat high-load combat, and verify Level 5 under intensive combat. Remaining level/platform/multiplayer acceptance items listed above remain open.

#### Task 159.1 — regression blocker resolved — 2026-12-10

- Used the requested executable at `$HOME\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe`; it reports `4.7.stable.official.5b4e0cb0f`. Passed the absolute path through `GODOT_BIN` when invoking `scripts/ci/run_godot_tests.sh` under Git Bash. Full suite: **29 passed, 0 failed**; output `builds/validation/Invasion-20261210-task159-full-regression.log`. The earlier 0/29 from PowerShell-to-Bash environment handoff and the later WSL Windows-EXE path attempt were launch/environment errors, not code failures. One cleanup warning remains after `trachea_tissue_cache_test.gd` prints PASS (4 ObjectDB instances and 2 resources); no script/parse errors, and suite exit code is 0.
- Headless editor import (`--editor --quit`) passed. `lungs_minion_routing_test.gd` passed independently, retaining the airway graph/routing checks.
- Physical device reconfirmed Android install/launch, Level 4 scene, full-health active initial state and cached tissue log; however repeated ADB tapping missed the intended Capture/diagnostic controls and samples hit game-over. No new intensive Level 3/4 FPS result is claimed. Existing verified Level 4 39.3–41.0 FPS and Level 3 59–60 FPS / 24 particles remain the best samples; 72+ particles and 5–8 minions remain unvalidated.
- Continue commits only after selecting cleanly separable task-specific diffs. Several modified gameplay files contain user edits mixed with profiler/debug instrumentation and rendering work, so avoid staging whole files without hunk review. Level 4 controls/objectives/exit/completion and intensive combat remain incomplete; Level 5 device combat remains incomplete.
- Level 5 static-render inspection: `scenes/lungs_wall_lining.gd` already caches cell geometry once, culls by camera bounds, and redraws only when the camera moves >=24 world units / zoom / viewport changes; `scenes/lungs_anatomy.gd` draws authored airway/alveolar anatomy in one CanvasItem. Existing 49-node topology graph and cached routes pass `lungs_minion_routing_test.gd`. Avoid duplicating those optimizations without device evidence. Physical Level 5 intensive combat and wall-lining BASE comparison are still pending.
- Final status for this continuation: no source stage/commit/push occurred. Modified scripts combine pre-existing user work and task changes; whole-file staging would violate preservation. `git diff --check` passes. Both branch refs are still `1e5e239b911cc098163714d78e65c7e10be6a19a`. Treat Step 159 as a verified regression/partial optimization checkpoint, not completed Level 3/4/5 acceptance.

## Task 204–206 — deadline release and multiplayer checkpoint (2026-12-11)

- Repo remains on `Sertin`; local HEAD and `origin/Sertin` are both `3910c346f61bbc16e7f717303668bf0893cc8f54`. No main-branch operation occurred. The working tree contains multiplayer/gameplay edits plus the pre-existing pharynx lining source/test edits; none were staged or committed. The pharynx files were left untouched.
- Fixed an observed connection-state RPC bug: display-name RPCs are now sent only when the ENet peer is actually connected. Local name entry continues while connecting. A focused regression verifies connecting-state RPC suppression, duplicate join rejection, cancellation to OfflineMultiplayerPeer, and starting a new attempt. This demonstrates retry initiation after cancel; physical successful reconnect remains unverified.
- Reviewed animation/replication changes: clients process network visual proxies while gameplay physics stays disabled; critical combat animation state is included in authoritative snapshots; antibody effects remain host-authoritative; Android cytokine visual cap is retained at 12 (desktop 20). New focused tests cover visual-only processing and caps. These changes are not yet physically validated over LAN.
- Fixed Trachea cache test cleanup by releasing MusicManager audio resources in teardown and yielding before exit. Focused test exited without the previous ObjectDB/audio leak warning. Full current suite: **31 passed, 0 failed**, `builds/validation/Invasion-20261211-final-regression.log`. `git diff --check` passed.
- Exported uniquely named Android APK `builds/validation/Invasion-20261211-STEP204-FINAL.apk` (36,986,851 bytes; SHA-256 `4C33D0416AE8B97D959DFAC3D8AB9446D8F3FDD85A31CFFDE477BC181A1F496C`). Installed with `adb install -r`; package `com.example.invasion` was foregrounded. Latest screenshot: `builds/validation/Invasion-20261211-STEP204-android-launch-latest.png` (1600×720). Prior APKs were preserved.
- Windows source project opened in the installed Godot 4.7 editor (`Invasion (DEBUG)`). No standalone Windows executable was exported because this installation has no Windows export template; the editor/source launch path is documented in `docs/DEMO-GUIDE.md`.
- A single Android phone is connected. Reliable physical touch entry and phone-to-Windows LAN match/reconnection checks require a person to interact with the Android UI; do not infer them from automated tests. Demo guide provides one consolidated three-match host/client procedure. Level objective/progression and Android touch acceptance remain unverified end-to-end.
- Performance is partial: no new valid active-combat comparison was collected. Preserve measured limits: earlier Level 3 8.6 FPS at 72 particles; later Level 3 BASE ~59–60 FPS at 24 particles and no minions; Level 4 cached tissue 39.3–41.0 FPS with 26 immune cells and no minions/particles; Level 5 intensive combat not verified. These do not establish sustained 30 FPS for intensive combat.
- No source commit/push was made because requested physical LAN validation is a gate for the multiplayer changes, and dirty gameplay files mix user edits with the reviewed changes. Remote remains at `3910c346...`. The project is a partial demonstration checkpoint, not full level or multiplayer acceptance.

#### Step 206 finalization update (2026-12-11)

- User-reported physical verification: LAN reconnection passed; consecutive matches passed; three-player LAN connectivity and gameplay passed. Three-player play has noticeable laptop lag, recorded as a known performance limitation. This is reported as user-supplied test evidence, not an independently captured device trace. No additional optimization cycle was started.
- Release finalization staged the multiplayer connection/replication and visual synchronization changes, their two focused tests, and documentation. The unrelated `scenes/pharynx_muscle_lining.gd` and `tests/pharynx_muscle_lining_cache_test.gd` changes remain outside the commit.
- APK checksum remains SHA-256 `4C33D0416AE8B97D959DFAC3D8AB9446D8F3FDD85A31CFFDE477BC181A1F496C`. Release upload and cleanup status are recorded after the final push below.

#### Step 206 GitHub release finalized (2026-12-11)

- Multiplayer and demo changes were committed as `c16b6e0b598aed49abc13abcf0a7203faa4113f5` (`Finalize multiplayer reconnection, animation synchronization and Android demo build`) and pushed fast-forward to `origin/Sertin`. Remote verification returned the same hash. `main` remains `0e18d978f5f4a2f4dd93dc683607b66768b29ab2` and was not modified.
- The APK was published as the sole asset of release `step206-final-2026-12-11`, targeting the final multiplayer code commit. Download URL: `https://github.com/SafeWorm59/Invasion/releases/download/step206-final-2026-12-11/Invasion-20261211-STEP204-FINAL.apk`. GitHub reports 36,986,851 bytes and SHA-256 `4c33d0416ae8b97d959dfac3d8ab9446d8f3fdd85a31cffde477bc181a1f496c`; downloading the published asset and hashing it reproduced the local checksum.
- No APKs were tracked on `Sertin` and no prior GitHub releases/assets existed. In `builds/validation`, removed obsolete APKs `Invasion-20261210-064208-COUNTDOWN-FIX.apk`, `Invasion-20261210-230844-MULTIPLAYER-SYNC.apk`, `Invasion-20261211-064649-LAN-RECONNECT-FIX.apk`, and `Invasion-20261211-STEP204-MP-RELEASE.apk`, with obsolete signing sidecars. Kept only `Invasion-20261211-STEP204-FINAL.apk` and its `.idsig` sidecar. Older diagnostic APKs in `builds/android` were outside the local validation set and were left untouched.
- User reports physical LAN reconnection, consecutive matches, three-player connectivity, and three-player gameplay passed. Noticeable laptop lag under three-player play remains the known performance limitation; no further optimization work was initiated. Automated suite remains 31/31 passed.
