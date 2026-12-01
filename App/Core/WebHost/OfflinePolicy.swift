import Foundation
import WebKit

enum OfflinePolicy {
    static let ruleListIdentifier = "folio-offline"

    static var ruleJSON: String {
        let allow = #"^http://127\\.0\\.0\\.1(:[0-9]+)?/.*"#
        return """
        [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},\
        {"trigger":{"url-filter":"\(allow)"},"action":{"type":"ignore-previous-rules"}}]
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
