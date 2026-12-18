import AppKit
import SwiftUI

/// Native macOS source-list NSOutlineView sidebar.
/// Provides real WindowServer drag-and-drop, native system drop rings for folders
/// and root drops, built-in spring-loading & auto-scrolling, and inline renaming.
struct SidebarOutlineView: NSViewRepresentable {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    let onOpenSettings: @MainActor () -> Void

    func makeCoordinator() -> SidebarOutlineCoordinator {
        SidebarOutlineCoordinator(
            environment: environment,
            workspace: workspace,
            onOpenSettings: onOpenSettings
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = SidebarNSOutlineView()
        outline.style = .sourceList
        outline.headerView = nil
        outline.floatsGroupRows = false
        outline.backgroundColor = .clear
        outline.allowsMultipleSelection = false
        outline.allowsEmptySelection = true
        outline.rowSizeStyle = .default
        outline.intercellSpacing = NSSize(width: 0, height: 2)
        outline.indentationPerLevel = 16
        outline.dataSource = context.coordinator
        outline.delegate = context.coordinator
        outline.menuProvider = { [weak coordinator = context.coordinator] row in
            coordinator?.menu(forRow: row)
        }
        outline.registerForDraggedTypes([WorkspaceDragPasteboard.itemType])
        outline.setDraggingSourceOperationMask(.move, forLocal: true)
        outline.setDraggingSourceOperationMask([], forLocal: false)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Folder"))
        column.isEditable = false
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        let scrollView = NSScrollView()
        scrollView.documentView = outline
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = true

        context.coordinator.outlineView = outline
        context.coordinator.sync()
        return scrollView
    }

    func updateNSView(_: NSScrollView, context: Context) {
        context.coordinator.environment = environment
        context.coordinator.workspace = workspace
        context.coordinator.onOpenSettings = onOpenSettings
        context.coordinator.sync()
    }
}

@MainActor
final class SidebarOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var environment: AppEnvironment
    var workspace: WorkspaceStore
    var onOpenSettings: @MainActor () -> Void
    weak var outlineView: SidebarNSOutlineView?

    private var itemsByPath: [String: SidebarItem] = [:]
    private var topLevelItems: [SidebarItem] = []
    private var structureSignature: [String] = []
    private var isSyncing = false
    private var lastScrolledSelectionPath: String?
    private var lastScrolledRenamePath: String?

    init(
        environment: AppEnvironment,
        workspace: WorkspaceStore,
        onOpenSettings: @escaping @MainActor () -> Void
    ) {
        self.environment = environment
        self.workspace = workspace
        self.onOpenSettings = onOpenSettings
    }

    func sync() {
        guard let outline = outlineView else { return }
        isSyncing = true
        defer { isSyncing = false }

        let nextSignature = buildTree()
        if nextSignature != structureSignature {
            structureSignature = nextSignature
            outline.reloadData()
        } else {
            refreshVisibleCells(in: outline)
        }
        syncExpansion(in: outline)
        syncSelection(in: outline)
        syncRename(in: outline)
        syncScroll(in: outline)
    }

    func menu(forRow row: Int) -> NSMenu? {
        if let outline = outlineView,
           row >= 0,
           let item = outline.item(atRow: row) as? SidebarItem,
           !item.isRootHeader
        {
            return SidebarOutlineMenus.folderMenu(for: item.url, environment: environment, workspace: workspace)
        }
        return SidebarOutlineMenus.blankMenu(
            environment: environment,
            workspace: workspace,
            onOpenSettings: onOpenSettings
        )
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? SidebarItem else { return topLevelItems.count }
        return node.children.count
    }

    func outlineView(_: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? SidebarItem else { return topLevelItems[index] }
        return node.children[index]
    }

    func outlineView(_: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? SidebarItem else { return false }
        return !node.children.isEmpty
    }

    func outlineView(_: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
        guard let node = item as? SidebarItem,
              !node.isRootHeader,
              !environment.isRenaming(node.url)
        else { return nil }
        return WorkspaceDragPasteboard.writer(for: node.url)
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        validateDrop info: any NSDraggingInfo,
        proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        guard let draggedURL = WorkspaceDragPasteboard.url(from: info.draggingPasteboard),
              let resolved = resolveDropTarget(in: outlineView, info: info, proposedItem: item)
        else { return [] }

        let verdict = WorkspaceMove.verdict(
            item: draggedURL,
            into: resolved.folderURL,
            isProtectedRoot: workspace.isRoot(draggedURL),
            occupied: PathStatus.occupied
        )
        switch verdict {
        case .move, .alreadyExists:
            if index != NSOutlineViewDropOnItemIndex || (resolved.retargetItem !== (item as AnyObject?)) {
                outlineView.setDropItem(resolved.retargetItem, dropChildIndex: NSOutlineViewDropOnItemIndex)
            }
            return .move
        case .unchanged, .descendant, .protectedRoot:
            return []
        }
    }

