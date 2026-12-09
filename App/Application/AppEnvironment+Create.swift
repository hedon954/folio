import AppKit
import Foundation

extension AppEnvironment {
    func create(in folder: URL, canvas: Bool) async {
        do {
            let created = try await (canvas ? workspace.createCanvas(in: folder) : workspace.createFolder(in: folder))
            let canonical = FolderReveal.canonical(created)
            clearSearch()
            if canvas {
                pendingOpenAfterRename = canonical
            } else {
                workspace.setFolderExpanded(folder, true)
            }
            beginRename(canonical)
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
