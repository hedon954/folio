# Changelog

## [Unreleased]

- Reopening Folio shows the last folder in its place in the sidebar. A folder inside another folder is expanded and scrolled into view, along with the last open drawing.
- Redesign the main and standalone canvas windows for macOS 26 Liquid Glass: the Excalidraw canvas runs edge-to-edge beneath a single unified glass toolbar that integrates the drawing tools, library toggle, compact search button, export, and more actions; Excalidraw's floating panels and bottom controls adopt frosted glass and the macOS system accent color; the file path and live save status float in an adaptive bottom-trailing glass capsule; sidebar folders use native icons and counts, the redundant top-sidebar add-folder button is removed, and the sidebar context menu adds Switch Workspace; file cards, sheets, and context menus adopt Tahoe polish and SF Symbols while honoring Reduce Transparency.
- Require macOS 15.0 or later, matching the macOS app template. Update release notes render with Textual, including headings, lists, quotes, links, and code.
- Download an update through the configured HTTP or SOCKS proxy, then try a direct connection if that download fails. A machine without a proxy still downloads directly.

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
