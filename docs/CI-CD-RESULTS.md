# CI/CD and Gameplay Results

## Local implementation checkpoint

Date: 2026-12-07 (Asia/Manila). Branch: `Sertin`. Local validation is complete for the suites, Web container, and isolated rollback harness described below. No GitHub workflow run, remote settings change, or lab-server deployment was performed. The tester supplied gameplay observations for the prior APK. The new instrumentation APK installed successfully, but the phone was asleep behind its lock screen during this turn, so no fresh gameplay or FPS measurements were captured.

### Level 5 pathfinding

| Measurement | Observed result |
| --- | ---: |
| Baseline exhaustive graph build | 6,838 ms (one local run) |
| Topology graph build | 103 ms (latest local run) |
| Build time change | 98.5% lower for these two observed runs |
| Graph nodes | 49 |
| Ordered chamber routes | 272 passed, 0 failed |
| Arbitrary-position route | Passed |
| Route batch wall time, including path-segment assertions | 8,559 ms |
| Route calculation total / average | 2,048,619 / 7,531 microseconds |

The baseline and optimized timing are single headless runs on the development computer. Godot startup/import, clock granularity, and machine load can affect these timings. The route-batch time includes the test's repeated geometric validity checks and is not a pure AStar route-request measurement. The route-call average excludes those repeated geometric checks. No Android FPS or memory measurements are available.

The graph uses 16 explicit corridor-to-chamber links and retains the same 49 authored points. The 272 ordered chamber route assertions and one arbitrary-position route passed after the topology change. This validates sampled analytical clearance for those routes, not complete physical traversal in-game.

### Current local automated checks

| Check | Result |
| --- | --- |
| Godot headless editor import (`--editor --quit`) | PASS |
| `lungs_pathfinding_test.gd` | PASS: 49 nodes, 272/272 chamber routes, arbitrary route |
| `lungs_navigation_test.gd` | PASS |
| `minion_navigation_test.gd` | PASS |
| `minion_multiplayer_command_test.gd` | PASS after preserving 250 ms target-clearance refresh |
| `git diff --check` | PASS (existing line-ending warning only) |
| Full Windows headless suite (18 `*_test.gd` scripts plus wall probe) | PASS, 19/19 processes exited successfully |
| Full Linux headless suite (same 19 scripts) | PASS, 19/19; `GODOT_TESTS_FAILED=0`, no cleanup warnings in final log |
| Performance diagnostics regression | PASS on Windows and Linux |
| Performance instrumentation | PASS: opt-in two-second HUD samples with FPS/frame-time percentiles, process/physics monitors, draw calls, node/body counts, memory, workload entity counts, and Level 5 route/geometry rates |
| `lungs_minion_routing_test.gd` | PASS on Windows and Linux: shared route caching, chamber progress, actual host-cell spawning against Level 5 anatomical and physical collision boundaries, invalid-spawn rejection, out-of-bounds fail-safe |
| Godot Web export on Windows | PASS: Web package exported to ignored `builds/web/` after installing missing 4.7 templates |
| Linux Godot 4.7 installer/checksum | PASS: official editor checksum verified; Web template archives installed selectively |
| Linux full headless suite | PASS after setting the test profile's Level 1–5 tutorials complete and unpausing the SceneTree; tutorial state was the exact cause of the earlier inconclusive route-cache assertions |
| Multiplayer ObjectDB/audio cleanup warning | Earlier intermittent warnings were test teardown timing; teardown now waits 0.5 seconds plus two process frames after releasing music. Final full Windows and Linux runs and three isolated Linux reruns had no warning |
| Workflow syntax | PASS: `actionlint` v1.7.12 with the configured custom self-hosted runner label |
| Public-repository workflow hardening | Action references use verified full commit SHAs; `.github/CODEOWNERS` covers workflows, deploy scripts, and container config. Runbook specifies code-owner review, action allowlisting/SHA policy, protected `main`, and a dedicated isolated deployment host |
| Workflow dependency/security review | PASS by static inspection: Web build requires successful tests; deploy requires successful same-repository `push` workflow on `main`, downloads the artifact for the exact tested SHA, and PR code has no path to the self-hosted deploy job |
| Docker Compose configuration / Dockerfile | PASS: `docker compose config`, `docker build --check`, and actual image construction using the 44.65 MB Godot Web export |
| Local container | PASS: homepage and `index.wasm`/`index.pck` returned HTTP 200; `/health` returned the diagnostic revision; image label matched; container was read-only, dropped capabilities, disabled privilege escalation, and bound to loopback |
| Browser Web runtime | Partial: Edge headless loaded the homepage/canvas and downloaded all 44,299,575 bytes, but interactive single-player runtime was not proven. Computer Use stopped because the Windows browser URL could not be established confidently |
| Isolated rollback harness | PASS: fake revision A deployed, B replaced it, rollback restored A; invalid NGINX revision exited 1 and automatic recovery restored A and retained A as current. Harness containers were removed |
| GitHub repository visibility | Public; default branch `main`. Public Actions page showed no workflow run history. API inspection was rate-limited (HTTP 403); no repository settings were changed |
| Docker / deployment host availability | Docker Desktop 29.9.3 is available on Windows; Docker command is absent in WSL Ubuntu 26.04.1 and its Docker service is inactive. VirtualBox shows one running Kali guest and three inaccessible guest entries; none identifies an Ubuntu VM. No local Actions runner service found. Remote runner/server needs lab admin confirmation |
| GitHub Actions / remote deployment | Not run; workflow files are local and uncommitted. No runner registration, remote setting change, or deployment was performed |