    func outlineView(
        _: NSOutlineView,
        acceptDrop info: any NSDraggingInfo,
        item: Any?,
        childIndex _: Int
    ) -> Bool {
        guard let draggedURL = WorkspaceDragPasteboard.url(from: info.draggingPasteboard),
              let targetURL = dropFolderURL(for: item)
        else { return false }
        switch WorkspaceMove.verdict(
            item: draggedURL,
            into: targetURL,
            isProtectedRoot: workspace.isRoot(draggedURL),
            occupied: PathStatus.occupied
        ) {
        case .move:
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    _ = try await workspace.move(draggedURL, into: targetURL)
                } catch {
                    environment.alertMessage = error.localizedDescription
                }
            }
            return true
        case let .alreadyExists(path):
            environment.alertMessage = FolioError.alreadyExists(path).localizedDescription
            return false
        case .descendant:
            environment.alertMessage = FolioError.moveIntoDescendant.localizedDescription
            return false
        case .protectedRoot:
            environment.alertMessage = FolioError.rootIsProtected.localizedDescription
            return false
        case .unchanged:
            return false
        }
    }

    // MARK: - NSOutlineViewDelegate

    func outlineView(_: NSOutlineView, isGroupItem item: Any) -> Bool {
        (item as? SidebarItem)?.isRootHeader ?? false
    }

    func outlineView(_: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        guard let node = item as? SidebarItem, !node.isRootHeader else { return false }
        return !environment.isRenaming(node.url)
    }

    func outlineView(_: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool {
        guard let node = item as? SidebarItem else { return false }
        return !node.isRootHeader && !node.children.isEmpty
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor _: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? SidebarItem else { return nil }
        if node.isRootHeader {
            let cell = (outlineView.makeView(withIdentifier: GroupHeaderCellView.identifier, owner: nil)
                as? GroupHeaderCellView) ?? GroupHeaderCellView()
            cell.identifier = GroupHeaderCellView.identifier
            cell.configure(title: node.name)
            return cell
        }
        let cell = (outlineView.makeView(withIdentifier: FolderOutlineCellView.identifier, owner: nil)
            as? FolderOutlineCellView) ?? FolderOutlineCellView()
        cell.identifier = FolderOutlineCellView.identifier
        let isRenaming = environment.isRenaming(node.url)
        cell.configure(name: node.name, fileCount: node.fileCount, isRenaming: isRenaming)
        if isRenaming {
            configureRename(on: cell)
        }
        return cell
    }

    func outlineViewSelectionDidChange(_: Notification) {
        guard !isSyncing, let outline = outlineView else { return }
        let row = outline.selectedRow
        guard row >= 0, let item = outline.item(atRow: row) as? SidebarItem, !item.isRootHeader else { return }
        if workspace.selectedFolder?.path != item.url.path {
            lastScrolledSelectionPath = item.canonicalPath
            workspace.selectedFolder = item.url
        }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !isSyncing,
              let item = notification.userInfo?["NSObject"] as? SidebarItem,
              !item.isRootHeader
        else { return }
        workspace.setFolderExpanded(item.url, true)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !isSyncing,
              let item = notification.userInfo?["NSObject"] as? SidebarItem,
              !item.isRootHeader
        else { return }
        workspace.setFolderExpanded(item.url, false)
    }
}

private extension SidebarOutlineCoordinator {
    func resolveDropTarget(
        in outlineView: NSOutlineView,
        info: any NSDraggingInfo,
        proposedItem: Any?
    ) -> (folderURL: URL, retargetItem: SidebarItem?)? {
        let point = outlineView.convert(info.draggingLocation, from: nil)
        let hoveredRow = outlineView.row(at: point)
        if hoveredRow >= 0, let hoveredItem = outlineView.item(atRow: hoveredRow) as? SidebarItem {
            return (hoveredItem.url, hoveredItem)
        }
        if let item = proposedItem as? SidebarItem {
            return (item.url, item)
        }
        if workspace.roots.count == 1, let root = workspace.roots.first {
            return (root.url, nil)
        }
        return nil
    }

    func dropFolderURL(for item: Any?) -> URL? {
        if let node = item as? SidebarItem {
            return node.url
        }
        if workspace.roots.count == 1 {
            return workspace.roots.first?.url
        }
        return nil
    }

