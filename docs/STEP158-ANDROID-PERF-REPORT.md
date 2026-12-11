# Step 158 — Level 3 Android Profiler

**Run date:** 2026-12-09 (Asia/Manila)
**Device:** Huawei MGA-LX9, Android 10, 720×1600/60 Hz; Mali-G51 GLES 3.2
**Branch/HEAD:** `Sertin`, `912c077` (`Optimize Level 2 Pharynx rendering with baked tissue textures`)
**Working tree:** pre-existing edits in `export_presets.cfg`, gameplay scripts, generated Level 2/3 assets, bake scripts, and a pharynx cache test. No source files were changed during this profiler checkpoint; all edits were preserved.

## Build and installation

- APK: `builds/validation/Invasion-20261209-222023-step158-profiler.apk`
- Export: Godot `4.7.stable.official.5b4e0cb0f`, Android debug export succeeded at 2026-12-09 22:20:23 local time.
- Size: 36,173,127 bytes
- SHA-256: `831165DD8B2F6767147DD4A09C2D821ACF2265AEEFB57AE5A1BF53B361E89EED`
- Install: `adb install --no-incremental -r` succeeded. App launched; no app crash observed.
- Working-tree APK is ignored and was not staged or committed.

## Physical Level 3 evidence

Screenshots are genuine device captures in `builds/validation/` with the APK timestamp prefix. They show the main menu, all five level cards, the Level 3 Larynx HUD and controls, the PERF menu at BASE, movement/HUD state, and active capture combat. Full diagnostic logcat snapshots are saved as `*-logcat.txt`; curated samples are in `Invasion-20261209-222023-sample-extract.txt`.

PERF was on and diagnostic mode remained **BASE**. Sampling windows are five seconds. “Stationary” means the player stayed at its spawn position on screen; “movement input” refers to ADB joystick swipes (world displacement was not independently measured). The first Level 3 session produced stationary windows at 34.0, 48.5, and 39.3 FPS (mean 40.6; lowest window 34.0). Their frame-time p50 ranged 19.0–28.3 ms, p90 26.7–33.3 ms, p99 37.6–41.7 ms. Draw-call average ranged 336–358, with peak 365. Counts were 27 immune cells, zero minions, and 0–24 particles.

Movement-input windows ranged 29.2–53.6 FPS; the lowest window had p50/p90/p99 33.3/40.5/50.6 ms. This was not a controlled comparison because entity and particle counts changed during play.

After restarting and issuing Capture, live combat windows measured 37.6, 12.7, and 8.6 FPS. The lowest was **active gameplay**, not a pause or game-over screen: the screenshot shows 100/100 virus health, 27 immune cells, 72 particles, and the Level 3 objective HUD. That window recorded p50/p90/p99 of **119.9/140.1/144.8 ms**, process/physics monitor 24.08/34.44 ms, and 364 average / 367 peak draw calls. Entity counts were one minion in the preceding two windows and zero in this last window. Combat acceptance (≥30 FPS sustained) **failed**.

## Instrumentation findings

In the 5.14-second low-FPS active-combat window:

| Subsystem | Calls | Accumulated time | Mean per call | p95 per call |
|---|---:|---:|---:|---:|
| macrophage physics | 2,156 | 1,044.1 ms | 484 µs | 1,017 µs |
| macrophage draw | 1,078 | 588.2 ms | 546 µs | 836 µs |
| minion physics | 250 | 361.7 ms | 1,447 µs | 1,939 µs |
| cytokine physics | 17,664 | 531.0 ms | 30 µs | 112 µs |
| cytokine wall query | 8,832 | 162.4 ms | 18 µs | 21 µs |
| cytokine draw | 8,880 | 803.3 ms | 90 µs | 150 µs |
| immune physics | 4,620 | 286.9 ms | 62 µs | 116 µs |
| immune move-and-slide | 4,620 | 93.6 ms | 20 µs | 65 µs |
| target acquisition | 4,620 | 72.5 ms | 16 µs | 32 µs |
| dendritic physics / draw | 1,540 / 866 | 139.9 / 55.7 ms | 91 / 64 µs | 100 / 198 µs |
| minimap draw | 29 | 168.0 ms | 5,792 µs | 7,374 µs |
| host-cell draw | 44 | 17.1 ms | 388 µs | 607 µs |

