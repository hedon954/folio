import SwiftUI

struct SidebarPane: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    let onOpenSettings: @MainActor () -> Void

    init(environment: AppEnvironment, onOpenSettings: @escaping @MainActor () -> Void = {}) {
        self.environment = environment
        workspace = environment.workspace
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        SidebarOutlineView(
            environment: environment,
            workspace: workspace,
            onOpenSettings: onOpenSettings
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarFooterBar(scanning: workspace.scanning, onOpenSettings: onOpenSettings)
        }
    }
}

private struct SidebarFooterBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredSettings = false
    let scanning: Bool
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if scanning {
                ProgressView()
                    .controlSize(.mini)
                Text("Scanning…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Color.primary.opacity(hoveredSettings ? 0.92 : 0.72))
                    .frame(width: 32, height: 32)
                    .background {
                        if hoveredSettings {
                            Circle().fill(FolioChrome.hoverWash(colorScheme))
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hoveredSettings = $0 }
            .accessibilityLabel("Settings…")
            .help("Settings…")
        }
        .frame(height: 36)
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }
}
