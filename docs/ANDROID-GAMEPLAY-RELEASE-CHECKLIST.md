# Android Gameplay Release Checklist

Install the diagnostic build using `adb install -r <apk>` only after confirming the package signature matches the installed app. Do not uninstall or clear app data. Record device model, Android version, display refresh rate, APK SHA-256, and the tested build.

## Recorded Android results for the 2026-12-07 diagnostic build

These are the device observations supplied by the tester for `Invasion-diagnostic-20261207-062217.apk`; FPS and frame time were not recorded.

| Level | Observed performance |
| --- | --- |
| 1 — Nasal Passage | Slight lag |
| 2 — Pharynx | Slight lag |
| 3 — Larynx | Slight lag |
| 4 — Trachea | Slight lag |
| 5 — Lungs | Severe lag |

The tester reports all eight Level 5 checks passed under the tested conditions: minions did not pass through walls; spawned outside wall tissue; navigated corners; traversed chambers; recovered from obstacles; multiple minions navigated correctly; walls/background textures rendered; and combat worked. This is manual acceptance of those Level 5 navigation and gameplay checks for that build and test session. It does not establish performance acceptance or multiplayer acceptance.

## Five-level regression

- [ ] **Level 1 — Nasal passage:** move along the full playable route; collide with walls; enter/exit at least one host cell; pause/resume and restart.
- [ ] **Level 2 — Pharynx:** traverse each narrow passage and turn; verify no wall penetration or getting stuck; infect a host cell and emerge.
- [ ] **Level 3:** cross the full level and all constrictions; verify immune collisions/combat, host-cell entry/exit, HUD, pause, and restart.
- [ ] **Level 4:** traverse the route and corners; check host-cell replication, minion creation, immune collisions, and scene exit.
- [ ] **Level 5 — Lungs:** follow the full chamber sequence and passage junctions; inspect minion progress across each chamber/corridor connection; verify no minion/player crosses alveolar walls or becomes trapped at corners.

## Level 5 edge spawns and navigation

- [ ] Infect a host cell immediately beside an alveolar boundary. Verify each produced minion appears on the walkable side with visible wall clearance.
- [ ] Repeat at chamber corners, narrow corridor entrances, and a corridor junction. Watch a FOLLOW squad change chambers around a wall instead of cutting through anatomy.
- [ ] Issue FOLLOW, DEFEND, and CAPTURE commands while the player is in a different chamber. Confirm commands stay responsive and minions do not overlap, jitter against the wall, or teleport.
- [ ] Observe at least 20 minions traversing several chambers. Record any blocked route, stuck time, penetration, unsafe spawn, or desynchronization.

## Frame rate and resource use

- [ ] Connect the phone, launch the diagnostic build, and tap **PERF** in the HUD. Leave the overlay on for 10 seconds to establish its two-second rolling reports.
- [ ] Warm up the device for one minute, then capture at least 60 seconds in each of Levels 1–4 and Level 5. Save screen recordings and transcribe avg/current FPS, frame-time p50/p90/p99, processing/physics milliseconds, draw-call average/peak, node/body counts, memory, enemies, minions, particles, and (in Level 5) route and geometry-query rates.
- [ ] For each capture record display refresh rate, resolution, battery/charging state, thermal status, level location, player activity, minion count, and active effects. Compare like-for-like runs and alternate test order to reduce heat/order bias.
- [ ] Treat sustained frame times above 33 ms (below 30 FPS) as a release issue to investigate. This debug overlay adds sampling and UI work; compare one short PERF-off control run with PERF-on results and note the difference.

## Controlled bottleneck comparisons

Do not infer a primary bottleneck from a single overlay metric. Capture matched runs with one variable changed at a time and restore all settings after each comparison.

- [ ] **Resolution:** compare the same level and camera path at native resolution with a separately exported diagnostic preset at reduced render scale; record the exact scale and screen resolution. Current mobile canvas rendering has no runtime resolution toggle.
- [ ] **Tissue shader:** compare the original and lightweight Level 5 tissue shader in separate temporary diagnostic builds; do not change navigation or collision. Record shader/build identity and identical camera path.
- [ ] **Static walls:** compare draw calls and GPU frame pacing on the same stationary view; inspect the wall-lining segment count and visible area. Keep the anatomy and collisions unchanged.
- [ ] **Immune AI, physics, minion navigation, and cytokines:** capture matched gameplay in a separate test scene/build for each workload. Preserve normal populations and behavior in the actual level; avoid disabling gameplay entities during acceptance runs.
- [ ] **HUD/minimap and off-screen entities:** compare matched recordings with one visual subsystem hidden/throttled in diagnostic-only builds. Continue off-screen gameplay simulation unless separately proven safe.
- [ ] Record average and p90/p99 frame time differences, not just current FPS. Discard runs with materially different thermal state or device activity.

## Multiplayer host/client

- [ ] Connect two devices on the same network; identify which is host and client.
- [ ] Enter a host cell from each role, exit manually, and verify both devices show synchronized visibility/transition state.
- [ ] Complete an eight-second replication and verify minion production and ownership on both screens.
- [ ] Complete all objectives; confirm victory appears only after replication and emergence finish.
- [ ] Test pause/readiness, a temporary network interruption, reconnect/disconnect handling, and return to menu. Save logs for both devices.

## Evidence to save

- [ ] APK SHA-256 and signing certificate fingerprint.
- [ ] Device model, Android build, renderer, and screen refresh rate.
- [ ] Screen recordings for Level 5 wall-edge spawning and chamber traversal.
- [ ] FPS/frame-time and memory/thermal measurements from all five levels, with matched comparison details.
- [ ] Host/client recording and logs for entry/exit, replication, objective completion, and disconnect.
- [ ] Any remaining warning, stuck behavior, wall penetration, or lag with exact reproduction steps.