The biggest measured script costs in this combat window are macrophage physics and drawing, cytokine drawing, minion physics, and static-plus-dynamic minimap drawing. These are overlapping callback wall times, not frame costs or GPU timings. The high cytokine call counts coincide with the 72-particle window. Repeated minimap drawing spends about 5.8 ms per draw at p50-like mean, and terrain polygons/outlines are resubmitted alongside moving markers. This supports the requested retained static-terrain layer as a focused next optimization; it does not establish that it alone will meet the combat FPS target. Macrophage behavior/drawing is the other primary investigation target.

Two `DENDRITIC_SPRITE_RENDERER=CACHED frames=32` messages were observed in each Level 3 launch, while five dendritic cells are planned by `larynx_level.gd`. The instrumentation shows five dendritic physics callbacks per physics tick, but does not identify which instances use cached drawing. The activation-count discrepancy remains unresolved and needs per-instance cache evidence.

No `minion_draw` sample appeared in the low-FPS window (only 18 calls); no reliable attribution can be made from that sample. No successful Level 3 completion/exit test was performed in this physical run. A Messenger bubble briefly covered controls and invalidated one input attempt; the affected interval was excluded from clean movement/combat interpretation. A later screenshot confirms active gameplay and was not obscured.

## Checkpoint status

- Godot editor headless import completed. It printed an orphan `StringName` shutdown diagnostic; no GDScript compile failure was reported in the import output.
- Android debug export, install, main-menu launch, Level 3 selection, diagnostics BASE mode, and physical combat capture succeeded.
- `git diff --check` passed. No regression test suite was run in this profiler-only checkpoint; the previous checkpoint reported its focused tests passing, as recorded in `IMPLEMENTATION_CHECKPOINT.md`.
- No gameplay optimization, commit, or push was made. `Sertin` remains at `912c077`; all pre-existing local modifications remain untouched.
- **Next executable task:** add a regression around the minimap’s static terrain layer, then retain its terrain/background in a child CanvasItem while the parent redraws only dynamic markers and legend. Verify on the same phone with equivalent Level 3 conditions. Follow with macrophage costs and per-instance dendritic-cache diagnostics.
- Broader levels 3–5, levels 1–2 revalidation, multiplayer/device matrix, Windows/Web, and repository-wide requirement audit remain outstanding; this report does not mark those requirements complete.

## Retained-terrain follow-up

Implemented the bounded minimap optimization after the initial profile. `scenes/minimap_terrain_layer.gd` now retains panel/map backgrounds and static terrain fills/outlines; the existing minimap redraws dynamic markers, hints, and legend. The child follows the minimap rect and rebuilds mapped terrain only when provider geometry or layout size changes.

