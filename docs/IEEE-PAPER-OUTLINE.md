# IEEE Paper Outline — Invasion Gameplay Optimization and CI/CD

## Working title

**Topology-Aware Minion Navigation and a Security-Separated CI/CD Pipeline for a Godot Multiplayer Game**

## Abstract (draft plan)

State the problem, intervention, evaluation method, and observed results. The local desktop measurement showed Level 5 navigation graph construction falling from 6,838 ms to 103 ms in single runs (98.5% lower), while 272 ordered chamber routes and one arbitrary-position route passed. Describe shared graph reuse, route caching, trajectory clearance checks, automated headless regression, Web export, and the separated deployment workflow. Explicitly state that gameplay timing is a single-machine headless result; no Android frame-rate, memory, live multiplayer, or production deployment result is claimed. Replace this outline with repeated measurements and device results before submission.

## Index terms

Game AI, pathfinding, Godot Engine, multiplayer games, continuous integration, continuous delivery, GitHub Actions, software supply-chain security.

## 1. Introduction

- Introduce the Invasion game context: many AI-controlled minions navigate a multi-chamber Level 5 airway map and a networked objective game must remain testable across changes.
- State two engineering problems: exhaustive pairwise graph construction cost and reproducible game build/test/deployment validation.
- Contributions: explicit corridor topology with clearance validation; shared route graph and cached minion waypoints; automated navigation/multiplayer regression; staged Web build and separately gated deployment.
- Research questions:
  - RQ1: How does topology-constrained edge construction affect graph-build time while preserving sampled route validity?
  - RQ2: Does shared graph construction and route reuse preserve minion traversal and multiplayer command behavior under automated tests?
  - RQ3: Can the CI pipeline build and test the game reproducibly while keeping untrusted pull requests away from the deployment runner?

## 2. Background and related work

- Briefly define graph search and topology-based pruning; cite foundational A* work and Godot navigation-performance guidance [1], [2].
- Summarize empirical CI impact and test automation evidence [3], [4], [5].
- Discuss workflow privilege and CI supply-chain risks motivating read-only permissions and a separate trusted deployment stage [6], [7].
- Discuss test prioritization only as future optimization: the current project uses a small complete regression suite, so it does not evaluate prioritization [8].

## 3. System and methods

### 3.1 Game navigation system

- Describe the 17 authored chambers, 16 corridor links, 49 graph nodes, clearance and segment checks, shared per-level graph lifetime, and minion route-cache invalidation policy.
- Explain direct movement on clear segments, cached waypoint following when blocked, out-of-bounds recovery limits, and Level 5 trajectory validation.
- Provide pseudocode and a figure of the chamber/link topology. Use an actual game screenshot or project-generated diagram; do not substitute illustrative art for runtime evidence.

### 3.2 CI/CD system

- Describe Godot 4.7 installation and checksum verification, import/headless regression, Web export and artifact retention.
- Describe deployment as a separate `workflow_run` stage from successful default-branch CI, with exact workflow-run artifact selection, a self-hosted runner, SHA-tagged container, health check, and rollback.
- Discuss the threat model: pull-request code is untrusted; deploy secrets and host access are unavailable to PR jobs. Document residual risks from third-party actions, runner hygiene, and image/runtime updates.

### 3.3 Evaluation protocol

- **Navigation:** compare old all-pairs graph construction and topology-linked graph using the same machine, Godot binary, project state, and warm/cold import conditions; report repetitions, median, spread, graph nodes/edges, route calls, and invalid-path count.
- **Gameplay:** test chamber crossing, wall/corridor constraints, formations, FOLLOW/DEFEND/CAPTURE, host-cell transitions, and multiplayer objective behavior. Report actual simulated minion counts and failure criteria.
- **CI/CD:** on a repository-owned test branch, record job durations, pass/fail, artifact size/hash, deployment health response, and rollback duration. Do not infer these from local validation.
- **Mobile:** on named Android devices, record model, OS, renderer, build type, frame-time percentiles/FPS, memory, thermal state, touch behavior, and multiplayer network conditions.

## 4. Results (verified local results only)

- Graph build: one observed baseline 6,838 ms; one optimized run 103 ms (98.5% lower). Treat as preliminary, non-repeated timing.
- Graph: 49 nodes; 272 ordered chamber routes plus an arbitrary-position route passed.
- Route calls: 2,048,619 µs aggregate and 7,531 µs average for the recorded test run; route batch including geometric assertions took 8,559 ms.
- Automated tests: latest full Windows and Linux local suites passed 19/19 processes. Live GitHub Actions `Sertin` run 47777528400 passed regression, Godot Web export, exported-file checks, and artifact upload for commit `dd3f2144f570278aaa4e451d328e630ef4b26832` (artifact 15,074,964 bytes). The first hosted run exposed a missing clean-runner export directory; the subsequent run verified its fix.
- Web export succeeded locally on Windows. Godot Linux installer checksum and selective Web templates succeeded; the full Linux suite attempt is inconclusive. Compose configuration and Dockerfile build check passed.
- Clearly identify unmeasured claims: main-branch protection, self-hosted runner security/deployment, lab deployment/rollback, Android performance, live networked sessions, and lifecycle cleanup. CI success on `Sertin` does not establish these results.

