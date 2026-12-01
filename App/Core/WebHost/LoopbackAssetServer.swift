import Foundation
import Network

final class LoopbackAssetServer: @unchecked Sendable {
    let token: String
    private let root: URL
    private let queue = DispatchQueue(label: "folio.assets")
    private var listener: NWListener?
    private let lock = NSLock()
    private var port: UInt16 = 0

    init(root: URL, token: String = UUID().uuidString.replacingOccurrences(of: "-", with: "")) {
        self.root = root
        self.token = token
    }

    func baseURL() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        guard port != 0 else { return nil }
        return URL(string: "http://127.0.0.1:\(port)/\(token)/")
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            self?.serve(connection)
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed:
                ready.signal()
            default:
                break
            }
        }
        listener.start(queue: queue)
        ready.wait()
        guard let rawPort = listener.port?.rawValue, rawPort != 0 else {
            listener.cancel()
            throw FolioError.assetUnavailable
        }
        lock.lock()
        port = rawPort
        self.listener = listener
        lock.unlock()
    }

    func stop() {
        lock.lock()
        listener?.cancel()
        listener = nil
        port = 0
        lock.unlock()
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, _ in
            guard let self else { return }
            var next = buffer
            if let data {
                next.append(data)
            }
            if let headerEnd = next.range(of: Data("\r\n\r\n".utf8)) {
                let head = next.subdata(in: next.startIndex ..< headerEnd.lowerBound)
                let request = String(data: head, encoding: .utf8) ?? ""
                let response = response(for: request)
                connection.send(content: response, completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            if isComplete {
                connection.cancel()
                return
            }
            receive(connection, buffer: next)
        }
    }

    private func response(for request: String) -> Data {
        let line = request.split(separator: "\r\n").first.map(String.init) ?? ""
        let parts = line.split(separator: " ")
        guard parts.count >= 2 else { return HTTPBytes.respond(status: 400, body: Data(), mime: "text/plain") }
        switch AssetRequestPolicy.decide(method: String(parts[0]), path: String(parts[1]), token: token) {
        case .forbidden:
            return HTTPBytes.respond(status: 403, body: Data("forbidden".utf8), mime: "text/plain")
        case let .allow(relativePath):
            return fileResponse(relativePath: relativePath, headOnly: parts[0].uppercased() == "HEAD")
        }
    }

    private func fileResponse(relativePath: String, headOnly: Bool) -> Data {
        let file = root.appendingPathComponent(relativePath)
        let rootPath = root.standardizedFileURL.path
        let filePath = file.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath), let data = try? Data(contentsOf: file) else {
            return HTTPBytes.respond(status: 404, body: Data("missing".utf8), mime: "text/plain")
        }
        return HTTPBytes.respond(status: 200, body: headOnly ? Data() : data, mime: mimeType(for: file))
    }

    private func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "html":
            "text/html; charset=utf-8"
        case "js":
            "text/javascript; charset=utf-8"
        case "css":
            "text/css; charset=utf-8"
        case "svg":
            "image/svg+xml"
        case "png":
            "image/png"
        case "woff2":
            "font/woff2"
        case "json":
            "application/json"
        default:
            "application/octet-stream"
        }
    }
}

enum HTTPBytes {
    static func respond(status: Int, body: Data, mime: String) -> Data {
        let reason = status == 200 ? "OK" : status == 403 ? "Forbidden" : status == 404 ? "Not Found" : "Error"
        let header = """
        HTTP/1.1 \(status) \(reason)\r
        Content-Type: \(mime)\r
        Content-Length: \(body.count)\r
        Content-Security-Policy: \(AssetRequestPolicy.contentSecurityPolicy)\r
        Cache-Control: no-store\r
        Connection: close\r
        \r

        """
        var data = Data(header.utf8)
        data.append(body)
        return data
    }
}
