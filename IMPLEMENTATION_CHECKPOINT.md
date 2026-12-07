# INVASION Gameplay Audit Checkpoint

## Current checkpoint — 2026-12-07 (Asia/Manila)

### Executive summary
- Completed local Level 5 airway navigation optimization, minion route caching/fail-safe movement, reproducible Godot CI, Web artifact pipeline, Docker deployment/rollback scripts, Android diagnostic export, and test/runbook documentation.
- Tester manually validated the diagnostic Android build's eight Level 5 navigation/gameplay checks (wall containment, safe spawns, corners, chamber travel, obstacle recovery, multiple minions, visuals, combat). Reported slight lag in Levels 1–4 and severe lag in Level 5; no FPS was recorded. Level 5 navigation is accepted under those test conditions, while Android performance is not accepted or resolved.
- After adding opt-in performance sampling and route/geometry counters, Windows and Linux regressions each passed 19/19. The phone was connected but asleep behind its lock screen during the first launch; no FPS samples or controlled device comparisons were captured. No performance optimization has been applied without profiling evidence.
- Linux's earlier inconclusive route test was caused by the WSL profile's incomplete tutorial state pausing the SceneTree. The routing fixture now sets tutorial completion explicitly and restores the original profile state.
- Intermittent multiplayer ObjectDB/audio cleanup warnings were caused by test teardown timing; MusicManager teardown now waits for release. Repeated isolated checks and both final full suites emitted no cleanup warnings.
- The real Godot Web export built into a local Docker image. Homepage/resources, revision health endpoint, and manual plus automatic rollback paths passed isolated local container checks. GitHub Actions, remote settings, lab VM deployment, interactive browser gameplay, and live multiplayer were not run.

### Gameplay changes and evidence
- `scenes/lungs_navigation.gd` now uses 16 authored airway links instead of exhaustive all-pairs graph validation while retaining 49 graph nodes and clearance checks.
- `scenes/lungs_level.gd` owns and builds one shared navigation graph per gameplay level. `scenes/minion.gd` caches routes and waypoints, preserves target refresh behavior, and guards Level 5 movement against blocked/out-of-bounds trajectories.
- `tests/lungs_minion_routing_test.gd` exercises cached routes across chambers, actual host-cell spawning at a Level 5 anatomical and physical collision boundary, rejection of invalid spawns, and out-of-bounds fail-safe behavior.
- F3 on desktop or the mobile HUD's PERF button enables a two-second aggregated diagnostic report: average/current FPS, frame-time p50/p90/p99, process/physics time, draw calls, active nodes/bodies, static/render memory, immune/minion/chemical counts, and Level 5 route/geometry query rates. Instrumentation is off by default and counters only accrue while enabled.
- Latest headless 20-minion load sample: Windows average step 87.023 ms and physics monitor 504.396 ms; Linux average step 72.759 ms and physics monitor 421.054 ms. These synthetic headless timings indicate load in the test but do not establish Android FPS or isolate the rendering/CPU bottleneck.
- Existing headless stress results are not Android rendered-FPS measurements. For 20 minions, the recent Windows run reported 87.023 ms average step and 504.396 ms average physics monitor; these synthetic headless values are workload diagnostics, not device comparisons.
- Observed local pathfinding results: baseline graph build 6,838 ms; optimized build 103 ms (98.5% lower for these single runs); 272 chamber routes plus arbitrary-position route passed. Route-call total 2,048,619 µs, average 7,531 µs; batch including geometric assertions 8,559 ms. These are desktop headless measurements, not Android performance claims.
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
- Automated checks authorized by the user were run locally. No staging, commit, push, merge, tag, runner registration, GitHub setting change, or production deployment occurred. GitHub repository is public with default `main`; no workflow history appeared on the public Actions page. WSL Ubuntu 26.04.1 exists but Docker is not integrated; it is not identified as a dedicated deployment host. VirtualBox lists three inaccessible guest entries and a running Kali guest; no Ubuntu VM can be identified from them. No local Actions runner service was found. A dedicated Ubuntu server and remote runner status require lab/GitHub admin confirmation.

### Remaining work and handoff
1. Wake and unlock the Huawei phone, open the installed profiling APK, tap PERF, and use the checklist to capture controlled 60-second FPS/frame-time, thermal, workload, and memory runs for all levels. FPS is unmeasured and reported severe Level 5 lag remains unresolved.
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
