# CI/CD Architecture

```mermaid
flowchart LR
  Dev[Feature branch] --> PR[Pull request to main]
  PR --> CI[Hosted Ubuntu: Godot import and regression suite]
  CI --> Export[Hosted Ubuntu: Web export]
  Export --> Artifact[SHA-named Web artifact]
  Artifact --> Gate{CI run from main and successful?}
  Gate -->|No: pull request or failed CI| Review[Deployment does not run]
  Gate -->|Yes| Runner[Separate workflow on repository-scoped Linux runner]
  Runner --> Image[Build Docker image tagged with commit SHA]
  Image --> Compose[Docker Compose deploy]
  Compose --> Health{HTTP /health responds?}
  Health -->|Yes| Live[Record current SHA]
  Health -->|No| Restore[Restore previous local image]
```

## Responsibilities

| Component | Responsibility |
| --- | --- |
| `scripts/ci/install_godot_linux.sh` | Downloads the pinned Godot 4.7 Stable editor and matching export templates for Linux x86_64. |
| `scripts/ci/run_godot_tests.sh` | Executes the repository's headless GDScript regression scripts and records pass/fail counts. |
| GitHub Actions `test` job | Imports resources and runs the complete automated test script on a hosted runner. |
| GitHub Actions `build-web` job | Exports the configured Web preset and uploads a short-lived artifact tied to the source SHA. |
| GitHub Actions `workflow_run` deploy workflow | Runs from the trusted default branch only after successful CI from `main`, then downloads the artifact by run ID and SHA. |
| `deploy/Dockerfile` and `deploy/nginx.conf` | Package and serve the exported HTML, JavaScript, WebAssembly, and PCK files as static content. |
| `deploy/compose.yaml` | Runs the container read-only, without Linux capabilities, with restart and health-check settings. |
| `scripts/deploy/deploy.sh` | Builds a SHA-tagged image, deploys it, checks health, and attempts automatic restoration on failure. |
| `scripts/deploy/rollback.sh` | Restores an already available SHA-tagged image and rechecks health. |

Pull-request workflows execute only on GitHub-hosted runners and contain no reference to the self-hosted runner. The separate deployment workflow is triggered by successful CI completion from `main` and is loaded from the trusted default branch. The self-hosted runner is reserved for that workflow because Docker daemon access grants broad host control. A green headless suite verifies scripted assertions; it does not prove Android frame rate, live LAN connectivity, browser compatibility across devices, or instructor acceptance.
