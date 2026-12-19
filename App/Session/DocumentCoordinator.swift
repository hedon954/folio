import AppKit
import Foundation

enum OpenPlacement: Equatable {
    case current
    case newTab
    case newWindow
}

@MainActor
final class DocumentCoordinator: ObservableObject, WorkspaceFileGuard {
    @Published private(set) var sessions: [FileIdentity: DocumentSession] = [:]
    @Published var mainTabs: [FileIdentity] = []
    @Published var activeMainTab: FileIdentity?
    @Published var standalone: [FileIdentity] = []
    var pageBase: URL?
    var libraryJSON: () -> String = { "[]" }
    var onLibraryChanged: () -> Void = {}
    var onDocumentSaved: (URL) -> Void = { _ in }
    var onFileMoved: (URL, URL) -> Void = { _, _ in }
    var onActiveFileChange: (URL?) -> Void = { _ in }

    func session(_ identity: FileIdentity) -> DocumentSession? {
        sessions[identity]
    }

    func open(url: URL, placement: OpenPlacement) -> DocumentSession? {
        guard let identity = try? FileIdentity.resolve(url: url), let hash = try? ContentHash.file(url) else { return nil }
        if let existing = sessions[identity] ?? session(at: url) {
            focus(existing.identity)
            return existing
        }
        guard let pageBase else { return nil }
        let session = DocumentSession(identity: identity, url: url, hash: hash, libraryJSON: libraryJSON)
        session.onSaved = onDocumentSaved
        session.onStylePanelCollapsed = { [weak self] collapsed in
            self?.broadcastStylePanel(collapsed)
        }
        session.open(pageBase: pageBase)
        sessions[identity] = session
        place(identity, placement: placement)
        return session
    }

    func focus(_ identity: FileIdentity) {
        if standalone.contains(identity) {
            NSApp.windows.first { $0.identifier?.rawValue == identity.token }?.makeKeyAndOrderFront(nil)
            return
        }
        if !mainTabs.contains(identity) {
            mainTabs.append(identity)
        }
        activeMainTab = identity
        onActiveFileChange(sessions[identity]?.url)
        NSApp.windows.first { $0.identifier?.rawValue == "FolioMain" }?.makeKeyAndOrderFront(nil)
    }

    func close(identity: FileIdentity) async -> Bool {
        guard let session = sessions[identity] else { return true }
        guard await session.flushForClose() else {
            focus(identity)
            return false
        }
        session.stop()
        sessions[identity] = nil
        mainTabs.removeAll { $0 == identity }
        standalone.removeAll { $0 == identity }
        if activeMainTab == identity {
            activeMainTab = mainTabs.last
        }
        onActiveFileChange(activeMainTab.flatMap { sessions[$0]?.url })
        return true
    }

    func flushForQuit() async -> Bool {
        if sessions.values.contains(where: \.sync.blocksClose) {
            if let blocked = sessions.values.first(where: { $0.sync.blocksClose }) {
                focus(blocked.identity)
            }
            return false
        }
        for identity in Array(sessions.keys) {
            guard let session = sessions[identity] else { continue }
            guard await session.flushForClose() else {
                focus(identity)
                return false
            }
            session.stop()
            sessions[identity] = nil
            mainTabs.removeAll { $0 == identity }
            standalone.removeAll { $0 == identity }
            if activeMainTab == identity {
                activeMainTab = mainTabs.last
            }
        }
        return true
    }

    func noteDiskChanges() {
        for session in sessions.values {
            session.noteDiskEvent()
        }
    }

    func broadcastLanguage() {
        let language = CanvasLanguage.current
        for session in sessions.values {
            session.setLanguage(language)
        }
    }

    func broadcastLibrary() {
        for session in sessions.values {
            session.syncLibrary()
        }
    }

    func broadcastStylePanel(_ collapsed: Bool) {
        for session in sessions.values {
            session.setStylePanelCollapsed(collapsed)
        }
    }

