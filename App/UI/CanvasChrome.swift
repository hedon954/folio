import AppKit
import SwiftUI
import WebKit

enum FolioPalette {
    static func sidebarSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(red: 0.975, green: 0.975, blue: 0.98)
    }

    static func pageSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(nsColor: .textBackgroundColor) : .white
    }

    static func chromePillSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(nsColor: .controlBackgroundColor) : .white
    }

    static func chromeBorder(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    static func selectionFill(_ scheme: ColorScheme) -> Color {
        Color.accentColor.opacity(scheme == .dark ? 0.24 : 0.12)
    }

    static func selectionStroke(_ scheme: ColorScheme) -> Color {
        Color.accentColor.opacity(scheme == .dark ? 0.36 : 0.22)
    }
}

struct WindowIdentifying: NSViewRepresentable {
    let token: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView.window)
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.identifier = NSUserInterfaceItemIdentifier(token)
        if token == "FolioMain" {
            window.titlebarSeparatorStyle = .none
        }
    }
}

struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        attach(webView, to: host)
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        attach(webView, to: nsView)
    }

    private func attach(_ webView: WKWebView, to host: NSView) {
        guard webView.superview !== host else { return }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            webView.topAnchor.constraint(equalTo: host.topAnchor),
            webView.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
    }
}

struct StemField: NSViewRepresentable {
    @Binding var text: String
    var stemLength: Int
    var onCommit: () -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator
        field.isBordered = true
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectedRange = NSRange(location: 0, length: min(stemLength, text.count))
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: StemField
        private var finished = false

        init(_ parent: StemField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                guard !finished else { return true }
                finished = true
                parent.onCancel()
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                guard !finished else { return true }
                finished = true
                parent.onCommit()
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !finished else { return }
            finished = true
            parent.onCommit()
        }
    }
}

struct WorkspaceSearchField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onCancel: () -> Void

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.valueChanged(_:))
        field.sendsWholeSearchString = false
        field.sendsSearchStringImmediately = true
        field.focusRingType = .none
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ nsView: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: WorkspaceSearchField

        init(_ parent: WorkspaceSearchField) {
            self.parent = parent
        }

        @MainActor @objc func valueChanged(_ sender: NSSearchField) {
            parent.text = sender.stringValue
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel()
                return true
            }
            return false
        }
    }
}

struct ConflictBanner: View {
    let onSaveAs: () -> Void
    let onLoadDisk: () -> Void
    let onKeepCanvas: () -> Void
    let canLoadDisk: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("This canvas changed on disk.")
                .font(.callout.weight(.medium))
            Spacer()
            Button("Save Canvas As…", action: onSaveAs)
            Button("Load Disk Version", action: onLoadDisk).disabled(!canLoadDisk)
            Button("Keep Canvas Version", action: onKeepCanvas)
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        )
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(10)
    }
}

struct ConditionalTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    let tabs: [FileIdentity]
    let active: FileIdentity?
    let title: (FileIdentity) -> String
    let select: (FileIdentity) -> Void
    let close: (FileIdentity) -> Void
    let detach: (FileIdentity) -> Void

    var body: some View {
        if tabs.count >= 2 {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tabs, id: \.self) { tab in
                            tabButton(tab)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                .background(FolioPalette.pageSurface(colorScheme))
                Divider().opacity(0.5)
            }
        }
    }

    private func tabButton(_ tab: FileIdentity) -> some View {
        let isActive = active == tab
        return HStack(spacing: 6) {
            Button {
                select(tab)
            } label: {
                Text(title(tab))
                    .font(.subheadline.weight(isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            Button {
                close(tab)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.plain)
            .help("Close Tab")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            isActive ? FolioPalette.selectionFill(colorScheme) : Color.clear,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(isActive ? FolioPalette.selectionStroke(colorScheme) : Color.clear)
        )
        .gesture(DragGesture(minimumDistance: 24).onEnded { value in
            if value.translation.height > 36 || abs(value.translation.width) > 80 {
                detach(tab)
            }
        })
        .contextMenu {
            Button("Open in New Window") { detach(tab) }
            Button("Close Tab") { close(tab) }
        }
    }
}
