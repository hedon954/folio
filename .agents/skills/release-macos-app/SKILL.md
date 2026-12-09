---
name: release-macos-app
description: Verify a macOS release locally, then commit, push, and publish the version tag.
---

Review what shipped since the last release tag. Move the corresponding user-visible changes from Unreleased into this version's changelog entry. Cover compatibility, privacy, migration, and known limitations where applicable. Set the marketing version and increment the build number in `Config/App.xcconfig`. Follow the [document lifecycle](../../../docs/README.md) to update indexes and review documents leaving the three-version window.

Preview the release notes with `make release-notes RELEASE_TAG=vX.Y.Z`. Run `make release RELEASE_TAG=vX.Y.Z` for the same version, then inspect the resulting DMG, signing identity, and Mach-O architectures. Report arm64 XCTest results and any testing on Intel hardware separately. Use `make upgrade` for local trials.

Invoking this skill is the request to publish. After that local verification succeeds, finish the release in the same run. Do not stop after the DMG and wait for another instruction.

Commit the release changes on the current branch. Push the branch, then create an annotated tag `vX.Y.Z` at that commit. The tag message names the version and build, summarizes what users can do, and points to the changelog section. Push the tag. The release workflow verifies the build again and uploads the DMG. Check the GitHub Release version, assets, and body. The app reads the same Markdown for its update window.

If `make release` fails, do not commit, push, or tag. The default build uses ad hoc signing. Configure Developer ID signing and notarization for public distribution through Gatekeeper.
