import AppKit
import Foundation

@MainActor
final class ExcalidrawThumbnailer: ObservableObject {
    @Published private(set) var revision = 0
    private let cache = NSCache<NSString, NSImage>()
    private var runtime: ExcalidrawRuntime?
    private var bridge: ThumbnailBridge?
    private var pageBase: URL?
    private var queue: [(url: URL, key: String)] = []
    private var running = false
    private var waiter: CheckedContinuation<CanvasInbound, Never>?

    func image(for url: URL) -> NSImage? {
        cache.object(forKey: url.path as NSString)
    }

    func configure(pageBase: URL) {
        self.pageBase = pageBase
    }

    func request(_ url: URL) {
        let key = url.path
        guard cache.object(forKey: key as NSString) == nil, !queue.contains(where: { $0.key == key }) else { return }
        queue.append((url, key))
        pump()
    }

    private func pump() {
        guard !running, let next = queue.first, let pageBase else { return }
        running = true
        queue.removeFirst()
        Task {
            let image = await render(url: next.url, pageBase: pageBase)
            if let image {
                cache.setObject(image, forKey: next.key as NSString)
            }
            running = false
            revision += 1
            pump()
        }
    }

    private func render(url: URL, pageBase: URL) async -> NSImage? {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return nil }
        let runtime = ensureRuntime(pageBase: pageBase)
        runtime.send([
            "type": "load",
            "sessionId": "thumbnail",
            "epoch": 1,
            "sceneJson": text,
            "theme": "light",
            "accentColor": "#6965db",
            "libraryItems": "[]"
        ])
        let requestID = UUID().uuidString
        runtime.send([
            "type": "exportRequest",
            "requestId": requestID,
            "format": "png",
            "scope": "all",
            "background": "transparent",
            "theme": "light",
            "embedScene": false
        ])
        let response = await withTimeout(seconds: 8) {
            await withCheckedContinuation { (continuation: CheckedContinuation<CanvasInbound, Never>) in
                self.waiter = continuation
            }
        }
        guard case let .exportResponse(_, _, base64?, _, nil) = response,
              let bytes = Data(base64Encoded: base64),
              let image = NSImage(data: bytes) else { return nil }
        return image
    }

    private func ensureRuntime(pageBase: URL) -> ExcalidrawRuntime {
        if let runtime {
            return runtime
        }
        let runtime = ExcalidrawRuntime()
        let bridge = ThumbnailBridge { [weak self] message in
            guard let self, let waiter else { return }
            self.waiter = nil
            waiter.resume(returning: message)
        }
        self.bridge = bridge
        runtime.delegate = bridge
        runtime.load(page: pageBase.appendingPathComponent("index.html"))
        self.runtime = runtime
        return runtime
    }
}

@MainActor
private final class ThumbnailBridge: CanvasRuntimeDelegate {
    let receive: (CanvasInbound) -> Void
    init(receive: @escaping (CanvasInbound) -> Void) {
        self.receive = receive
    }

    func canvas(_ runtime: ExcalidrawRuntime, didReceive message: CanvasInbound) {
        if case .exportResponse = message {
            receive(message)
        }
    }
}
