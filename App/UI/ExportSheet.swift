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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Export")
                        .font(.headline)
                    Text(session.url.deletingPathExtension().lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 8)

            Form {
                Section("Appearance") {
                    Picker("Background", selection: $options.background) {
                        Text("Transparent").tag("transparent")
                        Text("Keep Excalidraw background").tag("canvas")
                    }
                    Picker("Theme", selection: $options.theme) {
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                        Text("Match Excalidraw").tag("current")
                    }
                }
                Section("Scene Data") {
                    Toggle("Embed scene", isOn: $options.embedScene)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            if let notice {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(notice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }

            HStack(spacing: 8) {
                Button("Cancel", role: .cancel, action: onDismiss)
                    .glassButton()
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    Task { await export(format: "svg", copy: true) }
                } label: {
                    Label("Copy SVG", systemImage: "doc.on.clipboard")
                }
                .glassButton()
                Button {
                    Task { await export(format: "png", copy: true) }
                } label: {
                    Label("Copy PNG", systemImage: "doc.on.clipboard")
                }
                .glassButton()
                Button {
                    Task { await export(format: "svg", copy: false) }
                } label: {
                    Label("Export SVG", systemImage: "square.and.arrow.down")
                }
                .glassButton()
                Button {
                    Task { await export(format: "png", copy: false) }
                } label: {
                    Label("Export PNG", systemImage: "square.and.arrow.down")
                }
                .prominentGlassButton()
            }
            .disabled(busy)
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 18)
        }
        .frame(width: 580)
    }

    private func export(format: String, copy: Bool) async {
        busy = true
        defer { busy = false }
        guard let message = await session.export(
            format: format,
            scope: "auto",
            background: options.background,
            theme: options.theme,
            embedScene: options.embedScene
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
