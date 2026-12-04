# Folio

English · [Simplified Chinese](README.zh-CN.md)

Folio is a native macOS app for browsing and editing local [Excalidraw](https://excalidraw.com) files offline. Add one or more folders, then open, search, and organize the `.excalidraw` files inside them. The file on disk is the only copy of the drawing.

Folio runs on macOS 15 or later. Drawing, fonts, export, and thumbnails do not use the network.

![Folio Liquid Glass workspace with native top toolbar drawing dock and full-height canvas](docs/assets/imgs/v0.0.4-workspace.png)

## What you can do

- Browse folders in a native three-column Liquid Glass window (with system material fallback on macOS 15), search file names and canvas text, switch or manage workspace folders from the sidebar context menu, and open a drawing in the current view, a new tab, or a separate window.
- Create, rename, move, and trash canvases and folders, or link related `.excalidraw` files with bidirectional references. Folio refuses to overwrite an existing path.
- Edit on a full-height edge-to-edge canvas with a native top toolbar drawing dock (`1`–`9`, `0`, `Q` shortcuts), synchronized macOS appearance and accent color, floating Library inspector, and automatic saving. Zooming and selecting do not write the file. Closing or quitting waits until the save finishes.
- If a drawing changes outside Folio while it has unsaved edits, Folio asks whether to save a copy, load the disk version, or keep the canvas.
- Export the selection or the whole canvas as SVG or PNG, copy either to the clipboard, and optionally embed the scene.
- Check for updates from **Settings** or **Check for Updates…**. Updates render formatted Markdown release notes and install a verified Universal 2 disk image from GitHub Releases.

Collaboration, cloud accounts, and other drawing formats are not included. Release builds are ad hoc signed and not notarized.

## Develop

On an Apple Silicon Mac, install full Xcode (Swift 6), Homebrew, and Python 3. Then:

```sh
make setup
make run
make verify
```

- `make run` opens the arm64 Debug build for this checkout. Run one test with `make test TEST_FILTER=FolioTests/AppBundleTests`.
- `make upgrade` builds an arm64 Release app, quits the previous app at the destination, and installs the new build. Reopen it from the Dock. The default destination is `/Applications`. Override it with `make upgrade INSTALL_DIR="$HOME/Applications"`.
- `make release` verifies the project, writes `build/release/Folio-<version>.dmg`, and checks that every Mach-O binary contains both arm64 and x86_64.
- `make` lists every command.

`Config/App.xcconfig` holds the product name, bundle ID, version, and `UPDATE_REPOSITORY`. The minimum system version is set in `project.yml`. CI uses the `macos-26` arm64 runner unless the `MACOS_CI_RUNNER` Actions variable overrides it.

To replace the app icon from a source image:

```sh
python3 scripts/make-app-icon.py ~/Downloads/folio-icon.jpeg Resources/Assets.xcassets/AppIcon.appiconset
```

The script removes the flat backdrop and writes the macOS icon sizes. Product requirements, technical design, and release notes start at the [project documentation](docs/README.md).

## Release

Pushing a `v*` tag that matches `MARKETING_VERSION` runs the GitHub Release workflow. The workflow builds the disk image again and publishes it with the changelog section for that version. Preview the text with `make release-notes RELEASE_TAG=vX.Y.Z`.

## Language

The app follows the preferred language in System Settings. Make help follows the same preference unless the terminal sets `LC_ALL` or `LC_MESSAGES`. Both support English and Chinese (Simplified and Traditional), with English as the fallback. Release notes display the Markdown supplied by the publisher.