    func buildTree() -> [String] {
        var nextCache: [String: SidebarItem] = [:]
        var sig: [String] = []

        func convert(_ node: FolderNode, isRootHeader: Bool) -> SidebarItem {
            let canonical = URL(fileURLWithPath: FolderReveal.canonical(node.url).path, isDirectory: true)
            let item = itemsByPath[canonical.path] ?? SidebarItem(
                url: canonical,
                name: node.name,
                isRootHeader: isRootHeader
            )
            item.url = canonical
            item.name = node.name
            item.fileCount = isRootHeader ? 0 : workspace.canvases(in: canonical).count
            sig.append("\(isRootHeader ? "R" : "F"):\(canonical.path):\(node.name)")
            item.children = node.children.map { convert($0, isRootHeader: false) }
            nextCache[canonical.path] = item
            return item
        }

        if workspace.roots.count > 1 {
            topLevelItems = workspace.roots.map { convert($0, isRootHeader: true) }
        } else if let root = workspace.roots.first {
            topLevelItems = root.children.map { convert($0, isRootHeader: false) }
        } else {
            topLevelItems = []
        }
        itemsByPath = nextCache
        return sig
    }

    func refreshVisibleCells(in outline: NSOutlineView) {
        let range = outline.rows(in: outline.visibleRect)
        guard range.location >= 0, range.length > 0 else { return }
        for row in range.location ..< (range.location + range.length) {
            guard let item = outline.item(atRow: row) as? SidebarItem,
                  !item.isRootHeader,
                  let cell = outline.view(atColumn: 0, row: row, makeIfNecessary: false) as? FolderOutlineCellView
            else { continue }
            cell.updateFileCount(item.fileCount)
        }
    }

    func syncExpansion(in outline: NSOutlineView) {
        func walk(_ items: [SidebarItem]) {
            for item in items {
                if item.isRootHeader {
                    if !outline.isItemExpanded(item) {
                        outline.expandItem(item)
                    }
                } else if !item.children.isEmpty {
                    let shouldExpand = workspace.expandedFolders.contains(item.canonicalPath)
                    let isExpanded = outline.isItemExpanded(item)
                    if shouldExpand, !isExpanded {
                        outline.expandItem(item)
                    } else if !shouldExpand, isExpanded {
                        outline.collapseItem(item)
                    }
                }
                walk(item.children)
            }
        }
        walk(topLevelItems)
    }

    func syncSelection(in outline: NSOutlineView) {
        guard let selected = workspace.selectedFolder else {
            outline.deselectAll(nil)
            return
        }
        let selectedPath = FolderReveal.canonical(selected).path
        if environment.isRenaming(selected) {
            outline.deselectAll(nil)
            return
        }
        guard let item = itemsByPath[selectedPath] else {
            outline.deselectAll(nil)
            return
        }
        let row = outline.row(forItem: item)
        guard row >= 0 else { return }
        if outline.selectedRow != row {
            outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
    }

    func syncRename(in outline: NSOutlineView) {
        let renamingPath = environment.renaming.map { FolderReveal.canonical($0).path }
        for row in 0 ..< outline.numberOfRows {
            guard let item = outline.item(atRow: row) as? SidebarItem,
                  !item.isRootHeader,
                  let cell = outline.view(atColumn: 0, row: row, makeIfNecessary: false) as? FolderOutlineCellView
            else { continue }
            if item.canonicalPath == renamingPath {
                configureRename(on: cell)
            } else if cell.isEditingRename {
                cell.teardownRenameField()
            }
        }
    }

    func configureRename(on cell: FolderOutlineCellView) {
        cell.beginRename(
            text: environment.renameText,
            selectedRange: environment.renameRange,
            handlers: SidebarRenameHandlers(
                onTextChange: { [weak self] text in self?.environment.renameText = text },
                onSelectionChange: { [weak self] range in self?.environment.renameRange = range },
                onCommit: { [weak self] in self?.environment.commitRename() },
                onCancel: { [weak self] in self?.environment.cancelRename() }
            )
        )
    }

    func syncScroll(in outline: NSOutlineView) {
        if let pending = workspace.pendingReveal {
            let path = FolderReveal.canonical(pending).path
            if let item = itemsByPath[path] {
                let row = outline.row(forItem: item)
                if row >= 0 {
                    outline.scrollRowToVisible(row)
                    workspace.clearPendingReveal()
                }
            }
        }
        if let renaming = environment.renaming {
            let path = FolderReveal.canonical(renaming).path
            if path != lastScrolledRenamePath, let item = itemsByPath[path] {
                let row = outline.row(forItem: item)
                if row >= 0 {
                    lastScrolledRenamePath = path
                    outline.scrollRowToVisible(row)
                }
            }
        } else {
            lastScrolledRenamePath = nil
        }
        if let selected = workspace.selectedFolder {
            let path = FolderReveal.canonical(selected).path
            if path != lastScrolledSelectionPath, let item = itemsByPath[path] {
                let row = outline.row(forItem: item)
                if row >= 0 {
                    lastScrolledSelectionPath = path
                    outline.scrollRowToVisible(row)
                }
            }
        }
    }
}
