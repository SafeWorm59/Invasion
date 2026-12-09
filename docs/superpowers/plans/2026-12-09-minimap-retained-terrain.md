# Retained Minimap Terrain Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Keep static minimap terrain out of recurring marker redraws without changing the map’s visible behavior.

**Architecture:** A retained child CanvasItem owns the panel, map background, and mapped terrain fills/outlines. The existing Minimap Control retains live markers, exit state, mapping hint, and legend.

**Tech Stack:** Godot 4.7, GDScript, Godot SceneTree integration tests, Android ADB.

**Spec:** `docs/superpowers/specs/2026-12-09-minimap-retained-terrain-design.md`

## Global Constraints

- Preserve existing Level 1–5 minimap behavior and safe-area placement.
- Preserve GL Compatibility, Android support, marker semantics, and gameplay quality.
- Do not stage unrelated working-tree changes or APK binaries.
- Capture physical performance only under equivalent active conditions; exclude pause and game-over windows.

## Review Focus

- A provider with multiple polygons must retain all fills and outlines.
- A missing/invalid provider must still show the mapping hint and legend.
- Entity changes must redraw markers without rebuilding terrain geometry.
- Minimap resize/safe-area changes must keep the retained layer aligned.
- Multiplayer objective state colors and unlocked exit markers must remain dynamic.

### Task 1: Retain static terrain separately

**Files:**
- Modify: `scenes/minimap.gd`
- Create: `tests/minimap_static_terrain_test.gd`

**Interfaces:**
- The static child is named `StaticTerrainLayer` and owns panel/map backgrounds plus terrain polygon/outline rendering.
- Minimap’s existing provider contract remains `minimap_bounds() -> Rect2` and `minimap_outline() -> Array`.

- [x] **Step 1: Write a failing SceneTree integration test** proving a provider-backed minimap creates one static terrain layer with mapped polygons/edges, and that changes to entities leave that layer and cached geometry intact.
- [x] **Step 2: Run the focused test** with `Godot_v4.7-stable_win64_console.exe --headless --path . --script res://tests/minimap_static_terrain_test.gd`; confirm the expected missing-layer assertion fails.
- [x] **Step 3: Implement the retained child layer** and route static background/terrain drawing into it; preserve marker/legend drawing and resize alignment in the parent.
- [x] **Step 4: Run the focused test and project import**; inspect output for script errors and warnings.
- [x] **Step 5: Run `git diff --check` and inspect only the intended minimap/test diff.**
- [x] **Step 6: Export/install a uniquely named Android debug APK, capture equivalent active Level 3 BASE windows, and compare FPS, frame-time percentiles, draw calls, and entity counts against `docs/STEP158-ANDROID-PERF-REPORT.md`.**
- [ ] **Step 7: Commit and push only the verified minimap/test/report changes to `Sertin`; record the commit and APK hash.**

## Coverage check

This plan covers the selected retained-CanvasItem implementation and its stated limits. Macrophage optimization and dendritic cache coverage are separate follow-up work, not bundled into this rendering change.
