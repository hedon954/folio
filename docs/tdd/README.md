# Technical design index

Track implementation boundaries, states, failure paths, regression tests, and runtime verification by feature. Give each new design a status, version, and links to the requirements or architecture decisions it covers. [Lifecycle rules](../README.md)

| Version | TDD | Scope |
| --- | --- | --- |
| 0.0.4 | [liquid-glass-shell.md](liquid-glass-shell.md) | Liquid Glass shell, native top toolbar drawing dock, full-height canvas, workspace switching, and unified context menus for [PRD 003](../prd/003-liquid-glass-canvas-shell.md). |
| 0.0.5 | [update-delivery.md](update-delivery.md) | Markdown release notes, proxy-then-direct update downloads, and detached quit-and-relaunch swap for [the PRD baseline](../prd/baseline.md). |
| 0.0.3 | [v0.0.3-2026-12-03.md](v0.0.3-2026-12-03.md) | Canvas scene restore, load-failure recovery, and one session per saved file for [the PRD baseline](../prd/baseline.md). |
| 0.0.2 | [v0.0.2-2026-12-02.md](v0.0.2-2026-12-02.md) | Workspace shell, remembered font, and file references for [the v0.0.2 PRD](../prd/v0.0.2-2026-12-02.md). |
| 0.0.1 | [v0.0.1-2026-12-01.md](v0.0.1-2026-12-01.md) | Native shell, loopback canvas, file-truth sync, and blog export for [the PRD baseline](../prd/baseline.md). |

## Writing a technical design document

Name the file `topic.md`. Include `Status` and `Version` in its header. Use `Requirements` to link PRDs and `Based on` for applicable ADRs. Cover the following in the body.

- **Implementation boundaries.** Identify the modules that read and write data, the state transitions, and the interfaces that must remain compatible.
- **Failure and recovery.** Describe what users see on failure and the state of the data after a retry, interruption, or migration.
- **Verification.** Identify the tests that protect each critical boundary, the behavior to observe in the running app, and the criteria for passing.
