import AppKit
import Foundation

@MainActor
final class DocumentSession: ObservableObject {
    var identity: FileIdentity
    let sessionID = UUID().uuidString
    @Published private(set) var url: URL
    @Published private(set) var sync: DocumentSync
    @Published private(set) var statusLine = ""
    @Published private(set) var activeTool: CanvasTool = .selection
    @Published private(set) var toolLocked = false
    @Published private(set) var libraryOpen = false
    @Published var loadError: String?
    let runtime = ExcalidrawRuntime()
    var onSaved: ((URL) -> Void)?
    var onStylePanelCollapsed: ((Bool) -> Void)?
    private var pageBase: URL?
    private var epoch: Int64 = 0
    private var pendingJSON: String?
    private var flushWaiters: [String: CheckedContinuation<String?, Never>] = [:]
    private var exportWaiters: [String: CheckedContinuation<CanvasInbound, Never>] = [:]
    private let libraryJSON: () -> String

    init(identity: FileIdentity, url: URL, hash: String, libraryJSON: @escaping () -> String) {
        self.identity = identity
        self.url = url
        sync = DocumentSync(phase: .clean, lastSyncedDiskHash: hash)
        self.libraryJSON = libraryJSON
        runtime.delegate = self
        statusLine = Self.savedLine(date: Date())
    }

    func open(pageBase: URL) {
        self.pageBase = pageBase
        runtime.load(page: pageBase.appendingPathComponent("index.html"))
    }

    func reload() {
        guard let pageBase else { return }
        loadError = nil
        runtime.load(page: pageBase.appendingPathComponent("index.html"))
    }

    func relocate(to newURL: URL) {
        guard PathStatus.occupied(newURL) else { return }
        url = newURL
    }

    func noteDiskEvent() {
        let observation = Self.observation(of: url, baseline: sync.lastSyncedDiskHash)
        switch sync.observe(observation) {
        case .ignore:
            break
        case let .silentReload(hash):
            reloadFromDisk(expectedHash: hash)
        case .conflict:
            statusLine = String(localized: "This Excalidraw file changed on disk.")
        }
    }

    func saveNow() async {
        guard let json = await requestScene() else { return }
        pendingJSON = json
        sync.noteEdit()
        pumpSave(force: false)
    }

    func flushForClose() async -> Bool {
        if sync.blocksClose {
            return false
        }
        if sync.phase == .clean, pendingJSON == nil {
            return true
        }
        guard let json = await requestScene() else { return false }
        pendingJSON = json
        pumpSave(force: false)
        return !sync.blocksClose && sync.phase != .dirty && sync.phase != .saving
    }

    func saveAs(to destination: URL) -> FileIdentity? {
        guard let json = pendingJSON ?? currentDiskText(), let data = json.data(using: .utf8) else { return nil }
        let outcome = CoordinatedSave.write(data, to: destination, expectedHash: nil, force: true)
        guard case let .saved(hash) = outcome, let newIdentity = try? FileIdentity.resolve(url: destination) else {
            return nil
        }
        identity = newIdentity
        url = destination
        sync.acceptDisk(hash: hash)
        statusLine = Self.savedLine(date: Date())
        onSaved?(destination)
        return newIdentity
    }

    func loadDiskVersion() {
        guard PathStatus.occupied(url), let hash = try? ContentHash.file(url) else { return }
        reloadFromDisk(expectedHash: hash)
        sync.acceptDisk(hash: hash)
    }

    func keepCanvasVersion() async {
        guard let json = await requestScene(), let data = json.data(using: .utf8) else { return }
        let outcome = CoordinatedSave.write(data, to: url, expectedHash: nil, force: true)
        guard case let .saved(hash) = outcome else { return }
        pendingJSON = json
        sync.acceptDisk(hash: hash)
        statusLine = Self.savedLine(date: Date())
        onSaved?(url)
    }

    func export(format: String, scope: String, background: String, theme: String, embedScene: Bool) async -> CanvasInbound? {
        let requestID = UUID().uuidString
        runtime.send([
            "type": "exportRequest",
            "requestId": requestID,
            "format": format,
            "scope": scope,
            "background": background,
            "theme": theme,
            "embedScene": embedScene
        ])
        return await withTimeout(seconds: 8) {
            await withCheckedContinuation { continuation in
                self.exportWaiters[requestID] = continuation
            }
        }
    }

    func syncLibrary() {
        runtime.send(["type": "syncLibrary", "libraryItems": libraryJSON()])
    }

    func command(_ action: String) {
        runtime.send(["type": "command", "action": action])
    }

