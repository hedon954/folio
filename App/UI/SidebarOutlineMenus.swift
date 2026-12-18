import AppKit

@MainActor
enum SidebarOutlineMenus {
    static func folderMenu(
        for url: URL,
        environment: AppEnvironment,
        workspace: WorkspaceStore
    ) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(makeItem(
            String(localized: "New Excalidraw"),
            symbol: "square.and.pencil",
            action: {
                workspace.selectedFolder = url
                environment.newCanvas()
            }
        ))
        menu.addItem(makeItem(
            String(localized: "New Folder"),
            symbol: "folder.badge.plus",
            action: {
                workspace.selectedFolder = url
                environment.newFolder()
            }
        ))
        menu.addItem(.separator())
        if !workspace.isRoot(url) {
            menu.addItem(makeItem(
                String(localized: "Rename"),
                symbol: "pencil",
                action: { environment.beginRename(url) }
            ))
            menu.addItem(makeItem(
                String(localized: "Move to Trash"),
                symbol: "trash",
                action: { environment.confirmTrash(url) }
            ))
        }
        menu.addItem(makeItem(
            String(localized: "Show in Finder"),
            symbol: "folder",
            action: { workspace.reveal(url) }
        ))
        return menu
    }

    static func blankMenu(
        environment: AppEnvironment,
        workspace: WorkspaceStore,
        onOpenSettings: @escaping @MainActor () -> Void
    ) -> NSMenu {
        let menu = NSMenu()
        if let root = environment.rootForBlankMenu() {
            menu.addItem(makeItem(
                String(localized: "New Folder"),
                symbol: "folder.badge.plus",
                key: "n",
                modifiers: [.command, .shift],
                action: { environment.newFolder(in: root) }
            ))
            menu.addItem(makeItem(
                String(localized: "New Excalidraw"),
                symbol: "square.and.pencil",
                key: "n",
                modifiers: [.command],
                action: { environment.newCanvas() }
            ))
            menu.addItem(.separator())
        }
        menu.addItem(makeItem(
            String(localized: "Switch Workspace"),
            symbol: "arrow.left.arrow.right",
            action: { environment.switchWorkspace() }
        ))
        menu.addItem(makeItem(
            String(localized: "Add Folder…"),
            symbol: "plus.rectangle.on.folder",
            key: "o",
            modifiers: [.command, .shift],
            action: { environment.addFolder() }
        ))
        if let root = environment.rootForBlankMenu() {
            menu.addItem(makeItem(
                String(localized: "Show in Finder"),
                symbol: "folder",
                action: { workspace.reveal(root) }
            ))
        }
        menu.addItem(.separator())
        menu.addItem(makeItem(
            String(localized: "Refresh Workspace"),
            symbol: "arrow.clockwise",
            action: { workspace.refresh() }
        ))
        menu.addItem(makeItem(
            String(localized: "Settings…"),
            symbol: "gearshape",
            key: ",",
            modifiers: [.command],
            action: onOpenSettings
        ))
        return menu
    }

    private static func makeItem(
        _ title: String,
        symbol: String,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = [],
        action: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(MenuActionBox.invoke), keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let box = MenuActionBox(action)
        item.target = box
        item.representedObject = box
        return item
    }
}

private final class MenuActionBox: NSObject {
    private let handler: @MainActor () -> Void

    init(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    @MainActor
    @objc func invoke() {
        handler()
    }
}
