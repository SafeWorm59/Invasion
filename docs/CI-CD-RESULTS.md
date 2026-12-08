# CI/CD and Gameplay Results

## Local implementation checkpoint

Date: 2026-12-07 (Asia/Manila). Branch: `Sertin`. This document records the local validation, hosted CI evidence, and the latest live Android profiling session. Deployment infrastructure work remains paused pending instructor and repository administrator authorization.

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

The baseline and optimized timing are single headless runs on the development computer. Godot startup/import, clock granularity, and machine load can affect these timings. The route-batch time includes the test's repeated geometric validity checks and is not a pure AStar route-request measurement. The route-call average excludes those repeated geometric checks. These headless runs do not measure Android FPS or memory; live Android FPS measurements are recorded later in this document.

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
| GitHub repository visibility | Public; default branch `main`. Live CI run 47777528400 is verified. Read-only main protection API request returned HTTP 401 without authentication; no repository settings were changed |
| Docker / deployment host availability | Windows Docker Desktop 4.100.1 / Engine 29.9.3 and Compose v5.7.1 are available; WSL Ubuntu 26.04.1 has no Docker integration. Windows Docker Compose config and Dockerfile build-check pass; deployment scripts pass `bash -n`. VirtualBox shows one running Kali guest and three inaccessible entries; none identifies an Ubuntu VM. No local Actions runner service found. Host has 15.3 GiB RAM; only 10.6 GiB free on C:, insufficient for a 25 GiB VM disk. Remote runner/server needs lab admin confirmation |
| GitHub Actions CI (live) | PASS: push run 47777528400 on `Sertin`, commit `dd3f2144f570278aaa4e451d328e630ef4b26832`; [workflow run](https://github.com/SafeWorm59/Invasion/actions/runs/47777528400). Regression tests, Web export, exported-file verification, and artifact upload succeeded |
| Web artifact from live CI | `invasion-web-dd3f2144f570278aaa4e451d328e630ef4b26832`, artifact ID `16040523393`, 15,074,964 bytes, SHA-256 `e3750878369f01eb543a0d98ff389b0c7cb11bc18667ef9a421073d1627cb077`; metadata identifies the same run, branch, and tested SHA |
| First hosted CI attempt | Regression tests passed; Web export failed because the clean runner lacked `builds/web`. The workflow now creates that directory before export; the subsequent verified run passed |
| Production deployment / trusted-main run | Not run. The verified run is a `Sertin` push and did not execute a self-hosted job. No runner registration, remote setting change, or deployment occurred |
| Main branch protection | Repository owner reports protection disabled and required status-check enforcement off; detailed administrative settings could not be inspected locally (unauthenticated REST request returned HTTP 401). No branch settings were changed |
| Windows storage / VM readiness | Read-only audit: C: 475.67 GiB total, 465.30 GiB used, 10.37 GiB free (11.14 GB decimal); 26.88 GiB more is needed to reach 40 GB decimal, or 29.63 GiB for 40 GiB. VirtualBox reports HW virtualization and nested paging; Kali remains running and its 27.321 GiB VDI is preserved. Kali's log reports NEM "Snail execution mode" under the active Windows hypervisor. Only 574 MiB physical RAM was available, so do not start a second 4 GiB VM now; disabling Hyper-V may disrupt WSL/Docker |
| WSL, Docker, templates, and cleanup candidates | Ubuntu WSL VHDX 1.704 GiB; Docker WSL data VHDX 4.523 GiB + main VHDX 0.094 GiB; Godot 4.7 templates 444.87 MiB. Docker build cache has 597.1 MB reclaimable; five unique older APKs, one duplicate APK copy, one identical duplicate video, and build cache total about 0.824 GiB potential recovery. No cleanup or disk compaction occurred; even after that, roughly 27.98 GB would remain to reach the requested 40 GB free |
| Ubuntu WSL alternative | WSL 3.0.5.0, Ubuntu 26.04.1 LTS/WSL2, systemd running; 16 CPUs, 7.4 GiB guest memory. Docker Desktop WSL2 backend is running but Ubuntu integration is unavailable; WSL `docker version` cannot reach daemon and Compose resolves to Windows executable. Port 8080 is free; no SSH server or Actions runner service. Feasible only as instructor-approved local demo after integration; not an always-on Ubuntu 24.04 server replacement |

### Android gameplay observations supplied by tester

On `Invasion-diagnostic-20261207-062217.apk`, performance was reported as slight lag in Levels 1 (Nasal Passage), 2 (Pharynx), 3 (Larynx), and 4 (Trachea), and severe lag in Level 5 (Lungs). FPS was not recorded. The tester marked all eight Level 5 functional checks pass: wall containment, safe wall-tissue spawning, corner navigation, chamber traversal, obstacle recovery, multiple-minion navigation, wall/background rendering, and combat. Treat navigation as manually accepted for the tested session/build; Android performance remains unresolved and has no measured before/after result.

The new overlay and counters are opt-in. On Android tap **PERF**; desktop uses F3. Reports aggregate two seconds of frame samples and expose average/current FPS, frame p50/p90/p99, process/physics time, draw-call average/peak, node/active-body counts, static/render memory, immune/minion/cytokine counts, plus Level 5 route requests/s and anatomical geometry queries/s. The associated diagnostic code is off when the overlay is disabled. No profiling-based gameplay optimization has been applied. Latest headless 20-minion stress measurements: Windows 87.023 ms average step / 504.396 ms physics monitor; Linux 72.759 ms / 421.054 ms. These synthetic headless values are not comparable to rendered Android FPS and do not isolate the primary bottleneck.

Static source review identified candidates only: the Level 5 mobile tissue shader evaluates the chamber/corridor signed-distance shapes and procedural noise per rendered fragment; `LungsMap.cavity_sdf()` checks 17 chambers and 16 corridors per geometry query; minion enemy/formation scans and all entities' physics may add CPU work; cytokine particles add transient nodes and drawing. Level 5-only shader/map work cannot explain reported lag in Levels 1–4. The headless 20-minion/96-particle stress sample exposes high aggregate physics cost but does not prove which system dominates or represent the tester's workload. No candidate is identified as the primary bottleneck until on-device controlled comparisons are captured.

On the newly exported APK, `adb install -r` succeeded on Huawei MGA-LX9 at 720×1600 / 320 dpi with the same signing certificate and no data clear. The tester later unlocked the phone and left the game available. PERF captures were collected for all five levels; screenshots and readings are recorded below. Android framework `gfxinfo` did not expose useful native Godot timings, so the values are from the game's own opt-in overlay.

Level 5 navigation is manually accepted for the tester-reported eight checks and conditions on the prior APK. Android performance is unresolved: live overlay captures show 7.5–15 FPS across the five levels. No profiling-based gameplay optimization has been made. Live host/client functionality and interactive browser gameplay remain unverified.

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
| Install | Huawei MGA-LX9: `adb install -r` succeeded; package version remains 1.0.0. No uninstall/data clear |
| Gameplay launch | Interactive gameplay reached after the device was unlocked; PERF samples captured across all levels below |

### Latest Android FPS profiling

Device: Huawei MGA-LX9, Android 10, 720×1600 landscape display, 60 Hz. The game was idle during the captured windows (no movement and zero minions); immune populations differ by level and therefore affect comparability. PERF aggregates a two-second frame window. These are measured observations, not before/after optimization results.

| Level | Avg/current FPS | Frame time p50/p90/p99 (ms) | Process/physics (ms) | Draw calls avg/peak | Immune/minion/chemical | Screenshot |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| 1 Nasal Passage | 7.5/7 | 136.4/136.7/136.7 | 133.05/1.72 | 2890/2890 | 12/0/0 | `docs/screenshots/android-level1-perf.png` |
| 2 Pharynx | 12.3–12.8/13 | 78.3–80.3/78.3–86.3/78.3–93.0 | 22.86–30.44/18.06–25.25 | 433/433 | 24/0/0 | `docs/screenshots/android-level2-perf.png` |
| 3 Larynx | 7.6/7 | 127.8/144.4/145.8 | 17.10/30.76 | 327/327 | 27/0/0 | `docs/screenshots/android-level3-perf.png` |
| 4 Trachea | 15/15 | 66.7/67.7/74.1 | 28.13/23.58 | 654/662 | 26/0/0 | `docs/screenshots/android-level4-perf.png` |
| 5 Lungs | 7.5/6 | 129.6/146.3/146.3 | 22.60/28.69 | 540/540 | 31/0/0 | `docs/screenshots/android-level5-perf-on.png` |

An additional Level 2 window measured 12.3/13 FPS with 80.3/86.3/93.0 ms p50/p90/p99 and 27.50/25.25 ms process/physics time. A short PERF-on/off CPU-thread comparison on Level 5 found the GLThread at about 96–105% of one CPU core in both states, while the GPU backend thread was about 0–4%; the optional overlay is not the cause of the observed frame rate. Thermal status remained 0 (normal), GPU temperature was about 47 °C and battery temperature about 33–35 °C. This does not isolate GPU execution, driver waits, or game-script costs as the primary root cause. One Level 4 attempt reached Game Over during an idle wait; that invalid window was discarded and the table uses the successful retry captured before health loss.

The measured results confirm that the reported lag remains and is severe on Levels 1, 3, and 5. The user asked to stop after measurements until a specific gameplay code change is approved. Do not modify gameplay/shader code or claim a fix before that approval and subsequent device validation.

Read-only source inspection after profiling identified a Level 1 candidate: `scenes/muscle_lining.gd` runs as an `@tool` Node2D and constructs a string signature from the floor/pocket polygon arrays and transforms every runtime `_process` frame, then loops through generated wall cells to draw a polygon and outline per cell. This matches the Level 1 sample's unusually high 133 ms process time and 2,890 draw calls, but the profiler does not attribute those costs to this node, so it remains a hypothesis. Proposed first code change for approval: keep the editor-time geometry signature/rebuild behavior, but in runtime build the static lining once in `_ready` and skip per-frame signature serialization. Preserve the current geometry and visual output. Validate with the existing focused regressions, a same-device Level 1 PERF A/B, and a visual check before proceeding to any other level-specific optimization.

## Deployment evidence still required

Record actual values; do not copy placeholders as results.

| Evidence | Actual value |
| --- | --- |
| GitHub Actions workflow URL and result | CI PASS: [run 47777528400](https://github.com/SafeWorm59/Invasion/actions/runs/47777528400); regression and Web export jobs passed on `Sertin` |
| Tested source commit SHA | `dd3f2144f570278aaa4e451d328e630ef4b26832` (hosted CI only; not deployed) |
| Web artifact name and size | `invasion-web-dd3f2144f570278aaa4e451d328e630ef4b26832`, 15,074,964 bytes, artifact ID `16040523393`; SHA-256 `e3750878369f01eb543a0d98ff389b0c7cb11bc18667ef9a421073d1627cb077` |
| Self-hosted runner label and OS version | Pending: no runner registration |
| Docker image tag and embedded revision label | Local diagnostic image label and `/health`: `local-diagnostic-20261207` |
| Health-check URL and result | `http://127.0.0.1:18081/health` → `revision=local-diagnostic-20261207` (container since removed) |
| Deployment duration | Local isolated test A 15s, B 12s; not a lab deployment |
| Rollback target SHA and duration | Local fake A (`111…111`) restored in 3s; invalid fake C auto-recovered to A |
| Browser/device and observed limitations | Edge headless: page/canvas and all resources downloaded; interactive runtime unverified. Huawei: initial display was locked/asleep; later unlocked and live FPS captures were collected as recorded above. Multiplayer remains unverified. The successful CI run was not a PR or deployment run |

The successful run verifies live GitHub Actions CI and artifact creation. It does not verify PR merge protection, main-branch deployment, the laboratory runner, deployed health, or rollback on the lab host.

## Required screenshots

Use the checklist in `docs/screenshots/CHECKLIST.md`. Save genuine screenshots in that folder and link the selected CI/deployment evidence as `docs/pipeline.png` only after capturing it. No screenshots are generated by the local implementation.

### Task 278.1 — Android optimization and diagnostic results (2026-12-07)

This update supersedes earlier statements that no gameplay optimization had yet been applied. The approved Level 1 runtime geometry-cache change was implemented; it preserved geometry/editor behavior but produced no measurable Android FPS or draw-call improvement by itself. Temporary debug-only controls enabled one-variable comparisons; no shipping features were removed.

- Windows regression suite: 20/20 sequential scripts passed. The suite covered the Level 5 272-route set, host-cell spawning at anatomy/collision boundaries, multiplayer tests, pause across all five levels, focused cache tests, diagnostics, and load tests. Headless editor validation passed. Linux suite could not start: Ubuntu 26.04.1 WSL lacks `godot`, `godot4`, and `godot-mono`; no installation or WSL configuration change was made.
- Level 1 native: 7.5 FPS, 139.6/140.0/140.0 ms frame p50/p90/p99, 136.89/1.80 ms process/physics, 2,892 draw calls. Lining suppression: 60 FPS, 16.7 ms frame percentiles, 15.82/4.59 ms process/physics, 132 draw calls. 75% resolution, shader, immune-visual, HUD/minimap, particle, and PERF-UI comparisons remained at approximately 7.5 FPS.
- Level 5 native: 7.5 FPS, 133.3/143.8/144.2 ms frame percentiles, 27.21/33.47 ms process/physics, 541 draw calls. Lining suppression reduced average calls to 382; shader suppression to 330; both remained near 7.5 FPS. Lower render size and particle suppression also did not improve FPS. Some later HUD/immune readings overlapped Android system/PiP overlays and were excluded as uncontrolled.
- Level 3 native: 7.5 FPS, 130.0/144.7/147.6 ms frame percentiles, 16.60/32.78 ms process/physics, 332 average/337 peak draw calls, 27 immune cells, zero minions. Shader A/B was invalidated by Game Over before a matched window completed.
- Measured cache-path CPU method time: 57.219 µs before versus 0.462 µs after for explicit test calls, but runtime `_process` is unscheduled and the actual device showed no FPS/draw-call gain. Separate Level 1 movement samples remained 7.5 FPS and 2,890 calls before/after.
- New installed diagnostic APK: `builds/android/Invasion-diagnostic-20261207-2242-controls-hudfix.apk`, 35,050,878 bytes, SHA-256 `52219CF7AC25F523A1680012CFD238C33E6569764418789F0F338E417A737F25`; v2/v3 signing verified with the established debug certificate. Installed via `adb install -r`, no app-data clear or uninstall. Prior APKs retained.
- The 60 FPS L1 lining-suppressed A/B justifies a separately approved batching/mesh rendering prototype. No such architecture rewrite has been implemented. Task 278.1 made no CI, deployment, commit, or push changes. Android lag is not resolved.

Exact next human action: approve or decline a separate Level 1 batched-lining rendering prototype. Full evidence and detailed tables are in `IMPLEMENTATION_CHECKPOINT.md`; Linux validation still requires an approved Linux Godot 4 installation/runner.

### Clean Android APK packaging correction — 2026-12-08

Archive inspection found the prior diagnostic APK contained local `builds/validation` browser-profile metadata and screenshot imports. That artifact is retained but superseded. The Android export preset now excludes `builds/validation/*` and `docs/*`; `aapt list` confirmed zero matching entries in the replacement APK.

- Clean APK: `builds/android/Invasion-diagnostic-20261208-0004-controls-clean.apk`; 33,003,208 bytes; SHA-256 `65A1608CEF5CE8714FE4F68A3602FD38245F309F2F009959C638B71628A54FA7`.
- `apksigner`: v2/v3 pass, same established debug certificate. `adb install -r`: success; first-install timestamp preserved and no clear/uninstall was performed.
- The final phone launch check is pending because the Huawei had relocked and Doze/keyguard prevented an unobstructed screen capture. This does not change the earlier successful gameplay comparisons on the installed diagnostic build.

### Task 278.4 — Android static-rendering isolation (2026-12-08)

This task changed no CI/deployment configuration and made no commit or push. Windows and Linux full regression runs each completed 23/23 scripts with zero failures, sequentially. Logs are `builds/validation/task2784-windows-regression-final.log` and `builds/validation/task2784-linux-regression-final.log`. The Linux wrapper emitted CRLF warnings, but all 23 Godot processes exited 0 and its parsed summary was `TOTAL=23 FAILED=0`.

The Level 1 batched lining outline now uses one mesh from the same 15,456 source segments, with a narrow alpha fringe to approximate antialiasing; original drawing remains selectable. Mesh size is 185,472 vertices / 92,736 triangles. In three five-second Android outline-only windows it measured 58.43–60 FPS, 9 calls and about 93,410 steady primitives, versus 7.48–7.50 FPS, 25 calls and about 278,892 primitives for the previous antialiased line path. Corrected full-static-scene windows reached 58.26–60 FPS with collision enabled. Normal Level 1 stationary gameplay reached 60 FPS in five consecutive windows (12 immune cells, no minions; 134–135 calls; frame p50/p90/p99 all 16.7 ms).

The separate 5.09-second movement sample measured 20.4 FPS, frame p50/p90/p99 16.7/133.3/138.9 ms, process/physics 30.30/27.17 ms, 172 average/201 peak calls, 12 immune cells, 2 minions and 24 particles. A preceding idle window was 60 FPS with zero minions; movement spawned entities, so this is not a movement-only causal comparison. Levels 2–5 remain unresolved: earlier readings L2 12.4–12.6, L3 7.6–8.2 and L5 7.5 FPS; one valid early Level 4 window before Game Over measured 7.7 FPS. No broad Android performance resolution is claimed.

Perfetto/atrace capture failed on the Huawei (out-of-memory, permission, or disconnected-service errors); SurfaceFlinger provided no presentation timestamps, Android `gfxinfo` had no native Godot frame data, and GPU counters were unavailable. GLThread at 41–43% of one core and Mali backend at 17–19% are CPU scheduling observations, not a GPU-time measurement. Device thermal status was normal.

Diagnostic APK: `builds/android/Invasion-diagnostic-20261208-110100-task2784-outline-mesh.apk`, 33,036,556 bytes, SHA-256 `87ECC880A55EABE7D43E2BD6A800B7BB8D116FCE6437C46FEAFDA04F1AD15A3C`; v2/v3 signatures verified, certificate fingerprint `e4edf95494c5a780d9fe7950d169b55b7295c6bcc5fe7b13b34ad060c6e463aa`. Installed via `adb install -r` without uninstall or data clear; earlier APKs remain.