    func selectTool(_ tool: CanvasTool) {
        activeTool = tool
        runtime.send(["type": "setTool", "tool": tool.rawValue])
    }

    func toggleToolLock() {
        toolLocked.toggle()
        runtime.send(["type": "toggleToolLock"])
    }

    func toggleLibrary() {
        command("toggleLibrary")
    }

    func stop() {
        runtime.stop()
    }

    private func reloadFromDisk(expectedHash: String) {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
            _ = sync.observe(.missing)
            loadError = FolioError.invalidDocument.localizedDescription
            return
        }
        if (try? ExcalidrawDocumentCodec.parse(data)) == nil {
            loadError = FolioError.invalidDocument.localizedDescription
            return
        }
        epoch += 1
        pendingJSON = nil
        sendLoad(sceneJSON: text)
        sync.acceptDisk(hash: expectedHash)
        statusLine = String(localized: "Reloaded changes from disk.")
        onSaved?(url)
    }

    private func sendLoad(sceneJSON: String) {
        let appearance = CanvasAppearance.current()
        var payload: [String: Any] = [
            "type": "load",
            "sessionId": sessionID,
            "epoch": epoch,
            "sceneJson": sceneJSON,
            "theme": appearance.theme,
            "accentColor": appearance.accent,
            "libraryItems": libraryJSON(),
            "language": CanvasLanguage.current
        ]
        if let family = FontPreference.remembered() {
            payload["preferredFontFamily"] = family
        }
        payload["stylePanelCollapsed"] = StylePanelPreference.collapsed()
        runtime.send(payload)
    }

    func setStylePanelCollapsed(_ collapsed: Bool) {
        runtime.send([
            "type": "setStylePanelCollapsed",
            "stylePanelCollapsed": collapsed
        ])
    }

    func setLanguage(_ language: String) {
        runtime.send(["type": "setLanguage", "language": language])
    }

    func setAppearance(_ appearance: (theme: String, accent: String)) {
        runtime.send([
            "type": "setAppearance",
            "theme": appearance.theme,
            "accentColor": appearance.accent
        ])
    }

    func setTopInset(_ inset: CGFloat) {
        runtime.send([
            "type": "setInsets",
            "topInset": Int(inset.rounded())
        ])
    }

    func adoptReferenceFile(hash: String, edges: [ExcalidrawReferences.Edge]) {
        sync.acceptDisk(hash: hash)
        var payload: [String: Any] = [
            "type": "setExtra",
            "key": ExcalidrawReferences.storageKey,
            "save": false
        ]
        if edges.isEmpty {
            payload["value"] = NSNull()
        } else {
            payload["value"] = edges.map { ["path": $0.relativePath] }
        }
        runtime.send(payload)
    }

    func saveReferenceEdit(_ document: ExcalidrawDocument) {
        let edges = ExcalidrawReferences.edges(in: document)
        var payload: [String: Any] = [
            "type": "setExtra",
            "key": ExcalidrawReferences.storageKey,
            "save": true
        ]
        if edges.isEmpty {
            payload["value"] = NSNull()
        } else {
            payload["value"] = edges.map { ["path": $0.relativePath] }
        }
        runtime.send(payload)
    }

    private func pumpSave(force: Bool) {
        guard let json = pendingJSON, sync.phase == .dirty || force else { return }
        if !force, !sync.beginSave() {
            return
        }
        pendingJSON = nil
        guard let data = json.data(using: .utf8) else {
            sync.saveFailed()
            return
        }
        statusLine = String(localized: "Saving…")
        let outcome = CoordinatedSave.write(
            data,
            to: url,
            expectedHash: force ? nil : sync.lastSyncedDiskHash,
            force: force
        )
        switch outcome {
        case let .saved(hash):
            sync.saveSucceeded(hash: hash)
            statusLine = Self.savedLine(date: Date())
            onSaved?(url)
            pumpSave(force: false)
        case .conflict:
            sync = DocumentSync(phase: .conflict, lastSyncedDiskHash: sync.lastSyncedDiskHash)
            pendingJSON = json
            statusLine = String(localized: "This Excalidraw file changed on disk.")
        case .failed:
            sync.saveFailed()
            pendingJSON = json
            statusLine = String(localized: "The file could not be saved.")
        }
    }

    private func requestScene() async -> String? {
        let requestID = UUID().uuidString
        runtime.send(["type": "flush", "sessionId": sessionID, "epoch": epoch, "requestId": requestID])
        return await withTimeout(seconds: 3) {
            await withCheckedContinuation { continuation in
                self.flushWaiters[requestID] = continuation
            }
        } ?? nil
    }

    private func currentDiskText() -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func accepts(sessionID incomingSession: String, epoch incomingEpoch: Int64) -> Bool {
        incomingSession == sessionID && incomingEpoch == epoch
    }

    private static func observation(of url: URL, baseline: String) -> DiskObservation {
        guard PathStatus.occupied(url), !PathStatus.isSymlink(url), let hash = try? ContentHash.file(url) else {
            return .missing
        }
        return hash == baseline ? .matchesBaseline : .externalModification(hash: hash)
    }

    private static func savedLine(date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return String(localized: "Saved · \(time)")
    }
}

