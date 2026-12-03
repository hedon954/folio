import AppKit
import SwiftUI

struct CanvasDetailPane: View {
    @ObservedObject var session: DocumentSession
    var extraTopInset: CGFloat = 0
    let onSaveAs: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var topSafeArea: CGFloat = 52

    var body: some View {
        ZStack {
            WebViewContainer(webView: session.runtime.view)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.container, edges: .top)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { updateTopInset(proxy.safeAreaInsets.top) }
                            .onChange(of: proxy.safeAreaInsets.top) { _, newValue in
                                updateTopInset(newValue)
                            }
                    }
                )
        }
        .overlay(alignment: .top) { notices }
        .overlay(alignment: .bottom) { floatingStatus }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            syncAppearance()
            session.setTopInset(effectiveTopInset)
        }
        .onChange(of: extraTopInset) { _, _ in
            session.setTopInset(effectiveTopInset)
        }
        .onChange(of: colorScheme) { _, _ in
            syncAppearance()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
            syncAppearance()
        }
    }

    private var effectiveTopInset: CGFloat {
        12 + extraTopInset
    }

    private func updateTopInset(_ safeTop: CGFloat) {
        if abs(topSafeArea - safeTop) > 0.5 {
            topSafeArea = safeTop
        }
        session.setTopInset(effectiveTopInset)
    }

    private func syncAppearance() {
        let base = CanvasAppearance.current()
        let theme = colorScheme == .dark ? "dark" : "light"
        session.setAppearance((theme: theme, accent: base.accent))
    }

    @ViewBuilder
    private var notices: some View {
        if session.sync.phase == .conflict || session.loadError != nil {
            VStack(spacing: 8) {
                if session.sync.phase == .conflict {
                    ConflictBanner(
                        onSaveAs: onSaveAs,
                        onLoadDisk: { session.loadDiskVersion() },
                        onKeepCanvas: { Task { await session.keepCanvasVersion() } },
                        canLoadDisk: PathStatus.occupied(session.url)
                    )
                }
                if let error = session.loadError {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                            .accessibilityHidden(true)
                        Text(error)
                            .font(.callout)
                        Spacer(minLength: 8)
                        Button("Reload") { session.reload() }
                            .glassButton()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .functionalGlass()
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10 + extraTopInset)
            .groupsFunctionalGlass()
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var floatingStatus: some View {
        CanvasStatusPill(
            displayPath: displayPath,
            fileName: session.url.lastPathComponent,
            statusLine: session.statusLine,
            phase: session.sync.phase
        )
        .padding(.horizontal, 220)
        .padding(.bottom, 16)
        .allowsHitTesting(true)
    }

    private var displayPath: String {
        let path = session.url.path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if path == home {
            return "~"
        }
        let prefix = home + "/"
        if path.hasPrefix(prefix) {
            return "~/" + path.dropFirst(prefix.count)
        }
        return path
    }
}

extension FileIdentity: Identifiable {
    var id: String {
        token
    }
}

struct CanvasStatusPill: View {
    let displayPath: String
    let fileName: String
    let statusLine: String
    let phase: SyncPhase

    var body: some View {
        ViewThatFits(in: .horizontal) {
            fullPill
            compactPill
            minimalPill
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .capsuleGlass()
        .help(displayPath)
    }

    private var fullPill: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.plaintext")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(displayPath)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 320, alignment: .leading)
            Divider()
                .frame(height: 11)
            statusBadge
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var compactPill: some View {
        HStack(spacing: 8) {
            Text(fileName)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 160, alignment: .leading)
            Divider()
                .frame(height: 11)
            statusBadge
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var minimalPill: some View {
        statusBadge
            .fixedSize(horizontal: true, vertical: false)
    }

    private var statusBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: statusSymbol)
                .font(.caption)
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)
            Text(statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var statusSymbol: String {
        switch phase {
        case .saving, .dirty, .closing:
            "arrow.triangle.2.circlepath"
        case .conflict:
            "exclamationmark.triangle.fill"
        case .clean:
            "checkmark.circle.fill"
        }
    }

    private var statusColor: Color {
        switch phase {
        case .saving, .dirty, .closing:
            .accentColor
        case .conflict:
            .orange
        case .clean:
            .green.opacity(0.85)
        }
    }
}
