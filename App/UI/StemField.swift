import AppKit
import SwiftUI

enum StemFieldStyle {
    case card
    case sidebar
}

struct StemField: NSViewRepresentable {
    @Binding var text: String
    @Binding var selectedRange: NSRange
    var style: StemFieldStyle
    var onCommit: () -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> RenameTextField {
        let field = RenameTextField(string: text)
        field.delegate = context.coordinator
        field.configure(style)
        field.onWindow = { [weak field] in
            guard let field else { return }
            context.coordinator.focusIfNeeded(field)
        }
        field.onDetach = { [weak field] in
            if let range = field?.currentEditor()?.selectedRange {
                context.coordinator.remember(range)
            }
            context.coordinator.invalidate()
        }
        return field
    }

    func updateNSView(_ field: RenameTextField, context: Context) {
        context.coordinator.parent = self
        if field.currentEditor() == nil, field.stringValue != text {
            field.stringValue = text
            field.invalidateIntrinsicContentSize()
        }
        context.coordinator.focusIfNeeded(field)
    }

    static func dismantleNSView(_ field: RenameTextField, coordinator: Coordinator) {
        coordinator.invalidate()
        field.abortEditing()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: StemField
        private var finished = false
        private var invalidated = false
        private var didFocus = false
        private var focusScheduled = false
        private weak var field: RenameTextField?
        private var clickMonitor: Any?

        init(_ parent: StemField) {
            self.parent = parent
        }

        func invalidate() {
            invalidated = true
            removeClickMonitor()
        }

        func remember(_ range: NSRange) {
            parent.selectedRange = range
        }

        func focusIfNeeded(_ field: RenameTextField) {
            guard !invalidated, !didFocus, !focusScheduled, field.window != nil else { return }
            focusScheduled = true
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self else { return }
                focusScheduled = false
                guard let field else { return }
                beginEditing(field)
            }
        }

        private func beginEditing(_ field: RenameTextField) {
            guard !invalidated, !didFocus else { return }
            let editor = focusedEditor(of: field)
            guard let editor else { return }
            didFocus = true
            self.field = field
            watchClicksOutside()
            let length = (field.stringValue as NSString).length
            apply(parent.selectedRange, to: editor, length: length)
        }

        private func watchClicksOutside() {
            guard clickMonitor == nil else { return }
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, let field, let window = field.window, event.window === window else {
                    return event
                }
                let point = field.convert(event.locationInWindow, from: nil)
                if !field.bounds.contains(point) {
                    let text = field.stringValue
                    DispatchQueue.main.async { [weak self] in
                        self?.commitClickAway(text)
                    }
                }
                return event
            }
        }

        private func commitClickAway(_ text: String) {
            guard !finished else { return }
            parent.text = text
            field?.window?.makeFirstResponder(nil)
            finish(cancel: false)
        }

        private func removeClickMonitor() {
            guard let clickMonitor else { return }
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }

        private func focusedEditor(of field: RenameTextField) -> NSText? {
            guard let window = field.window, window.makeFirstResponder(field) else { return nil }
            return field.currentEditor()
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
            field.invalidateIntrinsicContentSize()
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                finish(cancel: true)
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                finish(cancel: false)
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !finished, !invalidated, let field = obj.object as? NSTextField, field.window != nil else { return }
            finish(cancel: false)
        }

        private func apply(_ range: NSRange, to editor: NSText, length: Int) {
            let location = min(max(range.location, 0), length)
            let span = min(max(range.length, 0), length - location)
            editor.selectedRange = NSRange(location: location, length: span)
        }

        private func finish(cancel: Bool) {
            guard !finished else { return }
            finished = true
            removeClickMonitor()
            if cancel {
                parent.onCancel()
            } else {
                parent.onCommit()
            }
        }
    }
}

final class RenameTextField: NSTextField {
    var hugsText = false
    var onWindow: (() -> Void)?
    var onDetach: (() -> Void)?

    func configure(_ style: StemFieldStyle) {
        isBordered = true
        isBezeled = true
        bezelStyle = .roundedBezel
        lineBreakMode = .byTruncatingTail
        maximumNumberOfLines = 1
        if let cell = cell as? NSTextFieldCell {
            cell.wraps = false
            cell.isScrollable = true
        }
        switch style {
        case .card:
            font = .systemFont(ofSize: NSFont.systemFontSize)
        case .sidebar:
            hugsText = true
            controlSize = .small
            font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            textColor = .labelColor
            drawsBackground = true
            backgroundColor = .textBackgroundColor
            setContentHuggingPriority(.required, for: .horizontal)
            setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            (cell as? NSTextFieldCell)?.backgroundStyle = .normal
        }
    }

    override var intrinsicContentSize: NSSize {
        guard hugsText else { return super.intrinsicContentSize }
        let drawingFont = font ?? .systemFont(ofSize: NSFont.smallSystemFontSize)
        let textWidth = (stringValue as NSString).size(withAttributes: [.font: drawingFont]).width
        return NSSize(width: min(max(textWidth + 18, 28), 280), height: super.intrinsicContentSize.height)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            onWindow?()
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            onDetach?()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        keepReadableText()
    }

    override func layout() {
        super.layout()
        keepReadableText()
    }

    private func keepReadableText() {
        guard hugsText else { return }
        (cell as? NSTextFieldCell)?.backgroundStyle = .normal
    }
}
