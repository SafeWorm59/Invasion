# Laboratory Screenshot Checklist

Capture genuine screenshots or logs for each item after performing the corresponding action. Keep timestamps, repository identity, and commit SHA visible where possible. Do not fabricate or edit screenshots to imply a run occurred.

- [ ] Development tool versions and successful Git authentication.
- [ ] Local Godot regression tests and local game execution.
- [x] Genuine Huawei PERF captures from Levels 1–5 (`android-level1-perf.png` through `android-level5-perf-on.png`); the readings are documented in `docs/CI-CD-RESULTS.md`.
- [ ] GitHub repository files, including workflow, Dockerfile, and Compose configuration.
- [ ] Successful pull-request CI test job and Web export (live `Sertin` push CI PASS: run [47777528400](https://github.com/SafeWorm59/Invasion/actions/runs/47777528400), SHA `dd3f2144f570278aaa4e451d328e630ef4b26832`; capture a genuine PR screenshot separately).
- [ ] Web artifact evidence: artifact `invasion-web-dd3f2144f570278aaa4e451d328e630ef4b26832`, ID `16040523393`, 15,074,964 bytes; capture the Actions artifact page.
- [ ] Ubuntu Docker verification and manual deployment health check.
- [ ] Registered repository-scoped runner, successful automated deployment, and matching deployed commit SHA.
- [ ] Successful visible game change demonstration.
- [ ] Failed-test protection demonstration showing deployment skipped and merge blocked.
- [ ] Rollback demonstration with source SHA, image SHA, deployment/rollback durations, and restored health.

Store evidence here with descriptive filenames. `docs/pipeline.png` is reserved for a selected, real pipeline screenshot.