- The new `MINIMAP_STATIC_TERRAIN_TEST` was observed failing before the child existed, then passed after implementation. It validates the provider polygon mapping, retained polygon/edge arrays, stable child identity, and no duplicate layer after entity changes.
- Headless Godot editor import passed. Full sequential regression suite passed: **26 passed, 0 failed**, including `minimap_static_terrain_test.gd`, the multiplayer arena objective test, all navigation/combat tests, and `minion_wall_probe.gd`. Log: `builds/validation/Invasion-20261209-task158-regression.log`.
- New APK: `builds/validation/Invasion-20261209-224421-level3-minimap-retained.apk`, 36,177,398 bytes, SHA-256 `129EE8A7C05070DF005DC07BD31B8249E02CF4AF771058A62CD4D36EFCDBBB1C`. Export and `adb install --no-incremental -r` succeeded. It launched through the main menu and Level 3 without Godot script errors. Screenshot `Invasion-20261209-224421-level3.png` shows terrain, all marker layers, legend, HUD and touch controls intact.
- With PERF enabled at BASE and 27 immune cells / zero minions / 24 particles, three post-change live windows measured 54.2, 39.3, and 39.3 FPS; p50/p90/p99 were 16.7/25.0/33.3, 24.1/31.0/44.8, and 25.0/28.7/52.0 ms. Draw-call averages were 333, 354, and 384. These are active-gameplay samples; no game-over windows are included.
- In those windows minimap draw cost was 73.2, 71.7, and 69.3 ms accumulated over about five seconds (1.98, 1.99, 1.92 ms/call; 36–37 calls). Earlier pre-change samples were 189.6, 198.4, and 198.6 ms over five seconds (about 5.27–5.37 ms/call; 36–37 calls). The per-call mean fell about 64% under these similar, but not perfectly matched, workloads. Macrophage physics remained about 966–1,010 ms accumulated per five-second window and macrophage draw about 488–505 ms where sampled. Overall FPS did not show a comparable stable improvement, so this change is accepted only as a minimap-rendering improvement, not a Level 3 combat fix.
- A later automated input happened after the stable samples and the next screenshot showed Game Over. Its surrounding postmortem/idle windows are excluded from performance claims. This physical run therefore does not validate post-change sustained combat or Level 3 completion.
- `git diff --check` passed after the source change. No commit/push yet. The prior user modifications remain unstaged and untouched.
- **Next:** investigate macrophage physics/draw and cytokine rendering using the captured combat scope, clarify the two-per-launch dendritic-cache activation messages versus five planned cells, then repeat active-combat BASE measurements and Level 3 acceptance checks.

## Macrophage follow-up and cache experiment

The retained minimap optimization and its regression were committed to `Sertin` as `8ca1e58b2f249a399bdeb21b0618f4af0eaf2f26` and pushed to `origin/Sertin`. The pre-existing working-tree edits and experiment files remain unstaged.

Additional diagnostic scopes isolated the macrophage physics time. In a stationary Level 3 window with 27 immune cells, zero minions and no particles, macrophage physics accumulated 1,093.9 ms over 5 seconds; membrane outline regeneration accounted for 979.8 ms (933 µs/call, p95 1,010 µs). Restraint scanning was 2.7 ms total, target acquisition 23.7 ms, and move-and-slide 35.6 ms. This identifies membrane regeneration as the dominant measured macrophage physics callback.

A cached angular/trigonometric basis experiment preserved the 36-point outline fixture and passed the then-current full suite (28/28), but the same device did not show a performance gain. On-device membrane scope measured about 962–965 µs/call versus 933 µs/call before; overall sample FPS varied 25.9–53.1. The experiment was removed from the working source because it did not improve the measured cost. A fresh APK was exported and installed (`builds/validation/Invasion-20261209-optimized-membrane.apk`, 36,181,494 bytes), but its sample does not establish a combat result. The captured excerpt is `builds/validation/Invasion-20261209-optimized-membrane-logcat-sample.txt`.

The diagnostic-only macrophage subscopes remain in the working tree with `tests/macrophage_profiler_test.gd`; this is useful attribution, not a gameplay optimization. The failed cache hypothesis is not included in the accepted changes. The 8.6 FPS active-combat result remains the best controlled combat evidence, so the ≥30 FPS combat target remains unmet. Level 3 completion and the broader platform/level acceptance checks remain outstanding.

## Step 158 resumed � 2026-12-10 follow-up

