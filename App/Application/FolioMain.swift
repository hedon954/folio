import AppKit
import SwiftUI

@main
enum FolioMain {
    static func main() {
        let testing = NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if testing {
            TestHostApp.main()
        } else {
            FolioApp.main()
        }
    }
}

private struct TestHostApp: App {
    var body: some Scene {
        Settings { EmptyView() }
    }
}

enum AppSceneID {
    static let settings = "settings"
}

private struct FolioApp: App {
    @NSApplicationDelegateAdaptor(FolioAppDelegate.self) private var delegate
    @StateObject private var environment = AppEnvironment()
    @StateObject private var updates = AppUpdateCenter()
    @State private var destination = SettingsDestination.general
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            MainSplitView(
                environment: environment,
                updates: updates,
                onOpenSettings: { openSettings(to: .general) },
                onShowUpdateSettings: { showUpdateSettings() }
            )
            .frame(minWidth: 920, minHeight: 580)
            .onAppear {
                delegate.environment = environment
                updates.prepareForQuit = { [weak environment] in
                    await environment?.documents.flushForQuit() ?? true
                }
            }
            .task { await updates.startIfNeeded() }
        }
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { openSettings(to: .general) }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                if updates.repository != nil {
                    Button("Check for Updates…") {
                        showUpdateSettings()
                        Task { await updates.checkManually() }
                    }
                    .disabled(updates.isBusy)
                }
            }
            FolioCommands(environment: environment, splitPane: environment.splitPane)
        }
        .defaultSize(width: 1240, height: 780)

        Window("Settings", id: AppSceneID.settings) {
            SettingsView(destination: $destination, updates: updates)
                .frame(minHeight: 360)
                .sheet(isPresented: $updates.showsSheet) { AppUpdateSheet(updates: updates) }
                .onAppear {
                    delegate.environment = environment
                    updates.prepareForQuit = { [weak environment] in
                        await environment?.documents.flushForQuit() ?? true
                    }
                }
        }
        .defaultSize(width: 940, height: 520)
        .windowToolbarStyle(.unified(showsTitle: false))

        WindowGroup(for: FileIdentity.self) { $identity in
            StandaloneCanvas(identity: identity, environment: environment)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 960, height: 700)
    }

    private func openSettings(to tab: SettingsDestination) {
        destination = tab
        openWindow(id: AppSceneID.settings)
    }

    private func showUpdateSettings() {
        destination = .update
        updates.showsBanner = false
        updates.showsSheet = true
        openWindow(id: AppSceneID.settings)
    }
}

private struct StandaloneCanvas: View {
    let identity: FileIdentity?
    @ObservedObject var environment: AppEnvironment

    var body: some View {
        if let identity, let session = environment.documents.session(identity) {
            CanvasDetailPane(session: session, onSaveAs: { saveAs(session) })
                .navigationTitle(session.url.deletingPathExtension().lastPathComponent)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        CanvasToolDock(session: session)
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        LibraryToolbarButton(session: session)
                        Button {
                            environment.exportTarget = identity
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                        .help("Export…")
                    }
                }
                .background(WindowIdentifying(token: identity.token))
                .onDisappear {
                    guard !environment.documents.mainTabs.contains(identity) else { return }
                    Task { _ = await environment.documents.close(identity: identity) }
                }
        }
    }

    private func saveAs(_ session: DocumentSession) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = session.url.lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let previous = session.identity
        guard let newIdentity = session.saveAs(to: url) else { return }
        environment.documents.adopt(session, replacing: previous)
        environment.documents.focus(newIdentity)
    }
}

final class FolioAppDelegate: NSObject, NSApplicationDelegate {
    var environment: AppEnvironment?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.windows.first?.setFrameAutosaveName("FolioMain")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        environment?.queueOrOpen(urls)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let environment else { return .terminateNow }
        environment.requestQuit()
        return .terminateLater
    }
}

struct FolioCommands: Commands {
    let environment: AppEnvironment
    @ObservedObject var splitPane: SplitPaneState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Excalidraw") { environment.newCanvas() }.keyboardShortcut("n")
            Button("New Folder") { environment.newFolder() }.keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("Add Folder…") { environment.addFolder() }.keyboardShortcut("o", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { Task { await environment.activeSession()?.saveNow() } }.keyboardShortcut("s")
            Button("Save Excalidraw As…") { environment.saveActiveCanvasAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Divider()
            Button("Export…") { environment.exportTarget = environment.documents.activeMainTab }
                .keyboardShortcut("e", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { environment.activeSession()?.command("undo") }.keyboardShortcut("z")
            Button("Redo") { environment.activeSession()?.command("redo") }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .sidebar) {
            Button(splitPane.listCollapsed ? "Show Excalidraw List" : "Hide Excalidraw List") {
                splitPane.toggleListCollapsed()
            }
            .keyboardShortcut("l", modifiers: [.command, .option])
        }
        CommandMenu("Excalidraw") {
            Button("Search Workspace") { environment.toggleSearch() }
                .keyboardShortcut("f")
            Button("Zoom to Fit") { environment.activeSession()?.command("zoomToFit") }
                .keyboardShortcut("1", modifiers: [.command, .shift])
            Button("Library") { environment.activeSession()?.command("toggleLibrary") }
            Divider()
            Button("Import Library…") { environment.importLibrary() }
            Button("Export Library…") { environment.exportLibrary() }
            Divider()
            Button("Open in New Window") {
                if let identity = environment.documents.activeMainTab {
                    environment.documents.moveToNewWindow(identity)
                }
            }
        }
    }
}
