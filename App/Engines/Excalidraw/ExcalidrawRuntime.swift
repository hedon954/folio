import AppKit
import WebKit

enum CanvasInbound: Equatable {
    case ready
    case loaded
    case dirty
    case change(String)
    case flushed(requestID: String, sceneJSON: String, isDirty: Bool)
    case exportResponse(requestID: String, svg: String?, base64: String?, elementCount: Int, error: String?)
    case failed(String)
}

@MainActor
protocol CanvasRuntimeDelegate: AnyObject {
    func canvas(_ runtime: ExcalidrawRuntime, didReceive message: CanvasInbound)
}

@MainActor
final class ExcalidrawRuntime: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    let view: WKWebView
    weak var delegate: CanvasRuntimeDelegate?
    private let bridge = WeakScriptMessageHandler()
    private var pageReady = false
    private var pendingScripts: [String] = []

    override init() {
        let configuration = WKWebViewConfiguration()
        let controller = WKUserContentController()
        configuration.userContentController = controller
        view = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        bridge.target = self
        controller.add(bridge, name: "folioBridge")
        view.navigationDelegate = self
        view.alphaValue = 0
        view.setValue(false, forKey: "drawsBackground")
    }

    func installOfflineRules() async {
        guard let rules = await OfflinePolicy.compileRuleList() else { return }
        view.configuration.userContentController.add(rules)
    }

    func load(page url: URL) {
        pageReady = false
        view.alphaValue = 0
        view.load(URLRequest(url: url))
    }

    func reveal() {
        view.alphaValue = 1
    }

    func send(_ object: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let json = String(data: data, encoding: .utf8) else { return }
        evaluate("window.__FOLIO_RECEIVE__ && window.__FOLIO_RECEIVE__(\(json))")
    }

    func stop() {
        view.stopLoading()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
        view.loadHTMLString("", baseURL: nil)
        view.removeFromSuperview()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        delegate?.canvas(self, didReceive: Self.parse(type: type, body: body))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated {
            return .cancel
        }
        guard let host = navigationAction.request.url?.host, host != "127.0.0.1" else { return .allow }
        return .cancel
    }

    private func evaluate(_ script: String) {
        guard pageReady else {
            pendingScripts.append(script)
            return
        }
        view.evaluateJavaScript(script, completionHandler: nil)
    }

    func navigationDidFinish() {
        pageReady = true
        let queued = pendingScripts
        pendingScripts.removeAll()
        for script in queued {
            view.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    private static func parse(type: String, body: [String: Any]) -> CanvasInbound {
        switch type {
        case "ready":
            .ready
        case "loaded":
            .loaded
        case "dirty":
            .dirty
        case "change":
            .change(body["sceneJson"] as? String ?? "")
        case "flushed":
            .flushed(
                requestID: body["requestId"] as? String ?? "",
                sceneJSON: body["sceneJson"] as? String ?? "",
                isDirty: body["isDirty"] as? Bool ?? true
            )
        case "exportResponse":
            .exportResponse(
                requestID: body["requestId"] as? String ?? "",
                svg: body["svgString"] as? String,
                base64: body["dataBase64"] as? String,
                elementCount: body["elementCount"] as? Int ?? 0,
                error: body["error"] as? String
            )
        case "error":
            .failed(body["message"] as? String ?? "The drawing engine failed.")
        default:
            .failed("Unknown message \(type)")
        }
    }
}

final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: ExcalidrawRuntime?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        Task { @MainActor in
            target?.userContentController(userContentController, didReceive: message)
        }
    }
}
