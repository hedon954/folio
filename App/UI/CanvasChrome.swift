import AppKit
import SwiftUI

enum FolioChrome {
    static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    static func openWash(_ scheme: ColorScheme) -> Color {
        Color.accentColor.opacity(scheme == .dark ? 0.28 : 0.14)
    }
}

extension View {
    func functionalGlass() -> some View {
        modifier(FunctionalGlassModifier())
    }

    func groupsFunctionalGlass() -> some View {
        modifier(GroupsFunctionalGlass())
    }

    func softScrollEdges() -> some View {
        modifier(SoftScrollEdges())
    }

    func paperSheet() -> some View {
        modifier(PaperSheet())
    }
}

private struct FunctionalGlassModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = FolioChrome.shape
        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay {
                    shape.strokeBorder(
                        Color(nsColor: .separatorColor),
                        lineWidth: contrast == .increased ? 2 : 1
                    )
                }
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(Color(nsColor: .separatorColor).opacity(contrast == .increased ? 1 : 0.65))
                }
        }
    }
}

private struct GroupsFunctionalGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 12) { content }
        } else {
            content
        }
    }
}

private struct PaperSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .clipShape(ConcentricRectangle())
                .padding(8)
        } else {
            content
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(8)
        }
    }
}

private struct SoftScrollEdges: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            content
        }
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
        let identifier = NSUserInterfaceItemIdentifier(token)
        if window.identifier != identifier {
            window.identifier = identifier
        }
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
            Text("This Excalidraw file changed on disk.")
                .font(.callout.weight(.medium))
            Spacer()
            Button("Save Excalidraw As…", action: onSaveAs)
            Button("Load Disk Version", action: onLoadDisk).disabled(!canLoadDisk)
            Button("Keep Excalidraw Version", action: onKeepCanvas)
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.regular)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .functionalGlass()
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
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(tabs, id: \.self) { tab in
                        tabButton(tab)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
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
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .help(title(tab))
            }
            .buttonStyle(.borderless)
            Button {
                close(tab)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close Tab")
            .help("Close Tab")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .background {
            if isActive {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(FolioChrome.openWash(colorScheme))
            }
        }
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
