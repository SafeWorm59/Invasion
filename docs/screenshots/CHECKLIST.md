# Laboratory Screenshot Checklist

Capture genuine screenshots or logs for each item after performing the corresponding action. Keep timestamps, repository identity, and commit SHA visible where possible. Do not fabricate or edit screenshots to imply a run occurred.

- [ ] Development tool versions and successful Git authentication.
- [ ] Local Godot regression tests and local game execution.
- [ ] GitHub repository files, including workflow, Dockerfile, and Compose configuration.
- [ ] Successful pull-request CI test job and Web export.
- [ ] Ubuntu Docker verification and manual deployment health check.
- [ ] Registered repository-scoped runner, successful automated deployment, and matching deployed commit SHA.
- [ ] Successful visible game change demonstration.
- [ ] Failed-test protection demonstration showing deployment skipped and merge blocked.
- [ ] Rollback demonstration with source SHA, image SHA, deployment/rollback durations, and restored health.

Store evidence here with descriptive filenames. `docs/pipeline.png` is reserved for a selected, real pipeline screenshot.