### Android gameplay observations supplied by tester

On `Invasion-diagnostic-20261207-062217.apk`, performance was reported as slight lag in Levels 1 (Nasal Passage), 2 (Pharynx), 3 (Larynx), and 4 (Trachea), and severe lag in Level 5 (Lungs). FPS was not recorded. The tester marked all eight Level 5 functional checks pass: wall containment, safe wall-tissue spawning, corner navigation, chamber traversal, obstacle recovery, multiple-minion navigation, wall/background rendering, and combat. Treat navigation as manually accepted for the tested session/build; Android performance remains unresolved and has no measured before/after result.

The new overlay and counters are opt-in. On Android tap **PERF**; desktop uses F3. Reports aggregate two seconds of frame samples and expose average/current FPS, frame p50/p90/p99, process/physics time, draw-call average/peak, node/active-body counts, static/render memory, immune/minion/cytokine counts, plus Level 5 route requests/s and anatomical geometry queries/s. The associated diagnostic code is off when the overlay is disabled. No profiling-based gameplay optimization has been applied. Latest headless 20-minion stress measurements: Windows 87.023 ms average step / 504.396 ms physics monitor; Linux 72.759 ms / 421.054 ms. These synthetic headless values are not comparable to rendered Android FPS and do not isolate the primary bottleneck.

Static source review identified candidates only: the Level 5 mobile tissue shader evaluates the chamber/corridor signed-distance shapes and procedural noise per rendered fragment; `LungsMap.cavity_sdf()` checks 17 chambers and 16 corridors per geometry query; minion enemy/formation scans and all entities' physics may add CPU work; cytokine particles add transient nodes and drawing. Level 5-only shader/map work cannot explain reported lag in Levels 1–4. The headless 20-minion/96-particle stress sample exposes high aggregate physics cost but does not prove which system dominates or represent the tester's workload. No candidate is identified as the primary bottleneck until on-device controlled comparisons are captured.

On the newly exported APK, `adb install -r` succeeded on Huawei MGA-L29 at 720×1600 / 320 dpi with the same signing certificate and no data clear. The device was asleep with the secure lock screen showing, so the Godot activity did not reach an interactive game screen; `gfxinfo` had no frame samples. Exact next device step: wake and unlock, open Invasion, tap PERF, and capture matched workload runs from the Android checklist.

Level 5 navigation is manually accepted for the tester-reported checks and conditions on the prior APK. Android performance is unresolved. The new profiling APK was installed without clearing data, but the Huawei screen was asleep behind its lock screen; the Godot app did not reach an interactive game screen and Android reported no frame samples. Live host/client functionality and interactive browser gameplay remain unverified.

### Android diagnostic build

| Evidence | Result |
| --- | --- |
| APK | `builds/android/Invasion-diagnostic-20261207-062217.apk` |
| Size | 32,998,917 bytes |
| SHA-256 | `19AB020A7A08FB8177BBB79CB83DF4D985DFDB20FF7CD2C1538B47A149045CD0` |
| Signing | `apksigner verify`: v2 and v3 verified; signer certificate SHA-256 `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa` |
| Device install | Huawei MGA-L29 (`Q2PBB23529213401`), `adb install -r` succeeded; package remained installed. App data was not cleared and app was not uninstalled |
| Gameplay / performance | Tester reports all eight Level 5 functional checks passed; slight lag L1–L4, severe lag L5; no FPS recorded |

### Android profiling diagnostic build

| Evidence | Result |
| --- | --- |
| APK | `builds/android/Invasion-diagnostic-20261207-083523.apk` |
| Size | 33,042,616 bytes |
| SHA-256 | `8AB1723328F619A746887BB5DF34A5611ED48264D6C1F499E5D1FB319E5B9CED` |
| Signing | v2 and v3 verified; same debug certificate fingerprint `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa` |
| Install | Huawei MGA-L29: `adb install -r` succeeded; package version remains 1.0.0. No uninstall/data clear |
| Gameplay launch | Blocked by sleeping, locked display during capture; black surface, no game screen. Not a performance result |

## Deployment evidence to add after an authorized run

Record actual values; do not copy placeholders as results.

| Evidence | Actual value |
| --- | --- |
| GitHub Actions workflow URL and result | Pending: no remote workflow run |
| Tested source commit SHA | No single remote tested commit; local working tree is dirty |
| Web artifact name and size | Local export: `builds/web/`, 44,299,575 bytes transferred to browser; remote artifact pending |
| Self-hosted runner label and OS version | Pending: no runner registration |
| Docker image tag and embedded revision label | Local diagnostic image label and `/health`: `local-diagnostic-20261207` |
| Health-check URL and result | `http://127.0.0.1:18081/health` → `revision=local-diagnostic-20261207` (container since removed) |
| Deployment duration | Local isolated test A 15s, B 12s; not a lab deployment |
| Rollback target SHA and duration | Local fake A (`111…111`) restored in 3s; invalid fake C auto-recovered to A |
| Browser/device and observed limitations | Edge headless: page/canvas and all resources downloaded; interactive runtime unverified. Huawei MGA-L29: profiling APK installed, but initial display was locked/asleep and the device later disconnected; no frame stats |

## Required screenshots

Use the checklist in `docs/screenshots/CHECKLIST.md`. Save genuine screenshots in that folder and link the selected CI/deployment evidence as `docs/pipeline.png` only after capturing it. No screenshots are generated by the local implementation.
