import Foundation

enum UpdateDownloadRoute: Equatable, Sendable {
    case httpProxy(host: String, port: Int)
    case socksProxy(host: String, port: Int)
    case direct
}

enum UpdateDownloadPlan {
    /// Proxies reported for `url`, in the system order, followed by a direct connection when the list has none.
    /// An HTTP or HTTPS proxy is tried before SOCKS: a local SOCKS listener can fail the TLS handshake to a GitHub
    /// release host while the HTTP proxy on the same port succeeds.
    static func routes(for url: URL) -> [UpdateDownloadRoute] {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() else { return [.direct] }
        let listed = CFNetworkCopyProxiesForURL(url as CFURL, settings).takeRetainedValue() as NSArray
        let proxies: [[String: Any]] = listed.compactMap { item in
            guard let dictionary = item as? NSDictionary else { return nil }
            var proxy: [String: Any] = [:]
            for (key, value) in dictionary {
                guard let key = key as? String else { continue }
                proxy[key] = value
            }
            return proxy
        }
        return routes(from: proxies)
    }

    static func routes(from proxies: [[String: Any]]) -> [UpdateDownloadRoute] {
        var routes: [UpdateDownloadRoute] = []
        for proxy in proxies {
            guard let type = proxy[kCFProxyTypeKey as String] as? String else { continue }
            if type == kCFProxyTypeNone as String {
                routes.append(.direct)
            } else if type == kCFProxyTypeHTTP as String || type == kCFProxyTypeHTTPS as String {
                if let endpoint = endpoint(in: proxy) {
                    routes.append(.httpProxy(host: endpoint.host, port: endpoint.port))
                }
            } else if type == kCFProxyTypeSOCKS as String, let endpoint = endpoint(in: proxy) {
                routes.append(.socksProxy(host: endpoint.host, port: endpoint.port))
            }
        }
        if !routes.contains(.direct) {
            routes.append(.direct)
        }
        var unique: [UpdateDownloadRoute] = []
        for route in routes where !unique.contains(route) {
            unique.append(route)
        }
        return unique
    }

    static func acceptsReleaseURL(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com" || host == "www.github.com" || host.hasSuffix(".githubusercontent.com")
    }

    static func configuration(for route: UpdateDownloadRoute) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 15 * 60
        configuration.waitsForConnectivity = false
        switch route {
        case let .httpProxy(host, port):
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 1,
                kCFNetworkProxiesHTTPProxy as String: host,
                kCFNetworkProxiesHTTPPort as String: port,
                kCFNetworkProxiesHTTPSEnable as String: 1,
                kCFNetworkProxiesHTTPSProxy as String: host,
                kCFNetworkProxiesHTTPSPort as String: port,
                kCFNetworkProxiesSOCKSEnable as String: 0
            ]
        case let .socksProxy(host, port):
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 0,
                kCFNetworkProxiesHTTPSEnable as String: 0,
                kCFNetworkProxiesSOCKSEnable as String: 1,
                kCFNetworkProxiesSOCKSProxy as String: host,
                kCFNetworkProxiesSOCKSPort as String: port
            ]
        case .direct:
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 0,
                kCFNetworkProxiesHTTPSEnable as String: 0,
                kCFNetworkProxiesSOCKSEnable as String: 0
            ]
        }
        return configuration
    }

    private static func endpoint(in proxy: [String: Any]) -> (host: String, port: Int)? {
        guard let host = proxy[kCFProxyHostNameKey as String] as? String else { return nil }
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let port = portNumber(proxy[kCFProxyPortNumberKey as String]), (1 ... 65535).contains(port) else {
            return nil
        }
        return (trimmed, port)
    }

    private static func portNumber(_ value: Any?) -> Int? {
        switch value {
        case let port as Int: port
        case let port as UInt: Int(port)
        case let port as NSNumber: port.intValue
        default: nil
        }
    }
}

enum UpdateDownloader {
    static func fetch(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        var lastFailure: Error = InstallFailure.download
        for route in UpdateDownloadPlan.routes(for: url) {
            try Task.checkCancellation()
            progress(0)
            do {
                return try await AssetTransfer.fetch(url, route: route, progress: progress)
            } catch is CancellationError {
                throw CancellationError()
            } catch let failure as RouteFailure {
                lastFailure = failure.underlying
            }
        }
        throw lastFailure
    }
}

private struct RouteFailure: Error {
    var underlying: Error
}

private final class AssetTransfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let route: UpdateDownloadRoute
    private let destination: URL
    private let progress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var cancelled = false

    static func fetch(
        _ url: URL, route: UpdateDownloadRoute, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let transfer = AssetTransfer(url: url, route: route, progress: progress)
        return try await withTaskCancellationHandler {
            try await transfer.run()
        } onCancel: {
            transfer.cancel()
        }
    }

    private init(url: URL, route: UpdateDownloadRoute, progress: @escaping @Sendable (Double) -> Void) {
        self.url = url
        self.route = route
        self.progress = progress
        destination = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString + ".dmg")
        super.init()
    }

    private func run() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            self.continuation = continuation
            let alreadyCancelled = cancelled
            lock.unlock()
            guard !alreadyCancelled else {
                finish(.failure(CancellationError()))
                return
            }
            let session = URLSession(
                configuration: UpdateDownloadPlan.configuration(for: route), delegate: self, delegateQueue: nil
            )
            let task = session.downloadTask(with: url)
            lock.lock()
            self.session = session
            self.task = task
            let cancelNow = cancelled
            lock.unlock()
            if cancelNow {
                task.cancel()
            } else {
                task.resume()
            }
        }
    }

    private func cancel() {
        lock.lock()
        cancelled = true
        let task = task
        lock.unlock()
        task?.cancel()
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }

    func urlSession(
        _: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {
        let response = downloadTask.response as? HTTPURLResponse
        let finalURL = response?.url ?? downloadTask.currentRequest?.url ?? url
        do {
            let manager = FileManager.default
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.moveItem(at: location, to: destination)
        } catch {
            finish(.failure(error))
            return
        }
        guard let response else {
            try? FileManager.default.removeItem(at: destination)
            finish(.failure(RouteFailure(underlying: InstallFailure.download)))
            return
        }
        let status = response.statusCode
        guard UpdateDownloadPlan.acceptsReleaseURL(finalURL) else {
            try? FileManager.default.removeItem(at: destination)
            finish(.failure(RouteFailure(underlying: InstallFailure.download)))
            return
        }
        guard (200 ... 299).contains(status) else {
            try? FileManager.default.removeItem(at: destination)
            if (500 ... 599).contains(status) {
                finish(.failure(RouteFailure(underlying: InstallFailure.download)))
            } else {
                finish(.failure(InstallFailure.download))
            }
            return
        }
        finish(.success(destination))
    }

    func urlSession(
        _: URLSession, downloadTask _: URLSessionDownloadTask, didWriteData _: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progress(min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    }

    func urlSession(_ session: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            try? FileManager.default.removeItem(at: destination)
            if (error as? URLError)?.code == .cancelled {
                finish(.failure(CancellationError()))
            } else {
                finish(.failure(RouteFailure(underlying: error)))
            }
        }
        session.finishTasksAndInvalidate()
    }
}
