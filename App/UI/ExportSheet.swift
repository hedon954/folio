import AppKit
import SwiftUI

struct ExportOptions {
    var background = "transparent"
    var theme = "current"
    var embedScene = false
}

struct ExportSheet: View {
    @ObservedObject var session: DocumentSession
    let onDismiss: () -> Void
    @State private var options = ExportOptions()
    @State private var busy = false
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export").font(.title2)
            Picker("Background", selection: $options.background) {
                Text("Transparent").tag("transparent")
                Text("Keep canvas background").tag("canvas")
            }
            Picker("Theme", selection: $options.theme) {
                Text("Light").tag("light")
                Text("Dark").tag("dark")
                Text("Match canvas").tag("current")
            }
            Toggle("Embed scene", isOn: $options.embedScene)
            if let notice {
                Text(notice).foregroundStyle(.secondary)
            }
            HStack {
                Button("Export SVG") { Task { await export(format: "svg", copy: false) } }
                Button("Copy SVG") { Task { await export(format: "svg", copy: true) } }
                Button("Export PNG") { Task { await export(format: "png", copy: false) } }
                Button("Copy PNG") { Task { await export(format: "png", copy: true) } }
                Spacer()
                Button("Cancel", action: onDismiss)
            }
            .disabled(busy)
        }
        .padding(20)
        .frame(width: 560)
    }

    private func export(format: String, copy: Bool) async {
        busy = true
        defer { busy = false }
        guard let message = await session.export(
            format: format,
            scope: "auto",
            background: options.background,
            theme: options.theme,
            embedScene: options.embedScene && format == "svg"
        ) else {
            notice = String(localized: "The drawing engine did not respond.")
            return
        }
        guard case let .exportResponse(_, svg, base64, count, error) = message else { return }
        if let error {
            notice = error
            return
        }
        if count == 0 {
            notice = String(localized: "There is nothing to export.")
            return
        }
        if copy {
            writePasteboard(format: format, svg: svg, base64: base64)
            notice = String(localized: "Copied.")
            return
        }
        guard let data = fileData(format: format, svg: svg, base64: base64) else { return }
        save(data: data, format: format)
    }

    private func writePasteboard(format: String, svg: String?, base64: String?) {
        let board = NSPasteboard.general
        board.clearContents()
        if format == "svg", let svg {
            board.setString(svg, forType: .string)
        } else if let base64, let data = Data(base64Encoded: base64) {
            board.setData(data, forType: .png)
        }
    }

    private func fileData(format: String, svg: String?, base64: String?) -> Data? {
        if format == "svg" {
            return svg?.data(using: .utf8)
        }
        return base64.flatMap { Data(base64Encoded: $0) }
    }

    private func save(data: Data, format: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = session.url.deletingPathExtension().lastPathComponent + (format == "svg" ? ".svg" : ".png")
        let defaults = AppLocations.preferences
        if let path = defaults.string(forKey: "lastExportDirectory") {
            panel.directoryURL = URL(fileURLWithPath: path, isDirectory: true)
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try AtomicFileWriter.write(data, to: url)
            defaults.set(url.deletingLastPathComponent().path, forKey: "lastExportDirectory")
            notice = String(localized: "Saved \(url.lastPathComponent).")
            offerCopy(of: url)
        } catch {
            notice = error.localizedDescription
        }
    }

    private func offerCopy(of url: URL) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Export saved")
        alert.addButton(withTitle: String(localized: "Copy Path"))
        alert.addButton(withTitle: String(localized: "Copy Markdown"))
        alert.addButton(withTitle: String(localized: "Done"))
        let response = alert.runModal()
        let board = NSPasteboard.general
        board.clearContents()
        if response == .alertFirstButtonReturn {
            board.setString(url.path, forType: .string)
        } else if response == .alertSecondButtonReturn {
            board.setString("![](\(url.lastPathComponent))", forType: .string)
        }
    }
}
