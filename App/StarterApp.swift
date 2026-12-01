import SwiftUI

@main
enum StarterMain {
    static func main() {
        if NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            TestHostApp.main()
        } else {
            StarterApp.main()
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

private struct StarterApp: App {
    @StateObject private var updates = AppUpdateCenter()
    @State private var destination = SettingsDestination.general
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            VStack {
                if updates.showsBanner, case let .available(offer) = updates.status {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.down.circle")
                        Text("Version \(offer.version) is available")
                        Button("Later") { updates.showsBanner = false }
                        Button("View") { showUpdateSettings() }
                    }
                    .padding(8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "")
                    .padding(40)
            }
            .task { await updates.startIfNeeded() }
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { openWindow(id: AppSceneID.settings) }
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
        }

        Window("Settings", id: AppSceneID.settings) {
            SettingsView(destination: $destination, updates: updates)
                .frame(minHeight: 360)
                .sheet(isPresented: $updates.showsSheet) { AppUpdateSheet(updates: updates) }
        }
        .defaultSize(width: 940, height: 520)
        .windowToolbarStyle(.unified(showsTitle: false))
    }

    private func showUpdateSettings() {
        destination = .update
        updates.showsBanner = false
        updates.showsSheet = true
        openWindow(id: AppSceneID.settings)
    }
}
