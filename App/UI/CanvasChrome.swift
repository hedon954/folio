import AppKit
import SwiftUI

enum FolioChrome {
    static let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    static func openWash(_ scheme: ColorScheme) -> Color {
        Color.accentColor.opacity(scheme == .dark ? 0.24 : 0.13)
    }

    static func openStroke(_ scheme: ColorScheme) -> Color {
        Color.accentColor.opacity(scheme == .dark ? 0.36 : 0.24)
    }

    static func hoverWash(_ scheme: ColorScheme) -> Color {
        Color.primary.opacity(scheme == .dark ? 0.08 : 0.05)
    }
}

extension View {
    func functionalGlass(interactive: Bool = false) -> some View {
        modifier(FunctionalGlassModifier(shape: FolioChrome.shape, interactive: interactive))
    }

    func capsuleGlass(interactive: Bool = false) -> some View {
        modifier(FunctionalGlassModifier(shape: Capsule(), interactive: interactive))
    }

    func groupsFunctionalGlass(spacing: CGFloat = 12) -> some View {
        modifier(GroupsFunctionalGlass(spacing: spacing))
    }

    func softScrollEdges() -> some View {
        modifier(SoftScrollEdges())
    }

    func glassButton() -> some View {
        modifier(GlassButtonModifier(prominent: false))
    }

    func prominentGlassButton() -> some View {
        modifier(GlassButtonModifier(prominent: true))
    }
}

private struct FunctionalGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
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
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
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
    let spacing: CGFloat

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

private struct SoftScrollEdges: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.scrollEdgeEffectStyle(.automatic, for: .all)
        } else {
            content
        }
    }
}

private struct GlassButtonModifier: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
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
        context.coordinator.attach(field: field)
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

    static func dismantleNSView(_ nsView: NSSearchField, coordinator: Coordinator) {
        coordinator.detach()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: WorkspaceSearchField
        private weak var field: NSSearchField?
        private var clickMonitor: Any?

        init(_ parent: WorkspaceSearchField) {
            self.parent = parent
        }

        func attach(field: NSSearchField) {
            self.field = field
            guard clickMonitor == nil else { return }
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, let field = self.field, let window = field.window, event.window === window else {
                    return event
                }
                let pointInField = field.convert(event.locationInWindow, from: nil)
                if !field.bounds.contains(pointInField),
                   field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    DispatchQueue.main.async { [weak self] in
                        self?.parent.onCancel()
                    }
                }
                return event
            }
        }

        func detach() {
            if let monitor = clickMonitor {
                NSEvent.removeMonitor(monitor)
                clickMonitor = nil
            }
        }

        @objc func valueChanged(_ sender: NSSearchField) {
            parent.text = sender.stringValue
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard let field = obj.object as? NSSearchField else { return }
            if field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parent.onCancel()
            }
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
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("This Excalidraw file changed on disk.")
                .font(.callout.weight(.medium))
            Spacer(minLength: 12)
            Button("Save Excalidraw As…", action: onSaveAs)
                .glassButton()
            Button("Load Disk Version", action: onLoadDisk)
                .glassButton()
                .disabled(!canLoadDisk)
            Button("Keep Excalidraw Version", action: onKeepCanvas)
                .prominentGlassButton()
        }
        .controlSize(.regular)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .functionalGlass()
    }
}

struct ConditionalTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredTab: FileIdentity?
    let tabs: [FileIdentity]
    let active: FileIdentity?
    let title: (FileIdentity) -> String
    let select: (FileIdentity) -> Void
    let close: (FileIdentity) -> Void
    let detach: (FileIdentity) -> Void

    var body: some View {
        if tabs.count >= 2 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(tabs, id: \.self) { tab in
                        tabButton(tab)
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
            }
            .fixedSize(horizontal: false, vertical: true)
            .capsuleGlass()
        }
    }

    private func tabButton(_ tab: FileIdentity) -> some View {
        let isActive = active == tab
        let isHovered = hoveredTab == tab
        return HStack(spacing: 5) {
            Button {
                select(tab)
            } label: {
                Text(title(tab))
                    .font(.subheadline.weight(isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(1)
                    .help(title(tab))
            }
            .buttonStyle(.borderless)
            Button {
                close(tab)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Circle())
            }
            .buttonStyle(.borderless)
            .opacity(isActive || isHovered ? 1 : 0.45)
            .accessibilityLabel("Close Tab")
            .help("Close Tab")
        }
        .padding(.leading, 11)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .background { tabBackground(isActive: isActive, isHovered: isHovered) }
        .onHover { hovering in
            hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
        .gesture(DragGesture(minimumDistance: 24).onEnded { value in
            if value.translation.height > 36 || abs(value.translation.width) > 80 {
                detach(tab)
            }
        })
        .contextMenu { tabContextMenu(tab) }
    }

    @ViewBuilder
    private func tabBackground(isActive: Bool, isHovered: Bool) -> some View {
        if isActive {
            Capsule()
                .fill(FolioChrome.openWash(colorScheme))
                .overlay {
                    Capsule().strokeBorder(FolioChrome.openStroke(colorScheme), lineWidth: 0.5)
                }
        } else if isHovered {
            Capsule()
                .fill(FolioChrome.hoverWash(colorScheme))
        }
    }

    @ViewBuilder
    private func tabContextMenu(_ tab: FileIdentity) -> some View {
        Button {
            detach(tab)
        } label: {
            Label("Open in New Window", systemImage: "macwindow.badge.plus")
        }
        Button {
            close(tab)
        } label: {
            Label("Close Tab", systemImage: "xmark")
        }
    }
}