extension DocumentSession: CanvasRuntimeDelegate {
    func canvas(_ runtime: ExcalidrawRuntime, didReceive message: CanvasInbound) {
        switch message {
        case .ready:
            handleReady()
        case let .loaded(incomingSession, incomingEpoch):
            handleLoaded(runtime: runtime, sessionID: incomingSession, epoch: incomingEpoch)
        case let .dirty(incomingSession, incomingEpoch):
            guard accepts(sessionID: incomingSession, epoch: incomingEpoch) else { return }
            sync.noteEdit()
            statusLine = String(localized: "Saving…")
        case let .change(incomingSession, incomingEpoch, json):
            handleChange(sessionID: incomingSession, epoch: incomingEpoch, json: json)
        case let .flushed(incomingSession, incomingEpoch, requestID, sceneJSON, isDirty):
            handleFlushed(sessionID: incomingSession, epoch: incomingEpoch, requestID: requestID, sceneJSON: sceneJSON, isDirty: isDirty)
        case let .exportResponse(requestID, _, _, _, _):
            if let waiter = exportWaiters.removeValue(forKey: requestID) {
                waiter.resume(returning: message)
            }
        case let .fontFamily(family):
            FontPreference.remember(family)
        case let .toolState(tool, locked, library):
            handleToolState(tool: tool, locked: locked, libraryOpen: library)
        case let .stylePanelCollapsed(collapsed):
            StylePanelPreference.remember(collapsed)
            onStylePanelCollapsed?(collapsed)
        case let .failed(text):
            loadError = text
        }
    }

    private func handleToolState(tool: String, locked: Bool, libraryOpen: Bool) {
        if let mapped = CanvasTool(rawValue: tool), activeTool != mapped {
            activeTool = mapped
        }
        if toolLocked != locked {
            toolLocked = locked
        }
        if self.libraryOpen != libraryOpen {
            self.libraryOpen = libraryOpen
        }
    }

    private func handleReady() {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8),
              (try? ExcalidrawDocumentCodec.parse(data)) != nil
        else {
            loadError = FolioError.invalidDocument.localizedDescription
            return
        }
        epoch += 1
        sendLoad(sceneJSON: text)
    }

    private func handleLoaded(runtime: ExcalidrawRuntime, sessionID incomingSession: String, epoch incomingEpoch: Int64) {
        guard accepts(sessionID: incomingSession, epoch: incomingEpoch) else { return }
        runtime.reveal()
        loadError = nil
    }

    private func handleChange(sessionID incomingSession: String, epoch incomingEpoch: Int64, json: String) {
        guard accepts(sessionID: incomingSession, epoch: incomingEpoch) else { return }
        sync.noteEdit()
        pendingJSON = json
        pumpSave(force: false)
    }

    private func handleFlushed(
        sessionID incomingSession: String,
        epoch incomingEpoch: Int64,
        requestID: String,
        sceneJSON: String,
        isDirty: Bool
    ) {
        guard accepts(sessionID: incomingSession, epoch: incomingEpoch) else { return }
        pendingJSON = sceneJSON
        if isDirty {
            sync.noteEdit()
        }
        if let waiter = flushWaiters.removeValue(forKey: requestID) {
            waiter.resume(returning: sceneJSON)
        }
    }
}

enum CanvasAppearance {
    @MainActor
    static func current() -> (theme: String, accent: String) {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let color = (NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue)
        let accent = String(
            format: "#%02x%02x%02x",
            Int(color.redComponent * 255),
            Int(color.greenComponent * 255),
            Int(color.blueComponent * 255)
        )
        return (dark ? "dark" : "light", accent)
    }
}

@MainActor
func withTimeout<T>(seconds: Double, operation: @escaping @MainActor () async -> T) async -> T? {
    await withCheckedContinuation { continuation in
        let gate = ResumeGate()
        Task { @MainActor in
            let value = await operation()
            if gate.claim() {
                continuation.resume(returning: value)
            }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if gate.claim() {
                continuation.resume(returning: nil)
            }
        }
    }
}

final class ResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed {
            return false
        }
        claimed = true
        return true
    }
}
