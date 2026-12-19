# Changelog

## [Unreleased]

## [0.0.8] - 2026-12-19

- Collapse the style panel from the button at its top-right corner. The panel leaves the canvas, and a button on the left edge brings it back. The choice stays for the next launch and applies to every open canvas window.
- Compatibility and distribution: requires macOS 15.0 or later (Universal 2 binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files and workspaces open unchanged. The style panel starts expanded unless this Mac already stored a collapsed choice. Collapsing does not change the drawing or trigger a save.
- Privacy: Folio does not call the network for drawing. The collapsed choice stays in local preferences and is not written into the `.excalidraw` file.
- Known limitations: Gatekeeper warns because the build is ad hoc signed and not notarized. The collapse control appears only while a shape is selected. The library panel on the right is not collapsible. There is no menu command or keyboard shortcut for this choice.

## [0.0.7] - 2026-12-18

- Drag an Excalidraw file onto a sidebar folder, or drag a folder onto another folder. The item moves on disk, open drawings follow the new path, and a name collision leaves both items in place and shows an error.
- Drag a nested file or folder onto empty sidebar space to place it in the only workspace root. With more than one root, drop it on that root's group.
- While dragging, Folio lifts the file card or the sidebar row from the pointer, highlights a valid folder with the system drop target, opens a collapsed folder when the pointer rests on it, and slides the item back when the drop is cancelled or not allowed.
- Replace a local Folio that does not finish quitting: the installer asks it to quit, then force-quits it so a copy stuck in an in-app update can be replaced. Drawings already saved on disk stay where they are.
- Finish an in-app update when AppKit does not complete quitting: exit two seconds after the quit starts, instead of waiting inside that quit forever.
- Compatibility and distribution: requires macOS 15.0 or later (Universal 2 binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files and workspaces open unchanged. A drag moves the file or folder on disk. List order still follows modification time and is not stored as a custom order.
- Privacy: Folio does not call the network for drawing. A move only changes local paths.
- Known limitations: Gatekeeper warns because the build is ad hoc signed and not notarized. A drag moves one item, and the workspace root itself cannot be dragged. Dropping onto the file list does not reorder it. A move is refused while an affected open drawing has an unresolved disk conflict.

## [0.0.6] - 2026-12-09

- List Excalidraw files in the current folder with the most recently modified file first. Files changed at the same time stay in name order, and a file with no modification date stays after the dated files.
- Place the insertion point in a new Excalidraw file or folder name immediately, with the file stem selected and `.excalidraw` left outside the selection. Return or a click outside the name keeps the typed name, including a click on another file or folder. Escape keeps the name created on disk.
- Show a folder rename as an inline text field that keeps its folder icon and file count.
- Compatibility and distribution: requires macOS 15.0 or later (Universal 2 binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files and workspaces open unchanged. List order is taken from each file's modification time and is not stored separately.
- Privacy: Folio does not call the network for drawing. A rename that has not been committed stays in memory only.
- Known limitations: Gatekeeper warns because the build is ad hoc signed and not notarized. Sidebar folders and search results stay in name order.

## [0.0.5] - 2026-12-04

- Fix in-app updates stalling on "Quitting the app to install the update…" after downloading a release DMG: flush open canvases before launching a process-group-detached relaunch helper (`~/Library/Logs/Folio/update.log`), order out attached sheets before terminating with a 2-second safe exit fallback, prevent quit deadlocks when the main window has not appeared, wait cleanly for Launch Services (`sleep 0.4` + TERM/KILL escalation), clear `com.apple.quarantine`, and clean up stale update staging folders on launch.
- Compatibility and distribution: requires macOS 15.0 or later (Universal 2 binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files and workspaces open unchanged; users installing from v0.0.3/v0.0.4 can install v0.0.5 directly or from the GitHub Releases page, and subsequent updates from v0.0.5 onward use the detached swap helper.
- Privacy: Folio does not call the network for drawing; update swap diagnostics are stored locally in `~/Library/Logs/Folio/update.log`.
- Known limitations: Gatekeeper warns because the build is ad hoc signed and not notarized; updates initiated while a drawing has an unresolved disk conflict cancel safely so unsaved edits are preserved.

## [0.0.4] - 2026-12-04

- Redesign the main and standalone canvas windows for macOS 26 Liquid Glass: the Excalidraw canvas runs edge-to-edge beneath a single unified glass toolbar that integrates Excalidraw's drawing tools (with `1`–`0` shortcut badges and synchronized keyboard state), working Library inspector toggle, auto-collapsing compact search button, export, and more actions.
- Restyle Excalidraw's floating panels, context menu, and bottom zoom/undo/help controls with frosted glass and the macOS system accent color, and align the bottom row (sidebar Settings button, file count, zoom/undo pills, centered adaptive path/save status glass capsule, and help circle) onto a single baseline.
- Unify sidebar and file-list blank-area context menus with grouped actions, SF Symbols, and keyboard shortcuts, remove the redundant top-sidebar add-folder toolbar button, and add Switch Workspace to switch workspace roots safely after flushing open canvases.
- Reopening Folio restores nested expanded folders and scrolls the last selected folder into view alongside the last open drawing.
- Require macOS 15.0 or later, matching the macOS app template, and render update release notes with Textual (headings, lists, quotes, links, and code).
- Download updates through the configured HTTP or SOCKS proxy before falling back to a direct connection.
- Compatibility and distribution: requires macOS 15.0 or later (Universal 2 binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files and workspaces open unchanged; users on macOS 14 remain on v0.0.3.
- Privacy: Folio does not call the network for drawing; only manual or automatic update checks and downloads contact GitHub Releases.
- Known limitations: Gatekeeper warns because the build is ad hoc signed and not notarized; Reduce Transparency replaces custom Liquid Glass surfaces with high-contrast opaque surfaces.

## [0.0.3] - 2026-12-03

- Open a drawing immediately. The canvas no longer stays on “Loading drawing…” after the file has loaded.
- Edit drawings created by Folio or by other Excalidraw tools. Selecting, drawing, and keyboard shortcuts no longer turn the canvas into a blank screen.
- When the drawing engine fails, Folio shows the error and a Reload button instead of a silent white canvas.
- Saving a drawing keeps the same open canvas, and quitting still reopens the last file next time.
- Compatibility and distribution: requires macOS 14.0 or later (Universal binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).
- Migration: existing `.excalidraw` files open unchanged. The next real edit writes a normalized scene. Zooming and selecting still do not save the file.
- Privacy: Folio still does not use the network for drawing. Offline blocking rules now install, so the canvas continues to load only from the local app bundle.
- Known limitations: Gatekeeper warns because the build is not notarized. A canvas that fails to render is recovered with Reload; unsaved edits in that failed view are not kept.

## [0.0.2] - 2026-12-03

- Fill the rounded app icon tile cleanly in Finder, the Dock, and app windows with no border gap.
- Start the folder list inside workspace roots so the root itself does not add a level of indentation, and keep folder context menus focused on file and folder actions.
- Refine the native three-column layout: place Settings at the lower right of the folder column, keep Add Folder beside the sidebar collapse button, move the file count to the bottom of the file list, draw a full-height vertical divider separating the file list as an independent column, support collapsing the file list for full-width drawing, and size the initial column widths to the longest visible folder and file names so the canvas gets maximum space.
- Create folders from the folder column's empty area and Excalidraw files from the file column's empty area.
- Reopen the last selected folder and main-window Excalidraw file on launch.
- Use consistent Excalidraw wording across the interface and keep the shell and embedded Excalidraw canvas synchronized with the system language in English, Simplified Chinese, and Traditional Chinese, including canvas menus and labels left untranslated upstream.
- Show the open file's path above the bottom edge (with the home directory abbreviated as `~`) and its live save state at the lower right.
- Keep long folder, file, tab, and reference names on one line with full-text hover tooltips.
- Remember the last chosen text font family for new text elements.
- Link Excalidraw files to one another via `folioReferences`, expand file rows to inspect outgoing and incoming references, and automatically update clean relative links on rename or move.
- Compatibility and distribution: requires macOS 14.0 or later (Universal binary for Apple Silicon and Intel), remains fully offline for drawing, fonts, export, and thumbnails, and is ad hoc signed (not notarized).

## [0.0.1] - 2026-12-02

- Open one or more local folders and edit `.excalidraw` files offline. The file on disk is the only copy of the drawing.
- Browse folders, search file names and canvas text, and open a drawing in the current view, a new tab, or a separate window.
- Create, rename, move, and trash canvases and folders. Folio refuses to overwrite an existing path.
- Drawings save automatically after real edits. Zooming and selecting do not write the file. Closing or quitting waits until the save finishes.
- If a drawing changes outside Folio while it has unsaved edits, Folio asks whether to save a copy, load the disk version, or keep the canvas.
- Export the selection or the whole canvas as SVG or PNG, copy either to the clipboard, and optionally embed the scene in SVG or PNG exports.
- Include Settings (`General` and `Updates`) with in-app update checking against GitHub Releases.
- Use the Folio notebook mark as the app icon. The plain backdrop around the mark is transparent.
- Folio does not call the network for drawing, fonts, export, or thumbnails. It is ad hoc signed and not notarized. Collaboration, cloud accounts, and other drawing formats are not included.
