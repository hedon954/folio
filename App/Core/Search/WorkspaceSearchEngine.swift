import Foundation

struct SearchHit: Equatable, Sendable, Identifiable {
    var id: String {
        url.path
    }

    let url: URL
    let title: String
}

protocol CanvasTextMatching: Sendable {
    func fileMatches(_ data: Data, query: String) -> Bool
}

actor WorkspaceSearchEngine {
    private(set) var published: [SearchHit] = []
    private var generation: UInt64 = 0
    private let matcher: CanvasTextMatching

    init(matcher: CanvasTextMatching) {
        self.matcher = matcher
    }

    func search(query: String, roots: [URL]) async {
        generation += 1
        let token = generation
        let hits = await scan(query: query, roots: roots, token: token)
        if token == generation {
            published = hits
        }
    }

    private func scan(query: String, roots: [URL], token: UInt64) async -> [SearchHit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var hits: [SearchHit] = []
        var seen = 0
        for url in WorkspaceScanner.canvasFiles(under: roots) {
            if token != generation || Task.isCancelled {
                return []
            }
            seen += 1
            if seen.isMultiple(of: 20) {
                await Task.yield()
            }
            let title = url.deletingPathExtension().lastPathComponent
            let nameMatches = title.localizedStandardContains(needle)
            let textMatches = (try? Data(contentsOf: url)).map { matcher.fileMatches($0, query: needle) } ?? false
            if nameMatches || textMatches {
                hits.append(SearchHit(url: url, title: title))
            }
        }
        return hits.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}
