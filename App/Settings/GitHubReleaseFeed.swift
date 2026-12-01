import Foundation

struct ReleaseRepository: Equatable, Sendable {
    let slug: String

    init?(_ raw: String?) {
        let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard value.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9-]*\/[A-Za-z0-9_.-]+/) != nil,
              let name = value.split(separator: "/").last, name != ".", name != ".." else { return nil }
        slug = value
    }

    var apiURL: URL {
        URL.httpsAPI.appending(path: "repos/\(slug)/releases/latest")
    }

    func releaseURL(tag: String) -> URL {
        URL.httpsGitHub.appending(path: "\(slug)/releases/tag/\(tag)")
    }
}

private extension URL {
    static let httpsAPI = URL(string: "https://api.github.com")!
    static let httpsGitHub = URL(string: "https://github.com")!
}

struct AppVersion: Comparable {
    private var components: [UInt64]

    init?(_ tag: String) {
        let bare = tag.first?.lowercased() == "v" ? tag.dropFirst() : tag[...]
        let parts = bare.split(separator: ".", omittingEmptySubsequences: false)
        guard (1 ... 4).contains(parts.count), bare.count <= 32 else { return nil }
        var values: [UInt64] = []
        for part in parts {
            guard !part.isEmpty, part.utf8.allSatisfy({ (48 ... 57).contains($0) }),
                  let value = UInt64(part) else { return nil }
            values.append(value)
        }
        components = values + Array(repeating: 0, count: 4 - values.count)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

struct UpdateAsset: Equatable, Sendable {
    let url: URL
    let sha256: String
}

struct AppUpdateOffer: Equatable, Sendable {
    let version: String
    let notes: String
    let url: URL
    var asset: UpdateAsset?

    var displayNotes: String {
        notes.isEmpty ? String(localized: "No release notes are available for this version.") : notes
    }
}

enum ReleaseFeedError: String, LocalizedError {
    case unavailable = "The update service is unavailable. Try again later."
    case missing = "No public release was found."
    case limited = "GitHub is limiting requests. Try again later."
    case invalidVersion = "The version number is invalid."

    var errorDescription: String? {
        NSLocalizedString(rawValue, comment: "")
    }
}

enum GitHubReleaseFeed {
    private struct Asset: Decodable {
        let name: String
        let digest: String?
    }

    private struct Release: Decodable {
        var tagName: String
        var body: String?
        var assets: [Asset]?
        var draft: Bool
        var prerelease: Bool
    }

    static func check(_ repository: ReleaseRepository, current: String) async throws -> AppUpdateOffer? {
        var request = URLRequest(url: repository.apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        return try offer(from: data, status: (response as? HTTPURLResponse)?.statusCode, repository: repository, current: current)
    }

    static func offer(from data: Data, status: Int?, repository: ReleaseRepository, current: String) throws -> AppUpdateOffer? {
        switch status {
        case 200: break
        case 404: throw ReleaseFeedError.missing
        case 403, 429: throw ReleaseFeedError.limited
        default: throw ReleaseFeedError.unavailable
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(Release.self, from: data)
        guard !release.draft, !release.prerelease else { throw ReleaseFeedError.missing }
        guard let remote = AppVersion(release.tagName), let local = AppVersion(current) else {
            throw ReleaseFeedError.invalidVersion
        }
        guard remote > local else { return nil }
        let images = (release.assets ?? []).filter { $0.name.hasSuffix(".dmg") }
        var offer = AppUpdateOffer(version: release.tagName, notes: release.body ?? "", url: repository.releaseURL(tag: release.tagName))
        if images.count == 1, let image = images.first, !image.name.contains("/"),
           let digest = image.digest, digest.wholeMatch(of: /sha256:[a-fA-F0-9]{64}/) != nil
        {
            let url = URL.httpsGitHub
                .appending(path: "\(repository.slug)/releases/download/\(release.tagName)")
                .appending(component: image.name)
            offer.asset = UpdateAsset(url: url, sha256: String(digest.dropFirst(7)).lowercased())
        }
        return offer
    }
}