The post-cache Level 4 BASE run on the MGA-LX9 reported 41.0 FPS (5.00 s) and 39.3 FPS (5.02 s), with 26 immune cells, zero minions and zero particles. The first sample screenshot shows active play at 10/100 virus health. A later screenshot showed game over and is excluded. The cached renderer loaded all 10 tiles (`TRACHEA_TISSUE_RENDERER=CACHED tiles=10`). The unique APK is `builds/validation/Invasion-20261210-task158-trachea-tissue-cache.apk`, 36,974,563 bytes, SHA-256 `374C705A025AD2506C046540B7C7ACA5F2C64041FF1AA2990D6E7688D6BE0A8B`. Compared with 14.7�14.8 FPS using the procedural shader and ~39 FPS with TISSUE OFF, this provides evidence that the procedural tissue shader was the largest measured Level 4 rendering bottleneck. It preserves the tissue appearance with a baked texture and procedural fallback.

Particle mode behavior was fixed so particles spawned after `PARTICLES OFF` selection are hidden; the automated regression passed, including restoration on BASE. Phone selection was verified, but no particle spawned during the physical interval. Dendritic cache logs now show all five planned sentinels cached (`radius=30`, seven dendrites each), resolving the prior apparent undercoverage.

Investigation of the existing Level 3 extended combat logs showed macrophage physics, cytokine draw, macrophage draw, and cytokine physics as the largest remaining instrumented callback totals; collision queries and detection were smaller. The low-FPS 5.14-second interval had 27 immune cells, zero minions and 72 particles. These are script callback wall-time totals and overlap; available logs do not isolate GPU/engine overhead. Off-screen macrophage outline throttling and new-particle hiding were implemented and focused tests passed. On the lower, 24-particle Level 3 active-action workload, the optimized build measured 59.0�60.0 FPS and cut membrane outline work from around 0.98 s to 0.15�0.19 s per five seconds. The earlier 72-particle load has not been repeated, so the intensive-combat target is not yet established. Level 5 initial active play measured about 30.3 FPS, not an intensive combat run.

The full suite rerun after Trachea changes could not execute in the current shell because `godot` is not on PATH; it reports 29 command-not-found failures. The last full successful suite was 28/28 before Trachea support, while focused Trachea cache and navigation checks passed after. No new commit was made; `Sertin` and `origin/Sertin` remain at `1e5e239b911cc098163714d78e65c7e10be6a19a`. Godot availability, high-load Level 3 reproduction, and Level 5 combat remain open.

## Task 159.1 regression rerun � 2026-12-10

The runner is `scripts/ci/run_godot_tests.sh`. The requested Godot 4.7 console executable exists at `C:\Users\Mae\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe` and reports `4.7.stable.official.5b4e0cb0f`. Passing the absolute executable as `GODOT_BIN` in the Git Bash process ran all **29 entries: 29 passed, 0 failed**. Full output is `builds/validation/Invasion-20261210-task159-full-regression.log`. The initial attempt from PowerShell did not propagate the variable to Bash and WSL could not execute the Windows path; both were environment invocation failures, not test failures. The Trachea cache test passes but its process reports 4 leaked ObjectDB instances and 2 resources in use during shutdown; no parse/script errors occurred and the suite exited successfully. Headless editor import and isolated Level 5 minion-routing regression also pass.

The phone reinstalled/launched the cached-tissue APK and showed normal Level 4 tissue/gameplay. A new intensive combat sample was not obtained: ADB touch automation interacted with the diagnostic dropdown/game controls inconsistently and the game reached Game Over. Those intervals are excluded; no new FPS or Level 4 completion/control claim is made. Keep the prior active Level 4 39.3�41.0 FPS and Level 3 59�60 FPS / 24-particle evidence, and their stated workload limits. The requested 72+ particle / 5�8 minion run and end-to-end Level 4 objectives, wall/navigation/exit/progression checks remain open.

### Level 5 source inspection � Task 159

