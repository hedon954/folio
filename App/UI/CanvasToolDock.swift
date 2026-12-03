import AppKit
import SwiftUI

enum CanvasTool: String, CaseIterable, Identifiable {
    case hand
    case selection
    case rectangle
    case diamond
    case ellipse
    case arrow
    case line
    case freedraw
    case text
    case image
    case eraser
    case frame
    case laser

    var id: String {
        rawValue
    }

    static let dockTools: [CanvasTool] = [
        .hand, .selection, .rectangle, .diamond, .ellipse,
        .arrow, .line, .freedraw, .text, .image, .eraser
    ]

    var systemImage: String {
        switch self {
        case .hand: "hand.raised"
        case .selection: "cursorarrow"
        case .rectangle: "rectangle"
        case .diamond: "diamond"
        case .ellipse: "circle"
        case .arrow: "arrow.right"
        case .line: "minus"
        case .freedraw: "pencil"
        case .text: "textformat"
        case .image: "photo"
        case .eraser: "eraser"
        case .frame: "square.dashed"
        case .laser: "wand.and.rays"
        }
    }

    var shortcutBadge: String? {
        switch self {
        case .hand: nil
        case .selection: "1"
        case .rectangle: "2"
        case .diamond: "3"
        case .ellipse: "4"
        case .arrow: "5"
        case .line: "6"
        case .freedraw: "7"
        case .text: "8"
        case .image: "9"
        case .eraser: "0"
        case .frame: "F"
        case .laser: "K"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .hand: "Hand (H)"
        case .selection: "Selection (V / 1)"
        case .rectangle: "Rectangle (R / 2)"
        case .diamond: "Diamond (D / 3)"
        case .ellipse: "Ellipse (O / 4)"
        case .arrow: "Arrow (A / 5)"
        case .line: "Line (L / 6)"
        case .freedraw: "Draw (P / 7)"
        case .text: "Text (T / 8)"
        case .image: "Insert Image (9)"
        case .eraser: "Eraser (E / 0)"
        case .frame: "Frame (F)"
        case .laser: "Laser Pointer (K)"
        }
    }
}

struct CanvasToolDock: View {
    @ObservedObject var session: DocumentSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredTool: String?

    var body: some View {
        HStack(spacing: 3) {
            lockButton
            Divider()
                .frame(height: 16)
                .padding(.horizontal, 4)
            ForEach(CanvasTool.dockTools) { tool in
                toolButton(tool)
            }
            Divider()
                .frame(height: 16)
                .padding(.horizontal, 4)
            extraToolsMenu
        }
        .padding(.horizontal, 6)
        .frame(height: 36)
    }

    private var lockButton: some View {
        let locked = session.toolLocked
        let hovered = hoveredTool == "lock"
        return Button {
            session.toggleToolLock()
        } label: {
            Image(systemName: locked ? "lock.fill" : "lock.open")
                .font(.system(size: 12.5, weight: locked ? .medium : .light))
                .foregroundStyle(locked ? Color.accentColor : Color.primary.opacity(0.78))
                .frame(width: 32, height: 32)
                .background(tileBackground(active: locked, hovered: hovered))
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hoveredTool = $0 ? "lock" : (hoveredTool == "lock" ? nil : hoveredTool) }
        .help("Keep Selected Tool Active (Q)")
        .accessibilityLabel("Keep Selected Tool Active")
    }

