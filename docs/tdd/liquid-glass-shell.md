# Folio — Liquid Glass shell and native toolbar bridge

- Status: Accepted
- Version: 0.0.4
- Requirements: [PRD 003 — Liquid Glass 工作区壳层与原生画布工具栏](../prd/003-liquid-glass-canvas-shell.md)
- Revises: [v0.0.2 workspace shell and references](v0.0.2-2026-12-02.md) (top toolbar drawing dock, full-height canvas, centered status pill, collapsible search, workspace root switching, unified context menus)
- Based on: none

## Implementation boundaries

The file-truth engine, atomic save, conflict handling, reference catalog, and scene recovery from earlier versions remain unchanged. This design restructures the window shell and the native-to-Excalidraw chrome bridge across six boundaries.

![Folio v0.0.4 Liquid Glass shell and offline canvas architecture](../assets/imgs/v0.0.4-architecture.png)

*Editable diagram source: [folio-liquid-glass-architecture.excalidraw](../assets/diagrams/folio-liquid-glass-architecture.excalidraw).*

![Folio v0.0.4 live Liquid Glass workspace shell](../assets/imgs/v0.0.4-workspace.png)

**Native top toolbar drawing dock (`App/UI/CanvasToolDock.swift`).** Both `MainSplitView` and `StandaloneCanvas` (`App/Application/FolioMain.swift`) host `CanvasToolDock` in `ToolbarItem(placement: .principal)` when a document is active. The dock renders a `36pt`-tall macOS 26 Liquid Glass capsule (`glassEffect(.regular, in: .capsule)` with a system material fallback on macOS 15) containing `34×32` tool tiles with `13pt` `.light` glyphs matching Excalidraw's visual density: tool lock (`Q`), hand, selection (`1`), rectangle (`2`), diamond (`3`), ellipse (`4`), arrow (`5`), line (`6`), freedraw (`7`), text (`8`, serif `A`), image (`9`), eraser (`0`), and a More Tools menu whose template `NSImage` (`ExcalidrawShapesIcon`) draws Excalidraw's triangle/circle/square glyph and opens Frame, Laser Pointer, Toggle Grid, Find on Canvas, and Clear Canvas.

**Tool state and native file-picker bridge (`App/Engines/Excalidraw/ExcalidrawRuntime.swift`, `App/Session/DocumentSession.swift`).** `DocumentSession` exposes `@Published` `activeTool`, `toolLocked`, and `libraryOpen` along with `selectTool`, `toggleToolLock`, `toggleLibrary`, `setAppearance`, and `setTopInset`. `ExcalidrawRuntime` decodes inbound `CanvasInbound.toolState(tool:locked:libraryOpen:)` messages from the web bundle so keyboard shortcuts pressed inside the canvas update the native dock immediately, and implements `WKUIDelegate.webView(_:runOpenPanelWith:initiatedByFrame:completionHandler:)` with an `NSOpenPanel` so selecting Excalidraw's Image tool inserts local image files natively.

**Web chrome integration and Liquid Glass styling (`Web/src/main.tsx`, `Web/src/liquid-glass.css`).** The web layer hides Excalidraw's redundant top shapes dock (`.shapes-section`), top-right actions (`.layer-ui__wrapper__top-right`), and top-left hamburger trigger while keeping the left Properties Inspector (`.selected-shape-actions`) and floating Library Inspector (`.sidebar`). `toggleLibrary` calls Excalidraw v0.18's `toggleSidebar({ name: "default", tab: "library" })`. `liquid-glass.css` maps the current macOS accent color onto Excalidraw's primary CSS variables (including range slider tracks), sizes bottom controls to `36px` at `bottom: 16px`, applies a `prefers-reduced-transparency` opaque fallback, and registers a `window.blur` listener that dismisses any open DOM `.context-menu` so canvas and native menus never coexist.

