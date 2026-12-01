---
name: verify-macos-change
description: Verify a macOS change against requirements and regressions. Run relevant tests and check window behavior, installation, or upgrades as appropriate.
---

Use `make check` during development. Reproduce individual test failures with `TEST_FILTER`. Inspect the generated result bundle with `xcrun xcresulttool` when needed. Clear the test filter for the final `make verify` run.

Check the observable outcomes in the requirement. Exercise windows, menu commands, and keyboard shortcuts in the app built from this checkout. Distinguish automated results, observed interactions, and environments still to be tested. When changing install paths or naming, test an initial install and a second upgrade in a temporary `INSTALL_DIR`.

Use the [active indexes](../../../docs/README.md) to check the affected PRD acceptance criteria, runtime checks in the TDD, and accepted ADRs.
