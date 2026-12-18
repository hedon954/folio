import AppKit

@MainActor
final class SidebarItem: NSObject {
    let canonicalPath: String
    var url: URL
    var name: String
    let isRootHeader: Bool
    var children: [SidebarItem] = []
    var fileCount = 0

    init(url: URL, name: String, isRootHeader: Bool) {
        let canonical = URL(fileURLWithPath: FolderReveal.canonical(url).path, isDirectory: true)
        canonicalPath = canonical.path
        self.url = canonical
        self.name = name
        self.isRootHeader = isRootHeader
    }
}

final class SidebarNSOutlineView: NSOutlineView {
    var menuProvider: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let clicked = row(at: point)
        return menuProvider?(clicked)
    }

    override func validateProposedFirstResponder(_ responder: NSResponder, for event: NSEvent?) -> Bool {
        if responder is RenameTextField || responder is NSTextView {
            return true
        }
        return super.validateProposedFirstResponder(responder, for: event)
    }
}

final class GroupHeaderCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarGroupHeader")

    private let titleLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        addSubview(titleLabel)
        textField = titleLabel
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        titleLabel.stringValue = title
        toolTip = title
    }
}

struct SidebarRenameHandlers {
    var onTextChange: (String) -> Void
    var onSelectionChange: (NSRange) -> Void
    var onCommit: () -> Void
    var onCancel: () -> Void
}

final class FolderOutlineCellView: NSTableCellView, NSTextFieldDelegate {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarFolderCell")

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private var renameField: RenameTextField?
    private var renameHandlers: SidebarRenameHandlers?
    private var clickMonitor: Any?
    private var renamingFinished = false
    private var renamingInvalidated = false
    private var didFocusRename = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureViews()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            updateCountAppearance()
        }
    }

    var isEditingRename: Bool {
        renameField?.currentEditor() != nil
    }

    func configure(name: String, fileCount: Int, isRenaming: Bool) {
        titleLabel.stringValue = name
        toolTip = name
        updateFileCount(fileCount)
        titleLabel.isHidden = isRenaming
        if !isRenaming {
            teardownRenameField()
        }
    }

    func updateFileCount(_ count: Int) {
        countLabel.isHidden = count == 0
        countLabel.stringValue = count > 0 ? "\(count)" : ""
        updateCountAppearance()
    }

    func beginRename(text: String, selectedRange: NSRange, handlers: SidebarRenameHandlers) {
        renameHandlers = handlers
        if let existing = renameField {
            if existing.currentEditor() == nil, existing.stringValue != text {
                existing.stringValue = text
                existing.invalidateIntrinsicContentSize()
            }
            focusRenameIfNeeded(existing, range: selectedRange)
            return
        }

        renamingFinished = false
        renamingInvalidated = false
        didFocusRename = false

        let field = RenameTextField(string: text)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.delegate = self
        field.configure(.sidebar)
        field.onWindow = { [weak self, weak field] in
            guard let self, let field else { return }
            focusRenameIfNeeded(field, range: selectedRange)
        }
        field.onDetach = { [weak self, weak field] in
            guard let self else { return }
            if let range = field?.currentEditor()?.selectedRange {
                renameHandlers?.onSelectionChange(range)
            }
            invalidateRename()
        }
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            field.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -6),
            field.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        renameField = field
        titleLabel.isHidden = true
        focusRenameIfNeeded(field, range: selectedRange)
    }

    func teardownRenameField() {
        guard let field = renameField else { return }
        invalidateRename()
        field.abortEditing()
        field.removeFromSuperview()
        renameField = nil
        renameHandlers = nil
        titleLabel.isHidden = false
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        renameHandlers?.onTextChange(field.stringValue)
        field.invalidateIntrinsicContentSize()
    }

    func control(_: NSControl, textView _: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            finishRename(cancel: true)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            finishRename(cancel: false)
            return true
        }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard !renamingFinished, !renamingInvalidated,
              let field = obj.object as? NSTextField,
              field.window != nil
        else { return }
        finishRename(cancel: false)
    }

    private func configureViews() {
        iconView.translatesAutoresizingMaskIntoConstraints = false
        let config = NSImage.SymbolConfiguration(textStyle: .body)
        iconView.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        iconView.imageScaling = .scaleProportionallyDown

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        countLabel.alignment = .right
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(countLabel)
        imageView = iconView
        textField = titleLabel

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -6),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func updateCountAppearance() {
        countLabel.textColor = backgroundStyle == .emphasized
            ? NSColor.white.withAlphaComponent(0.85)
            : .secondaryLabelColor
    }

    private func focusRenameIfNeeded(_ field: RenameTextField, range: NSRange) {
        guard !renamingInvalidated, !didFocusRename, field.window != nil else { return }
        DispatchQueue.main.async { [weak self, weak field] in
            guard let self, let field, !renamingInvalidated, !didFocusRename,
                  let window = field.window,
                  window.makeFirstResponder(field),
                  let editor = field.currentEditor()
            else { return }
            didFocusRename = true
            let length = (field.stringValue as NSString).length
            let loc = min(max(range.location, 0), length)
            let span = min(max(range.length, 0), length - loc)
            editor.selectedRange = NSRange(location: loc, length: span)
            installClickMonitor(for: field)
        }
    }

    private func installClickMonitor(for field: RenameTextField) {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak field] event in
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
        guard !renamingFinished else { return }
        renameHandlers?.onTextChange(text)
        renameField?.window?.makeFirstResponder(nil)
        finishRename(cancel: false)
    }

    private func invalidateRename() {
        renamingInvalidated = true
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
    }

    private func finishRename(cancel: Bool) {
        guard !renamingFinished else { return }
        renamingFinished = true
        invalidateRename()
        let handlers = renameHandlers
        teardownRenameField()
        if cancel {
            handlers?.onCancel()
        } else {
            handlers?.onCommit()
        }
    }
}
