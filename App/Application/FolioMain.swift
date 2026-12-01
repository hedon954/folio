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

private struct FolioApp: App {
    @NSApplicationDelegateAdaptor(FolioAppDelegate.self) private var delegate
    @StateObject private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            MainSplitView(environment: environment)
                .frame(minWidth: 920, minHeight: 580)
                .onAppear { delegate.environment = environment }
        }
        .commands { FolioCommands(environment: environment) }
        .defaultSize(width: 1200, height: 760)

        WindowGroup(for: FileIdentity.self) { $identity in
            StandaloneCanvas(identity: identity, environment: environment)
        }
        .defaultSize(width: 960, height: 700)
    }
}

private struct StandaloneCanvas: View {
    let identity: FileIdentity?
    @ObservedObject var environment: AppEnvironment

    var body: some View {
        if let identity, let session = environment.documents.session(identity) {
            WebViewContainer(webView: session.runtime.view)
                .background(WindowIdentifying(token: identity.token))
                .onDisappear {
                    guard !environment.documents.mainTabs.contains(identity) else { return }
                    Task { _ = await environment.documents.close(identity: identity) }
                }
        }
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
        environment?.requestQuit()
        return .terminateLater
    }
}

struct FolioCommands: Commands {
    @ObservedObject var environment: AppEnvironment

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Canvas") { environment.newCanvas() }.keyboardShortcut("n")
            Button("New Folder") { environment.newFolder() }.keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { Task { await environment.activeSession()?.saveNow() } }.keyboardShortcut("s")
            Button("Save Canvas As…") { environment.saveActiveCanvasAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Export…") { environment.exportTarget = environment.documents.activeMainTab }
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { environment.activeSession()?.command("undo") }.keyboardShortcut("z")
            Button("Redo") { environment.activeSession()?.command("redo") }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu("Canvas") {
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