## 5. Discussion

- Interpret the reduction as a result of pruning candidate connections by authored topology, not a universal Godot or pathfinding speedup.
- Explain correctness coverage and limits: sampled analytical clearance is not proof of continuous physical behavior in all scenes; a route assertion is not a real-device gameplay test.
- Analyze CI security boundary, action pinning/update policy, self-hosted runner isolation, artifact provenance, and why local Compose validation does not prove deployment.
- Discuss lifecycle cleanup warnings and platform-specific renderer/performance as open concerns.

## 6. Threats to validity

- Single timing samples and possible cache/import/system-load effects.
- Test fixtures and route samples may not represent all gameplay states or network interleavings.
- Windows and local Docker configuration do not establish Linux GitHub runner or production host behavior.
- No Android hardware measurements; conclusions cannot be generalized to mobile.
- Workflow dependencies and container base image require ongoing security updates; pinning improves reproducibility but does not eliminate risk.

## 7. Conclusion and future work

- Summarize the measured local graph-build change and working automated suite without overgeneralizing.
- Prioritize repeated profiling, real device tests, lifecycle warning diagnosis, live multiplayer sessions, and an authorized CI/deployment rehearsal.

## Planned figures and tables

1. Airway chamber graph and corridor links.
2. Before/after graph construction and route request timing (after repeated controlled runs).
3. CI-to-deployment sequence diagram with trust boundary.
4. Regression matrix by test, gameplay state, and platform.
5. Android performance table by device and build configuration.

## References (candidate bibliography; verify final IEEE formatting and access dates)

[1] P. E. Hart, N. J. Nilsson, and B. Raphael, “A Formal Basis for the Heuristic Determination of Minimum Cost Paths,” *IEEE Transactions on Systems Science and Cybernetics*, vol. 4, no. 2, pp. 100–107, 1968. [DOI](https://doi.org/10.1109/TSSC.1968.300136).

[2] Godot Engine contributors, “Optimizing Navigation Performance,” Godot Engine Documentation. [Documentation](https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_optimizing_performance.html).

[3] E. Soares et al., “The Effects of Continuous Integration on Software Development: A Systematic Literature Review,” *Empirical Software Engineering*, vol. 27, art. 78, 2022. [DOI](https://doi.org/10.1007/s10664-021-10114-1).

[4] J. H. Bernardo, D. A. da Costa, U. Kulesza, and C. Treude, “The Impact of a Continuous Integration Service on the Delivery Time of Merged Pull Requests,” *Empirical Software Engineering*, vol. 28, art. 97, 2023. [DOI](https://doi.org/10.1007/s10664-023-10327-6).

[5] J. H. Bernardo, D. A. da Costa, S. Q. de Medeiros, and U. Kulesza, “How do Machine Learning Projects use Continuous Integration Practices? An Empirical Study on GitHub Actions,” in *Proc. 21st International Conference on Mining Software Repositories (MSR)*, 2024, pp. 665–676. [DOI](https://doi.org/10.1145/3643991.3644915).

[6] I. Koishybayev et al., “Characterizing the Security of GitHub CI Workflows,” in *Proc. 31st USENIX Security Symposium*, 2022, pp. 2747–2763. [Paper](https://www.usenix.org/conference/usenixsecurity22/presentation/koishybayev).

[7] J. Zahan et al., “Ambush From All Sides: Understanding Security Threats in Open-Source Software CI/CD Pipelines,” *IEEE Transactions on Dependable and Secure Computing*, 2024. [IEEE Computer Society publication](https://www.computer.org/csdl/journal/tq/2024/01/10061526/1Lk419Rz7zi).

[8] R. Cheng, S. Wang, R. Jabbarvand, and D. Marinov, “Revisiting Test-Case Prioritization on Long-Running Test Suites,” in *Proc. 33rd ACM SIGSOFT International Symposium on Software Testing and Analysis (ISSTA)*, 2024, pp. 615–627. [DOI](https://doi.org/10.1145/3650212.3680307).

[9] “Analyzing the Impact of CI Sub-practices on Continuous Code Quality in Open-Source Projects: An Empirical Study,” in *Proc. Brazilian Symposium on Software Engineering (SBES)*, 2023. [DOI](https://doi.org/10.1145/3613372.3613403).

[10] “The Effects of Continuous Integration on Software Development: A Systematic Literature Review,” arXiv:2103.05451, 2021. [arXiv](https://arxiv.org/abs/2103.05451).

[11] GitHub, “Secure use reference,” GitHub Actions Documentation. [Documentation](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions).

[12] Godot Engine contributors, “Exporting projects,” Godot Engine Documentation. [Documentation](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_projects.html).

References [3]–[10] are dated 2021–2024 and satisfy the planned recent-literature threshold, subject to confirming the instructor's exact interpretation of “last five years” at submission time. References [2], [11], and [12] are technical documentation rather than peer-reviewed research and should support implementation details, not replace scholarly related work.
