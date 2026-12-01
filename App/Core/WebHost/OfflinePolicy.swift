import Foundation
import WebKit

enum OfflinePolicy {
    static let ruleListIdentifier = "folio-offline-v2"

    static var ruleJSON: String {
        let loopback = #"^http://127\\.0\\.0\\.1(:[0-9]+)?/.*"#
        let inMemory = #"^(data|blob):.*"#
        return """
        [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},\
        {"trigger":{"url-filter":"\(loopback)"},"action":{"type":"ignore-previous-rules"}},\
        {"trigger":{"url-filter":"\(inMemory)"},"action":{"type":"ignore-previous-rules"}}]
        """
    }

    @MainActor
    static func compileRuleList() async -> WKContentRuleList? {
        await withCheckedContinuation { continuation in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: ruleListIdentifier,
                encodedContentRuleList: ruleJSON
            ) { list, _ in
                continuation.resume(returning: list)
            }
        }
    }
}
