import SwiftUI

struct AppUpdateSheet: View {
    @ObservedObject var updates: AppUpdateCenter

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.weight(.semibold))
            Text("Current version \(updates.version)").foregroundStyle(.secondary)
            switch updates.status {
            case let .available(offer):
                ScrollView {
                    MarkdownText(markdown: offer.displayNotes)
                }
                .frame(minHeight: 140, maxHeight: 260)
            case .checking:
                ProgressView("Checking the latest release…").controlSize(.small)
            case let .failed(message):
                Text(message).foregroundStyle(.secondary).textSelection(.enabled)
            default:
                EmptyView()
            }
            Toggle("Check for updates on launch", isOn: $updates.checksOnLaunch)
            if case let .available(offer) = updates.status {
                UpdateInstallControls(updates: updates, offer: offer) {
                    updates.showsSheet = false
                    updates.showsBanner = false
                }
            } else {
                HStack {
                    Spacer()
                    Button("Close", role: .cancel) { updates.showsSheet = false }
                        .glassButton()
                        .keyboardShortcut(.cancelAction)
                    if case .failed = updates.status {
                        Button("Retry") { Task { await updates.checkManually() } }
                            .prominentGlassButton()
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private var title: LocalizedStringKey {
        switch updates.status {
        case let .available(offer): "Version \(offer.version) is available to install"
        case .checking: "Checking for Updates"
        case .upToDate: "You’re up to date"
        default: "Check for Updates"
        }
    }
}

struct UpdateInstallControls: View {
    @ObservedObject var updates: AppUpdateCenter
    let offer: AppUpdateOffer
    var dismiss: (() -> Void)?

    var body: some View {
        if updates.isInstalling {
            ProgressView("Quitting the app to install the update…")
        } else if let fraction = updates.downloadFraction {
            ProgressView(value: fraction) {
                Text(fraction >= 1 ? LocalizedStringKey("Verifying the download…") : "Downloading the update…")
            }
            Button("Cancel", action: updates.cancelInstall)
        } else {
            if !updates.installMessage.isEmpty {
                Text(updates.installMessage).foregroundStyle(.secondary).textSelection(.enabled)
            }
            HStack {
                if offer.asset == nil || !updates.installMessage.isEmpty {
                    Link("Open Release Page", destination: offer.url)
                }
                Spacer()
                if let dismiss {
                    Button("Later", action: dismiss)
                        .glassButton()
                }
                if offer.asset != nil {
                    Button("Update Now", action: updates.installCurrentOffer)
                        .prominentGlassButton()
                } else {
                    Text("This release has no verifiable DMG.").foregroundStyle(.secondary)
                }
            }
        }
    }
}
