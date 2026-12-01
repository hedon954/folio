import AppKit
import SwiftUI
import WebKit

struct WindowIdentifying: NSViewRepresentable {
    let token: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { view.window?.identifier = NSUserInterfaceItemIdentifier(token) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.window?.identifier = NSUserInterfaceItemIdentifier(token)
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
        init(_ parent: StemField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel()
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            parent.onCommit()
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
            Text("This canvas changed on disk.")
            Spacer()
            Button("Save Canvas As…", action: onSaveAs)
            Button("Load Disk Version", action: onLoadDisk).disabled(!canLoadDisk)
            Button("Keep Canvas Version", action: onKeepCanvas)
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .padding(8)
    }
}

struct ConditionalTabBar: View {
    let tabs: [FileIdentity]
    let active: FileIdentity?
    let title: (FileIdentity) -> String
    let select: (FileIdentity) -> Void
    let close: (FileIdentity) -> Void
    let detach: (FileIdentity) -> Void

    var body: some View {
        if tabs.count >= 2 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tabs, id: \.self) { tab in
                        tabButton(tab)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .background(.bar)
        }
    }

    private func tabButton(_ tab: FileIdentity) -> some View {
        HStack(spacing: 4) {
            Text(title(tab)).lineLimit(1)
            Button {
                close(tab)
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Close Tab")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(active == tab ? Color.accentColor.opacity(0.2) : Color.clear, in: Capsule())
        .onTapGesture { select(tab) }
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
