# Invasion

Invasion is a Godot 4.7 single-player game for Windows and Android, with LAN multiplayer and five anatomy-themed levels. This repository is the existing game project; CI exports the Web preset as an additional browser build.

## Development

- Engine: Godot 4.7 Stable, GL Compatibility renderer.
- Language: GDScript.
- Main project file: `project.godot`.
- Export presets: Windows/Android settings are maintained in `export_presets.cfg`; the Web preset exports to `builds/web/index.html`.
- Local game: open the project in Godot and run the main scene.

Headless project validation and the regression suite:

```sh
godot --headless --path . --editor --quit
GODOT_BIN=godot bash scripts/ci/run_godot_tests.sh
```

On Windows PowerShell, use the installed Godot console executable for individual tests, for example:

```powershell
& 'C:\Path\To\Godot_v4.7-stable_win64_console.exe' --headless --path . --script res://tests/lungs_pathfinding_test.gd
```

## CI/CD

`.github/workflows/pipeline.yml` runs the Godot regression suite for pull requests and pushes to `main`, then exports the Web preset after tests pass. `.github/workflows/deploy.yml` runs from the trusted default branch after a successful CI workflow run from `main`; pull-request workflows have no self-hosted runner job. Deployment serves the tested build from an unprivileged NGINX container, and a failed health check restores the prior commit-tagged image.

See [CI/CD setup](docs/CI-CD-SETUP.md), [architecture](docs/CI-CD-ARCHITECTURE.md), and [results](docs/CI-CD-RESULTS.md). No server deployment or live GitHub Actions run is claimed by the local implementation checkpoint.

## Current implementation notes

Level 5 navigation uses the authored chamber/corridor topology to build one shared AStar2D graph. Minions use direct movement when an anatomical segment is clear and follow cached waypoints when the route is obstructed. The standalone pathfinding regression measures graph build time, checks all 272 ordered chamber routes, and checks an arbitrary-position route. See the current measurements and limitations in `docs/CI-CD-RESULTS.md`.