    func prepareFileOperation(affecting url: URL) async -> Bool {
        let target = canonicalPath(url)
        for session in sessions.values {
            let path = canonicalPath(session.url)
            guard path == target || path.hasPrefix(target + "/") else { continue }
            if await session.flushForClose() == false {
                return false
            }
        }
        return true
    }

    func noteMoved(from: URL, to: URL) {
        let source = canonicalPath(from)
        let moving = sessions.values.filter { session in
            let path = canonicalPath(session.url)
            return path == source || path.hasPrefix(source + "/")
        }
        for session in moving {
            let destination = ExcalidrawReferences.relocated(session.url, from: from, to: to)
            adoptRelocation(session, to: destination)
        }
        onFileMoved(from, to.standardizedFileURL.resolvingSymlinksInPath())
        onActiveFileChange(activeMainTab.flatMap { sessions[$0]?.url })
    }

    private func adoptRelocation(_ session: DocumentSession, to destination: URL) {
        let old = session.identity
        session.relocate(to: destination)
        guard let newIdentity = try? FileIdentity.resolve(url: destination), newIdentity != old else { return }
        sessions[old] = nil
        session.identity = newIdentity
        sessions[newIdentity] = session
        mainTabs = mainTabs.map { $0 == old ? newIdentity : $0 }
        standalone = standalone.map { $0 == old ? newIdentity : $0 }
        if activeMainTab == old {
            activeMainTab = newIdentity
        }
    }

    func session(at url: URL) -> DocumentSession? {
        let path = canonicalPath(url)
        return sessions.values.first { canonicalPath($0.url) == path }
    }

    func noteDeleted(_ url: URL) {
        let target = canonicalPath(url)
        guard let session = sessions.values.first(where: { canonicalPath($0.url) == target }) else { return }
        session.noteDiskEvent()
        if session.sync.phase == .clean {
            let identity = session.identity
            session.stop()
            sessions[identity] = nil
            mainTabs.removeAll { $0 == identity }
            standalone.removeAll { $0 == identity }
            if activeMainTab == identity {
                activeMainTab = mainTabs.last
            }
        }
    }

    func moveToNewWindow(_ identity: FileIdentity) {
        guard sessions[identity] != nil else { return }
        mainTabs.removeAll { $0 == identity }
        if activeMainTab == identity {
            activeMainTab = mainTabs.last
        }
        if !standalone.contains(identity) {
            standalone.append(identity)
        }
    }

    func adopt(_ session: DocumentSession, replacing previous: FileIdentity) {
        let current = session.identity
        sessions[previous] = nil
        sessions[current] = session
        mainTabs = mainTabs.map { $0 == previous ? current : $0 }
        standalone = standalone.map { $0 == previous ? current : $0 }
        if activeMainTab == previous {
            activeMainTab = current
        }
    }

    func moveToMainTab(_ identity: FileIdentity) {
        standalone.removeAll { $0 == identity }
        if !mainTabs.contains(identity) {
            mainTabs.append(identity)
        }
        activeMainTab = identity
    }

    private func place(_ identity: FileIdentity, placement: OpenPlacement) {
        switch placement {
        case .current:
            if mainTabs.count <= 1 {
                let previous = mainTabs.first
                mainTabs = [identity]
                activeMainTab = identity
                if let previous, previous != identity {
                    retire(previous)
                }
            } else {
                if !mainTabs.contains(identity) {
                    mainTabs.append(identity)
                }
                activeMainTab = identity
            }
        case .newTab:
            if !mainTabs.contains(identity) {
                mainTabs.append(identity)
            }
            activeMainTab = identity
        case .newWindow:
            if !standalone.contains(identity) {
                standalone.append(identity)
            }
        }
        if placement != .newWindow {
            onActiveFileChange(sessions[identity]?.url)
        }
    }

    private func retire(_ identity: FileIdentity) {
        guard let session = sessions[identity] else { return }
        Task {
            _ = await session.flushForClose()
            guard sessions[identity] === session,
                  !mainTabs.contains(identity),
                  !standalone.contains(identity) else { return }
            session.stop()
            sessions[identity] = nil
        }
    }

    private func canonicalPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}