**Full-height edge-to-edge canvas and bottom baseline (`App/UI/SplitViewBridge.swift`, `App/UI/CanvasDetailPane.swift`).** `SplitViewBridge` sets `detailItem.allowsFullHeightLayout = true` and `detailItem.titlebarSeparatorStyle = .none` so the canvas extends cleanly under the transparent titlebar. `CanvasDetailPane` hosts the full-height `WebViewContainer`, pushes live macOS appearance and accent updates, floats update/conflict/load-error notices below the toolbar, and renders a single bottom-centered `CanvasStatusPill` (`36pt` tall, `16pt` bottom inset) using `ViewThatFits` to adapt path and save-phase display without overlapping Excalidraw's bottom-left zoom controls or bottom-right help button. `SidebarPane` (`SidebarFooterBar`) aligns the `15pt` Settings gear (`padding(.bottom, 8)` accounting for Tahoe's floating sidebar inset) and `WorkspacePanes` aligns the file-count footer on the same horizontal axis.

**Collapsible toolbar search and glass controls (`App/UI/MainSplitView.swift`, `App/UI/CanvasChrome.swift`).** Search defaults to a compact toolbar magnifying-glass button and expands `WorkspaceSearchField` on click or `⌘F`. `WorkspaceSearchField` handles `controlTextDidEndEditing` and installs a local `NSEvent` mouse-down monitor (cleaned up in `dismantleNSView`) that collapses the field back to a button when the user clicks outside while the query is empty. `CanvasChrome.swift` centralizes `.glassButton()` and `.prominentGlassButton()` helpers used by `ExportSheet`, `SettingsView`, and `AppUpdateSheet` alongside grouped SwiftUI forms.

**Workspace root switching and unified context menus (`App/Core/Workspace/WorkspaceStore.swift`, `App/Application/AppEnvironment.swift`, `App/UI/SidebarPane.swift`, `App/UI/WorkspacePanes.swift`).** `WorkspaceStore.switchRoot(to:)` replaces the persisted root list with a single chosen folder. `AppEnvironment.switchWorkspace()` flushes and closes open main-window tabs before invoking `switchRoot(to:)` so no dirty edits are lost. The sidebar removes its top Add Folder toolbar button and groups New Folder, New Excalidraw, Add Folder, Switch Workspace, and Remove Folder in its blank-area context menu with SF Symbols and `.keyboardShortcut(...)` hints; `WorkspacePanes.blankAreaMenu` mirrors the same structure for the file browser.

## Failure and recovery

- **Dirty or conflicted workspace switch:** If flushing any open main-window tab fails or encounters an unresolved disk conflict, `AppEnvironment.switchWorkspace()` aborts before calling `WorkspaceStore.switchRoot(to:)`, leaving the existing workspace roots and open documents intact.
- **Image picker cancellation:** Canceling `NSOpenPanel` in `runOpenPanelWith` invokes `completionHandler(nil)` so Excalidraw returns to selection without mutating the scene or triggering a save.
- **Web process reload or bridge reset:** When a canvas reloads, `DocumentSession` re-applies appearance, accent color, language, and top inset on `ready`, and resets dock state from the first `toolState` event.
- **Older macOS and accessibility fallbacks:** Systems without `#available(macOS 26.0, *)` fall back to standard system materials and bordered buttons; enabling Reduce Transparency switches floating glass notices, status pill, and web floating surfaces to opaque backgrounds.

## Verification

- `make verify` runs SwiftFormat, SwiftLint strict mode, the Vite web bundle build, and the full XCTest suite (`30 tests, 0 failures` on Apple Silicon `arm64`).
- `make release RELEASE_TAG=v0.0.4` builds and validates the Universal 2 (`x86_64 arm64`) disk image (`build/release/Folio-0.0.4.dmg`).
- Runtime checks in the running app:
  1. Open a drawing in the main window and in a standalone window; confirm `CanvasToolDock` is centered in the top toolbar, `1`–`9`/`0`/`Q` sync both ways, More Tools displays `ExcalidrawShapesIcon`, and Image (`9`) opens `NSOpenPanel`.
  2. Toggle Library from the top-right toolbar and select a shape; confirm the floating Library Inspector and left Properties Inspector both open cleanly without clipping under the toolbar.
  3. Inspect the bottom baseline across all three columns (Settings gear, file count, Excalidraw zoom/undo, `CanvasStatusPill`, help button) and toggle Reduce Transparency and system Accent Color / Dark Mode.
  4. Expand search (`⌘F`), leave it empty, and click on the canvas to verify auto-collapse.
  5. Test blank-area right-click menus in the sidebar (including Switch Workspace), file list, and canvas; confirm clicking outside or blurring dismisses the canvas menu.