    private func toolButton(_ tool: CanvasTool) -> some View {
        let active = session.activeTool == tool
        let hovered = hoveredTool == tool.rawValue
        return Button {
            session.selectTool(tool)
        } label: {
            ZStack {
                toolGlyph(tool, active: active)
                    .offset(x: tool.shortcutBadge == nil ? 0 : -1.5, y: tool.shortcutBadge == nil ? 0 : -1)
                if let badge = tool.shortcutBadge {
                    Text(badge)
                        .font(.system(size: 8, weight: active ? .semibold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(active ? Color.accentColor : Color.secondary.opacity(0.7))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 3.5)
                        .padding(.bottom, 2.5)
                }
            }
            .frame(width: 34, height: 32)
            .background(tileBackground(active: active, hovered: hovered))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hoveredTool = $0 ? tool.rawValue : (hoveredTool == tool.rawValue ? nil : hoveredTool) }
        .help(tool.title)
        .accessibilityLabel(tool.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder
    private func toolGlyph(_ tool: CanvasTool, active: Bool) -> some View {
        let color = active ? Color.accentColor : Color.primary.opacity(0.84)
        if tool == .text {
            Text("A")
                .font(.system(size: 14, weight: active ? .medium : .light, design: .serif))
                .foregroundStyle(color)
        } else {
            Image(systemName: tool.systemImage)
                .font(.system(size: 13, weight: active ? .medium : .light))
                .foregroundStyle(color)
        }
    }

    private var extraToolsMenu: some View {
        let isExtraActive = session.activeTool == .frame || session.activeTool == .laser
        let hovered = hoveredTool == "extra"
        return Menu {
            Button {
                session.selectTool(.frame)
            } label: {
                Label("Frame", systemImage: CanvasTool.frame.systemImage)
            }
            Button {
                session.selectTool(.laser)
            } label: {
                Label("Laser Pointer", systemImage: CanvasTool.laser.systemImage)
            }
            Divider()
            Button {
                session.command("toggleGrid")
            } label: {
                Label("Toggle Grid", systemImage: "grid")
            }
            Button {
                session.command("findOnCanvas")
            } label: {
                Label("Find on Canvas", systemImage: "text.magnifyingglass")
            }
            Divider()
            Button(role: .destructive) {
                session.command("clearCanvas")
            } label: {
                Label("Clear Canvas", systemImage: "trash")
            }
        } label: {
            Group {
                if isExtraActive {
                    Image(systemName: session.activeTool.systemImage)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Image(nsImage: ExcalidrawShapesIcon.templateImage)
                        .renderingMode(.template)
                        .foregroundStyle(Color.primary.opacity(0.78))
                }
            }
            .frame(width: 32, height: 32)
            .background(tileBackground(active: isExtraActive, hovered: hovered))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hoveredTool = $0 ? "extra" : (hoveredTool == "extra" ? nil : hoveredTool) }
        .help("More Drawing Tools")
    }

    @ViewBuilder
    private func tileBackground(active: Bool, hovered: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if active {
            shape
                .fill(FolioChrome.openWash(colorScheme))
                .overlay {
                    shape.strokeBorder(FolioChrome.openStroke(colorScheme), lineWidth: 0.5)
                }
        } else if hovered {
            shape.fill(FolioChrome.hoverWash(colorScheme))
        }
    }
}

private enum ExcalidrawShapesIcon {
    static let templateImage: NSImage = {
        let size = NSSize(width: 14, height: 14)
        let image = NSImage(size: size, flipped: true) { rect in
            NSColor.labelColor.setStroke()
            let width = rect.width
            let height = rect.height

            let triangle = NSBezierPath()
            triangle.lineWidth = 1.2
            triangle.lineCapStyle = .round
            triangle.lineJoinStyle = .round
            triangle.move(to: NSPoint(x: width * 0.50, y: height * 0.12))
            triangle.line(to: NSPoint(x: width * 0.72, y: height * 0.46))
            triangle.line(to: NSPoint(x: width * 0.28, y: height * 0.46))
            triangle.close()
            triangle.stroke()

            let circle = NSBezierPath(
                ovalIn: NSRect(x: width * 0.10, y: height * 0.56, width: width * 0.34, height: height * 0.34)
            )
            circle.lineWidth = 1.2
            circle.stroke()

            let square = NSBezierPath(
                roundedRect: NSRect(x: width * 0.56, y: height * 0.56, width: width * 0.34, height: height * 0.34),
                xRadius: 1.1,
                yRadius: 1.1
            )
            square.lineWidth = 1.2
            square.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
