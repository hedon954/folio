import AppKit
import Foundation

@MainActor
final class ExcalidrawThumbnailer: ObservableObject {
    @Published private(set) var revision = 0
    private let cache = NSCache<NSString, NSImage>()
    private var emptyKeys: Set<String> = []
    private var runtime: ExcalidrawRuntime?
    private var bridge: ThumbnailBridge?
    private var pageBase: URL?
    private var runtimeReady = false
    private var queue: [(url: URL, key: String)] = []
    private var running = false
    private var epoch: Int64 = 0
    private var readyWaiter: CheckedContinuation<Bool, Never>?
    private var loadedWaiter: CheckedContinuation<Bool, Never>?
    private var exportWaiter: CheckedContinuation<CanvasInbound, Never>?

    func image(for url: URL) -> NSImage? {
        cache.object(forKey: url.path as NSString)
    }

    func configure(pageBase: URL) {
        self.pageBase = pageBase
        pump()
    }

    func invalidate(_ url: URL) {
        let key = url.path
        cache.removeObject(forKey: key as NSString)
        emptyKeys.remove(key)
        request(url)
    }

    func request(_ url: URL) {
        let key = url.path
        guard cache.object(forKey: key as NSString) == nil,
              !emptyKeys.contains(key),
              !queue.contains(where: { $0.key == key }) else { return }
        queue.append((url, key))
        pump()
    }

    private func pump() {
        guard !running, let next = queue.first, let pageBase else { return }
        running = true
        queue.removeFirst()
        Task {
            let outcome = await render(url: next.url, pageBase: pageBase)
            switch outcome {
            case let .image(image):
                cache.setObject(image, forKey: next.key as NSString)
            case .empty:
                emptyKeys.insert(next.key)
            case .failed:
                break
            }
            running = false
            revision += 1
            pump()
        }
    }

    private enum RenderOutcome {
        case image(NSImage)
        case empty
        case failed
    }

    private func render(url: URL, pageBase: URL) async -> RenderOutcome {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return .failed }
        let runtime = ensureRuntime(pageBase: pageBase)
        if !runtimeReady {
            _ = await withTimeout(seconds: 8) {
                await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                    if self.runtimeReady {
                        continuation.resume(returning: true)
                    } else {
                        self.readyWaiter = continuation
                    }
                }
            }
        }
        guard runtimeReady else { return .failed }
        epoch += 1
        runtime.send([
            "type": "load",
            "sessionId": "thumbnail",
            "epoch": epoch,
            "sceneJson": text,
            "theme": "light",
            "accentColor": "#6965db",
            "libraryItems": "[]"
        ])
        let loaded = await withTimeout(seconds: 5) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                self.loadedWaiter = continuation
            }
        }
        guard loaded == true else { return .failed }
        let requestID = UUID().uuidString
        runtime.send([
            "type": "exportRequest",
            "requestId": requestID,
            "format": "png",
            "scope": "all",
            "background": "canvas",
            "theme": "light",
            "embedScene": false
        ])
        let response = await withTimeout(seconds: 8) {
            await withCheckedContinuation { (continuation: CheckedContinuation<CanvasInbound, Never>) in
                self.exportWaiter = continuation
            }
        }
        guard case let .exportResponse(_, _, base64, count, error) = response else { return .failed }
        if count == 0 {
            return .empty
        }
        guard error == nil, let base64, let bytes = Data(base64Encoded: base64), let image = NSImage(data: bytes) else {
            return .failed
        }
        return .image(image)
    }

    private func ensureRuntime(pageBase: URL) -> ExcalidrawRuntime {
        if let runtime {
            return runtime
        }
        let runtime = ExcalidrawRuntime()
        let bridge = ThumbnailBridge { [weak self] message in
            guard let self else { return }
            switch message {
            case .ready:
                runtimeReady = true
                let waiter = readyWaiter
                readyWaiter = nil
                waiter?.resume(returning: true)
            case .loaded:
                let waiter = loadedWaiter
                loadedWaiter = nil
                waiter?.resume(returning: true)
            case .exportResponse:
                let waiter = exportWaiter
                exportWaiter = nil
                waiter?.resume(returning: message)
            default:
                break
            }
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
        receive(message)
    }
}