`scenes/lungs_wall_lining.gd` already samples the airway wall into static cell polygons, precomputes capsule/nucleus geometry at ready time, and culls drawing to the camera bounds. It invalidates its draw bounds only after camera motion of at least 24 world units or a zoom/viewport change. `scenes/lungs_anatomy.gd` draws airway edges and alveolar clusters from a single CanvasItem. The optimized 49-node airway route graph/cached minion routing passed `lungs_minion_routing_test.gd` again. This source review did not establish an Android rendering bottleneck; no further Level 5 renderer change was made without a controlled device measurement. Intensive Level 5 combat and BASE wall-lining measurements remain outstanding.

Step 159 did not produce a clean ADB-controlled combat sample: device taps missed the intended controls during the attempt, and resulting later frames were paused/game-over or selected diagnostic modes. They are excluded from performance claims. No code was staged, committed or pushed; user edits remain mixed in several worktree files. This is a partial verification checkpoint only.

## Task 204�206 release check (2026-12-11)

The latest APK `builds/validation/Invasion-20261211-STEP204-FINAL.apk` was exported, installed with ADB, and its app activity observed in the foreground. SHA-256: `4C33D0416AE8B97D959DFAC3D8AB9446D8F3FDD85A31CFFDE477BC181A1F496C`. Full 31-entry regression suite passed, including multiplayer connection-readiness / visual replication and Trachea cache teardown coverage (`builds/validation/Invasion-20261211-final-regression.log`). The Trachea teardown warning was traced to retained MusicManager Ogg resources; explicit audio release plus a short teardown frame wait removes the warning in the focused test.

Performance remains workload bounded. Existing Level 4 cached-tissue BASE is 39.3�41.0 FPS with 26 immune cells and no minions/particles; earlier Level 3 intensive combat is 8.6 FPS at 72 particles; later Level 3 BASE is approximately 59�60 FPS with 24 particles and no minions. No valid new active-combat run or cross-level 5�8-minion result was obtained, so sustained 30 FPS is not established. Level 5 wall geometry already caches and camera-culls; no unsupported edit was made.

The observed multiplayer connection issue was an RPC sent while ENet was still connecting. The connected-state gate and automated readiness test pass; animation/state replication review and visual proxy tests pass, but device-to-device sessions and three reconnecting matches remain unverified. Windows source runs in the local Godot editor; standalone Windows export is unavailable until the Windows export template is installed. See `docs/DEMO-GUIDE.md` for launch, controls, progression, LAN setup, and one consolidated physical verification procedure. Working tree is still dirty and intentionally uncommitted; local and remote `Sertin` remain `3910c346f61bbc16e7f717303668bf0893cc8f54`.

#### Step 206 physical LAN report (2026-12-11)

The user reported: LAN reconnection passed; consecutive LAN matches passed; three-player LAN connectivity passed; and three-player gameplay passed. Noticeable laptop lag occurred during three-player gameplay and remains a known performance limitation. These are user-reported physical results; no new optimization cycle or independent latency/frame capture was performed in this finalization step. Automated regression result remains 31/31 passed.

#### Step 206 GitHub release (2026-12-11)

Committed and pushed the multiplayer release checkpoint to `Sertin` as `c16b6e0b598aed49abc13abcf0a7203faa4113f5`. The Android APK is the sole asset in release `step206-final-2026-12-11`: https://github.com/SafeWorm59/Invasion/releases/download/step206-final-2026-12-11/Invasion-20261211-STEP204-FINAL.apk . GitHub reports 36,986,851 bytes and SHA-256 `4c33d0416ae8b97d959dfac3d8ab9446d8f3fdd85a31cffde477bc181a1f496c`; a full download-and-hash matched the local APK.

There were no APKs tracked on the branch or assets in previous releases. Older validation APKs and their `.idsig` sidecars were removed, keeping only `Invasion-20261211-STEP204-FINAL.apk` plus its signing sidecar in `builds/validation`. Diagnostic APKs in `builds/android` remain untouched. Main was not modified. User-reported physical reconnect, consecutive-match, and three-player tests passed; noticeable laptop lag under three-player play remains a known limitation. No additional optimization cycle was performed.
