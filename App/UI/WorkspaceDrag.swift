import AppKit
import SwiftUI

enum WorkspaceDragPasteboard {
    static let itemType = NSPasteboard.PasteboardType("top.hedon.folio.workspace-item")

    static func writer(for url: URL) -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(FolderReveal.canonical(url).path, forType: itemType)
        return item
    }

    static func url(from pasteboard: NSPasteboard) -> URL? {
        guard let path = pasteboard.string(forType: itemType), !path.isEmpty else { return nil }
        return FolderReveal.canonical(URL(fileURLWithPath: path))
    }
}

struct FileCardDragSpec {
    let url: URL
    let title: String
    let subtitle: String
    let thumbnail: NSImage?
    let selected: Bool
    let onOpen: (Bool) -> Void
    let onDragStateChange: (Bool) -> Void
}

/// Native AppKit drag source for file cards in the middle list.
/// Passes hover, right-click, scroll, and accessibility straight through to SwiftUI,
/// handles normal clicks on release, and lifts a translucent replica of the card
/// from the exact cursor grab point via WindowServer's NSDraggingSession.
struct FileCardDragSource: NSViewRepresentable {
    let spec: FileCardDragSpec

    func makeNSView(context _: Context) -> FileCardDragSourceView {
        let view = FileCardDragSourceView()
        view.spec = spec
        return view
    }

    func updateNSView(_ view: FileCardDragSourceView, context _: Context) {
        view.spec = spec
    }
}

final class FileCardDragSourceView: NSView, NSDraggingSource {
    var spec: FileCardDragSpec?
    private var mouseDownEvent: NSEvent?
    private var didStartDrag = false

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent,
              [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type),
              !event.modifierFlags.contains(.control)
        else {
            return nil
        }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let start = mouseDownEvent, let spec else { return }
        let dx = event.locationInWindow.x - start.locationInWindow.x
        let dy = event.locationInWindow.y - start.locationInWindow.y
        guard hypot(dx, dy) >= 4 else { return }

        didStartDrag = true
        spec.onDragStateChange(true)

        let shadowPad = WorkspaceCardDragImage.shadowPad
        let cardSize = bounds.size
        let image = WorkspaceCardDragImage.render(
            spec: spec,
            cardSize: cardSize,
            appearance: effectiveAppearance
        )
        let draggingItem = NSDraggingItem(pasteboardWriter: WorkspaceDragPasteboard.writer(for: spec.url))
        let frame = bounds.insetBy(dx: -shadowPad, dy: -shadowPad)
        draggingItem.setDraggingFrame(frame, contents: image)

        let session = beginDraggingSession(with: [draggingItem], event: start, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .none
    }

    override func mouseUp(with event: NSEvent) {
        let wasDrag = didStartDrag
        mouseDownEvent = nil
        didStartDrag = false
        guard !wasDrag, let spec else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        spec.onOpen(event.modifierFlags.contains(.command))
    }

    func draggingSession(
        _: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_: NSDraggingSession, endedAt _: NSPoint, operation _: NSDragOperation) {
        mouseDownEvent = nil
        didStartDrag = false
        spec?.onDragStateChange(false)
    }
}

private enum WorkspaceCardDragImage {
    static let shadowPad: CGFloat = 14

    static func render(
        spec: FileCardDragSpec,
        cardSize: NSSize,
        appearance: NSAppearance
    ) -> NSImage {
        let width = max(140, cardSize.width)
        let height = max(52, cardSize.height)
        let imageSize = NSSize(width: width + shadowPad * 2, height: height + shadowPad * 2)

        return NSImage(size: imageSize, flipped: false) { _ in
            var ok = false
            appearance.performAsCurrentDrawingAppearance {
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let cardRect = NSRect(x: shadowPad, y: shadowPad, width: width, height: height)
                drawCardSurface(cardRect, selected: spec.selected, isDark: isDark)
                drawThumbnail(spec.thumbnail, in: cardRect, isDark: isDark)
                drawLabels(title: spec.title, subtitle: spec.subtitle, in: cardRect)
                ok = true
            }
            return ok
        }
    }

    private static func drawCardSurface(_ rect: NSRect, selected: Bool, isDark: Bool) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(isDark ? 0.42 : 0.16)
        shadow.shadowOffset = NSSize(width: 0, height: -5)
        shadow.shadowBlurRadius = 12
        shadow.set()

        let shape = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        let fill: NSColor = if selected {
            if isDark {
                (NSColor.controlAccentColor.blended(withFraction: 0.72, of: NSColor(white: 0.16, alpha: 1))
                    ?? NSColor(white: 0.22, alpha: 1))
                    .withAlphaComponent(0.90)
            } else {
                (NSColor.controlAccentColor.blended(withFraction: 0.86, of: .white) ?? .white)
                    .withAlphaComponent(0.92)
            }
        } else if isDark {
            NSColor(white: 0.18, alpha: 0.88)
        } else {
            NSColor(white: 1.0, alpha: 0.90)
        }
        fill.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        let stroke = if selected {
            NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.45 : 0.30)
        } else if isDark {
            NSColor.white.withAlphaComponent(0.16)
        } else {
            NSColor.black.withAlphaComponent(0.10)
        }
        stroke.setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 9.5, yRadius: 9.5)
        border.lineWidth = 0.75
        border.stroke()
    }

    private static func drawThumbnail(_ thumbnail: NSImage?, in cardRect: NSRect, isDark: Bool) {
        let thumbRect = NSRect(x: cardRect.minX + 8, y: cardRect.midY - 19.5, width: 54, height: 39)
        let shape = NSBezierPath(roundedRect: thumbRect, xRadius: 7, yRadius: 7)
        let thumbFill = isDark ? NSColor.white.withAlphaComponent(0.07) : NSColor.white
        thumbFill.setFill()
        shape.fill()

        if let thumbnail, thumbnail.size.width > 0, thumbnail.size.height > 0 {
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            let inset = thumbRect.insetBy(dx: 3, dy: 3)
            let scale = min(inset.width / thumbnail.size.width, inset.height / thumbnail.size.height)
            let drawSize = NSSize(width: thumbnail.size.width * scale, height: thumbnail.size.height * scale)
            let drawRect = NSRect(
                x: inset.midX - drawSize.width / 2,
                y: inset.midY - drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            thumbnail.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
        } else {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.tertiaryLabelColor]))
            let icon = NSImage(systemSymbolName: "scribble.variable", accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
            icon?.draw(in: NSRect(x: thumbRect.midX - 7, y: thumbRect.midY - 7, width: 14, height: 14))
        }

        let thumbStroke = isDark ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.09)
        thumbStroke.setStroke()
        shape.lineWidth = 0.75
        shape.stroke()
    }

    private static func drawLabels(title: String, subtitle: String, in cardRect: NSRect) {
        let textX = cardRect.minX + 8 + 54 + 11
        let textWidth = max(20, cardRect.maxX - textX - 10)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail

        let titleFont = NSFont.systemFont(ofSize: 13, weight: .medium)
        (title as NSString).draw(
            in: NSRect(x: textX, y: cardRect.midY + 1, width: textWidth, height: 18),
            withAttributes: [
                .font: titleFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: style
            ]
        )

        let subFont = NSFont.systemFont(ofSize: 11, weight: .regular)
        (subtitle as NSString).draw(
            in: NSRect(x: textX, y: cardRect.midY - 16, width: textWidth, height: 15),
            withAttributes: [
                .font: subFont,
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: style
            ]
        )
    }
}
