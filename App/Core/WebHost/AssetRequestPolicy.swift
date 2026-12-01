import Foundation

enum AssetRequestDecision: Equatable {
    case allow(relativePath: String)
    case forbidden
}

enum AssetRequestPolicy {
    static let contentSecurityPolicy = """
    default-src 'self' data: blob:; script-src 'self'; style-src 'self' 'unsafe-inline'; \
    font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self' data: blob:; frame-src 'none'; object-src 'none';
    """

    static func decide(method: String, path: String, token: String) -> AssetRequestDecision {
        let verb = method.uppercased()
        guard verb == "GET" || verb == "HEAD" else { return .forbidden }
        let decoded = path.removingPercentEncoding ?? path
        guard !decoded.contains(".."), !decoded.contains("\\") else { return .forbidden }
        let prefix = "/\(token)/"
        guard decoded.hasPrefix(prefix) else { return .forbidden }
        var relative = String(decoded.dropFirst(prefix.count))
        if let query = relative.firstIndex(of: "?") {
            relative = String(relative[..<query])
        }
        if relative.isEmpty || relative.hasSuffix("/") {
            relative += "index.html"
        }
        guard !relative.hasPrefix("/"), !relative.contains("//") else { return .forbidden }
        return .allow(relativePath: relative)
    }
}
