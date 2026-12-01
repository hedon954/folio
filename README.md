# Folio

English · [Simplified Chinese](README.zh-CN.md)

After creating a repository with GitHub's **Use this template** button, run `make init` at its root. The wizard asks for the product name, bundle ID, optional public update repository, version, and build number. Press Return to accept a displayed default. At the preview, enter a field number to edit it or press Return to save. Run the wizard again to change the configuration.

On an Apple Silicon Mac, install full Xcode (Swift 6), Homebrew, and Python 3. After cloning a configured project, team members can run the following commands.

```sh
make setup
make run
make verify
```

CI and release builds use the `macos-26` arm64 runner by default. Set the repository's Actions variable `MACOS_CI_RUNNER` to override the runner for both workflows.

Once you have checked the app, run `make upgrade` to install it locally. The wizard updates `Config/App.xcconfig`, the titles of both READMEs, and the Codex environment name. The internal scheme is `SwiftApp`. Set the minimum OS version in `project.yml`.

Set `UPDATE_REPOSITORY` in `Config/App.xcconfig` to your product's public GitHub repository in `owner/repo` format. Leave it empty to show only the version and build number in Settings. When configured, users can check from the app menu or the Updates pane, read Markdown release notes, and select **Update Now** to download, verify, install, and relaunch. Publish one Universal 2 DMG per release. The app verifies it against the SHA-256 digest supplied by GitHub. Move the app from a disk image or read-only directory to a writable location before updating. Release builds check on launch at most once per 24 hours by default. Debug builds disable launch checks by default.

- `make upgrade` builds an arm64 Release app, quits the previous app at the destination, and installs the new build. Reopen it from the Dock. The default destination is `/Applications`. Override it with `make upgrade INSTALL_DIR="$HOME/Applications"`.
- `make run` opens the arm64 Debug build for this checkout. Run a specific test with `make test TEST_FILTER=SwiftAppTests/AppBundleTests`.
- `make release` verifies the project, creates `build/release/<app>-<version>.dmg`, and checks every Mach-O binary for both arm64 and x86_64. Pushing a matching `v*` version tag triggers the GitHub Release workflow. The template uses ad hoc signing by default. Apple notarization requires separate configuration.
- Run `make` to list all commands. The repository includes the automation scripts and engineering skills.

See the [project documentation](docs/README.md) for product requirements, architecture decisions, technical designs, and release notes.

## Working with Codex

Open the product repository in Codex to use its bundled skills. For example, ask `$define-requirements` to outline a first-time import workflow or `$design-feature` to design how an interrupted import should resume.

| Task | Skill |
| --- | --- |
| Define requirements and acceptance criteria | `define-requirements` |
| Compare architecture options and record a lasting decision | `record-decision` |
| Review a technical design before coding | `design-feature` |
| Implement a feature or fix a bug | `implement-macos-change` |
| Verify a change | `verify-macos-change` |
| Prepare or publish a macOS release | `release-macos-app` |

## Language

The macOS app follows the preferred language in System Settings. The setup wizard and Make help follow the same preference unless the terminal sets `LC_ALL` or `LC_MESSAGES`. Both support English and Chinese (Simplified and Traditional), with English as the fallback. Release notes display the Markdown supplied by the publisher.
