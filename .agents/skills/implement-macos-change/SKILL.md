---
name: implement-macos-change
description: Implement a macOS feature, fix a reproducible bug, or adjust an XcodeGen project when the user asks to start coding.
---

Start from the affected PRD acceptance criterion, accepted TDD, or defect reproduction steps. Locate the existing implementation and its closest tests. Verify the change through normal app entry points, including behavior after restart when data is persisted.

Edit `project.yml` for project structure and `Config/App.xcconfig` for the product name, bundle ID, and version. Run `make generate` to refresh the Xcode project. Use `make run` to open this checkout's Debug build and `make upgrade` when asked to update the local installation. Run a regression test with `make test TEST_FILTER=SwiftAppTests/TestClass/testMethod`.

When a change affects behavior or design boundaries, update the TDD's state transitions, failure paths, and verification steps. Add user-visible changes to the Unreleased section of the changelog.
