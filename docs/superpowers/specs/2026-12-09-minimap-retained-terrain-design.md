# Retained Minimap Terrain Design

## Intent

Reduce repeated minimap rendering work on Android after Level 3 profiling measured about 5.8 ms per minimap draw in a low-FPS active-combat window. The minimap must retain its existing appearance, dynamic entity markers, objective state colors, exit marker, legend, and safe-area layout.

## Scope

Move the static minimap panel, map background, and cached terrain polygons/outlines into a retained child CanvasItem. Keep player, enemy, host-cell and exit markers plus the legend in the existing dynamic minimap Control. Build the static layer when level bounds and outline become available, then redraw it only when the provider/geometry or control size changes. Levels without a map provider must keep their mapping hint and legend.

## Approaches

- **Retained child CanvasItem (selected):** isolates static drawing commands from marker redraws, preserves vector rendering and current geometry. Small structural change; test with existing Godot integration patterns and Android sampling.
- Cached texture: reduces CanvasItem draw submission but adds viewport/render-texture lifetime, resolution scaling, and rebuild complexity. Not needed unless retained vector drawing remains expensive.
- Rebuild a dynamic antialiased mesh each frame: rejected because it repeats known expensive geometry work and does not retain static terrain.

## Constraints and anti-goals

Use Godot 4.7 GDScript and preserve GL Compatibility and Android support. Keep the legend, colors, marker shapes, collision/gameplay logic, and update cadence unchanged. Do not claim a performance improvement until an equivalent device run demonstrates it. Do not fold unrelated dirty working-tree changes into a commit.

## Verification

Add a regression that loads a real minimap with a provider and confirms the static terrain layer is built from the provided outlines and remains the same layer as dynamic state changes. Run the focused regression, Godot project import, `git diff --check`, then export/install a uniquely named Android debug APK and compare active Level 3 windows at BASE. Record the exact build hash and limitations.
