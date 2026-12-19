import AppKit
import WebKit

enum CanvasInbound: Equatable {
    case ready
    case loaded(sessionID: String, epoch: Int64)
    case dirty(sessionID: String, epoch: Int64)
    case change(sessionID: String, epoch: Int64, sceneJSON: String)
    case flushed(sessionID: String, epoch: Int64, requestID: String, sceneJSON: String, isDirty: Bool)
    case exportResponse(requestID: String, svg: String?, base64: String?, elementCount: Int, error: String?)
    case fontFamily(Int)
    case toolState(tool: String, locked: Bool, libraryOpen: Bool)
    case stylePanelCollapsed(Bool)
    case failed(String)
}

@MainActor
protocol CanvasRuntimeDelegate: AnyObject {
    func canvas(_ runtime: ExcalidrawRuntime, didReceive message: CanvasInbound)
}

@MainActor
final class ExcalidrawRuntime: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private static var cachedOfflineRules: WKContentRuleList?
    let view: WKWebView
    weak var delegate: CanvasRuntimeDelegate?
    private let bridge = WeakScriptMessageHandler()
    private var pageReady = false
    private var pendingScripts: [String] = []
    private var loadTask: Task<Void, Never>?

    override init() {
        let configuration = WKWebViewConfiguration()
        let controller = WKUserContentController()
        configuration.userContentController = controller
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 640, height: 480), configuration: configuration)
        super.init()
        bridge.target = self
        controller.add(bridge, name: "folioBridge")
        view.navigationDelegate = self
        view.uiDelegate = self
        view.alphaValue = 0
        view.setValue(false, forKey: "drawsBackground")
    }

    func installOfflineRules() async {
        if let cached = Self.cachedOfflineRules {
            view.configuration.userContentController.add(cached)
            return
        }
        guard let rules = await OfflinePolicy.compileRuleList() else { return }
        Self.cachedOfflineRules = rules
        view.configuration.userContentController.add(rules)
    }

    func load(page url: URL) {
        pageReady = false
        view.alphaValue = 0
        loadTask?.cancel()
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await installOfflineRules()
            guard !Task.isCancelled else { return }
            view.load(URLRequest(url: url))
        }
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
        loadTask?.cancel()
        loadTask = nil
        view.stopLoading()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
        view.loadHTMLString("", baseURL: nil)
        view.removeFromSuperview()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        if type == "ready" {
            navigationDidFinish()
        }
        delegate?.canvas(self, didReceive: Self.parse(type: type, body: body))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated {
            return .cancel
        }
        guard let host = navigationAction.request.url?.host, host != "127.0.0.1" else { return .allow }
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        navigationDidFinish()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        delegate?.canvas(self, didReceive: .failed(error.localizedDescription))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        delegate?.canvas(self, didReceive: .failed(error.localizedDescription))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        delegate?.canvas(self, didReceive: .failed(String(localized: "The drawing engine stopped unexpectedly.")))
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        if let window = webView.window {
            panel.beginSheetModal(for: window) { response in
                completionHandler(response == .OK ? panel.urls : nil)
            }
        } else {
            completionHandler(panel.runModal() == .OK ? panel.urls : nil)
        }
    }

    private func evaluate(_ script: String) {
        guard pageReady else {
            pendingScripts.append(script)
            return
        }
        view.evaluateJavaScript(script, completionHandler: nil)
    }

    func navigationDidFinish() {
        guard !pageReady else { return }
        pageReady = true
        let queued = pendingScripts
        pendingScripts.removeAll()
        for script in queued {
            view.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    private static func parse(type: String, body: [String: Any]) -> CanvasInbound {
        let sessionID = body["sessionId"] as? String ?? ""
        let epoch = (body["epoch"] as? NSNumber)?.int64Value ?? 0
        switch type {
        case "ready":
            return .ready
        case "loaded":
            return .loaded(sessionID: sessionID, epoch: epoch)
        case "dirty":
            return .dirty(sessionID: sessionID, epoch: epoch)
        case "change":
            return .change(sessionID: sessionID, epoch: epoch, sceneJSON: body["sceneJson"] as? String ?? "")
        case "flushed":
            return .flushed(
                sessionID: sessionID,
                epoch: epoch,
                requestID: body["requestId"] as? String ?? "",
                sceneJSON: body["sceneJson"] as? String ?? "",
                isDirty: body["isDirty"] as? Bool ?? true
            )
        case "exportResponse":
            return .exportResponse(
                requestID: body["requestId"] as? String ?? "",
                svg: body["svgString"] as? String,
                base64: body["dataBase64"] as? String,
                elementCount: body["elementCount"] as? Int ?? 0,
                error: body["error"] as? String
            )
        case "error":
            return .failed(body["message"] as? String ?? "The drawing engine failed.")
        case "fontFamily":
            return .fontFamily((body["family"] as? NSNumber)?.intValue ?? 0)
        case "toolState":
            return .toolState(
                tool: body["tool"] as? String ?? "selection",
                locked: body["locked"] as? Bool ?? false,
                libraryOpen: body["libraryOpen"] as? Bool ?? false
            )
        case "stylePanelCollapsed":
            let collapsed = (body["collapsed"] as? Bool) ?? (body["collapsed"] as? NSNumber)?.boolValue ?? false
            return .stylePanelCollapsed(collapsed)
        default:
            return .failed("Unknown message \(type)")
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
