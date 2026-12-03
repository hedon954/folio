import SwiftUI

enum SettingsDestination {
    case general, update
}

struct SettingsView: View {
    @Binding var destination: SettingsDestination
    @ObservedObject var updates: AppUpdateCenter

    var body: some View {
        NavigationSplitView {
            List(selection: $destination) {
                Label("General", systemImage: "gearshape").tag(SettingsDestination.general)
                if updates.repository != nil {
                    Label("Updates", systemImage: "arrow.down.circle").tag(SettingsDestination.update)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .navigationSplitViewColumnWidth(min: 520, ideal: 730)
        }
        .navigationTitle(title)
        .toolbar { pageTitle }
    }

    private var title: LocalizedStringKey {
        destination == .general ? "General" : "Updates"
    }

    @ToolbarContentBuilder private var pageTitle: some ToolbarContent {
        let item = ToolbarItem(placement: .principal) { Text(title).font(.headline) }
        #if compiler(>=6.2)
            if #available(macOS 26, *) {
                item.sharedBackgroundVisibility(.hidden)
            } else {
                item
            }
        #else
            item
        #endif
    }

    @ViewBuilder
    private var detail: some View {
        if destination == .update, updates.repository != nil {
            AppUpdateSettingsPage(updates: updates)
        } else {
            Form {
                Section("Current Version") {
                    LabeledContent("Version", value: updates.version)
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .formStyle(.grouped)
        }
    }
}

struct AppUpdateSettingsPage: View {
    @ObservedObject var updates: AppUpdateCenter

    var body: some View {
        Form {
            Section("Current Version") {
                LabeledContent("Version", value: updates.version)
                Toggle("Check for updates on launch", isOn: $updates.checksOnLaunch)
            }

            Section {
                Button {
                    Task { await updates.checkManually() }
                } label: {
                    Label(
                        updates.status == .checking ? LocalizedStringKey("Checking…") : "Check for Updates",
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                }
                .glassButton()
                .disabled(updates.isBusy)
                switch updates.status {
                case .checking:
                    ProgressView("Checking the latest release…").controlSize(.small)
                case .upToDate:
                    Text("Version \(updates.version) is up to date.")
                case let .failed(message):
                    Text(message).foregroundStyle(.secondary).textSelection(.enabled)
                default:
                    EmptyView()
                }
            }

            if case let .available(offer) = updates.status {
                Section("Available Update") {
                    LabeledContent("New Version", value: offer.version)
                    MarkdownText(markdown: offer.displayNotes)
                    UpdateInstallControls(updates: updates, offer: offer)
                }
            }
        }
        .formStyle(.grouped)
    }
}
