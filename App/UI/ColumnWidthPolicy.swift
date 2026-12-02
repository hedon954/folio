import AppKit
import Foundation

enum ColumnWidthPolicy {
    static let sidebarMin: CGFloat = 204
    static let sidebarMax: CGFloat = 264
    static let listMin: CGFloat = 266
    static let listMax: CGFloat = 320

    typealias TextMeasurer = (_ text: String, _ font: NSFont) -> CGFloat

    static func defaultMeasure(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    static func sidebarWidth(
        roots: [FolderNode],
        measure: TextMeasurer = defaultMeasure
    ) -> CGFloat {
        let bodyFont = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        var widest = sidebarMin

        func visit(_ nodes: [FolderNode], depth: Int) {
            for node in nodes {
                let textWidth = measure(node.name, bodyFont)
                // Sidebar insets + disclosure + folder icon + indent + name + count badge
                let rowWidth = 44 + 34 + CGFloat(depth) * 14 + textWidth + 36
                widest = max(widest, rowWidth)
                if !node.children.isEmpty {
                    visit(node.children, depth: depth + 1)
                }
            }
        }

        if roots.count > 1 {
            let sectionFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            for root in roots {
                widest = max(widest, 36 + measure(root.name, sectionFont))
            }
        }

        for root in roots {
            visit(root.children, depth: 0)
        }

        return clamp(ceil(widest), min: sidebarMin, max: sidebarMax)
    }

    static func listWidth(
        folderName: String?,
        files: [CanvasFile],
        measure: TextMeasurer = defaultMeasure
    ) -> CGFloat {
        let nameFont = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let titleFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
        var widest = listMin

        let headerTitle = folderName ?? "Folio"
        // Header title + horizontal insets + [+ | hide list] toolbar pill clearance
        let headerWidth = 36 + measure(headerTitle, titleFont) + 116
        widest = max(widest, headerWidth)

        for file in files {
            let nameWidth = measure(file.name, nameFont)
            // Card outer/inner padding (38) + thumbnail & gap (58) + name + breathing room (16)
            let cardWidth = 38 + 58 + nameWidth + 16
            widest = max(widest, cardWidth)
        }

        return clamp(ceil(widest), min: listMin, max: listMax)
    }

    private static func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        Swift.min(Swift.max(value, lower), upper)
    }
}
