import AppKit
import Combine
import Foundation

@MainActor
final class AppUpdateCenter: ObservableObject {
    enum Status: Equatable {
        case idle, checking, upToDate
        case available(AppUpdateOffer)
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published var showsBanner = false
    @Published var checksOnLaunch: Bool {
        didSet { defaults.set(checksOnLaunch, forKey: preferenceKey) }
    }

    @Published var showsSheet = false
    @Published private(set) var downloadFraction: Double?
    @Published private(set) var installMessage = ""
    @Published private(set) var isInstalling = false
    var prepareForQuit: @MainActor () async -> Bool = { true }
    private var download: Task<Void, Never>?

    var isBusy: Bool {
        status == .checking || downloadFraction != nil || isInstalling
    }

    func installCurrentOffer() {
        guard !isBusy, case let .available(offer) = status, let asset = offer.asset else { return }
        downloadFraction = 0
        installMessage = ""
        download = Task {
            defer { downloadFraction = nil; download = nil }
            do {
                let target = Bundle.main.bundleURL
                let stage = try await AppUpdateInstaller.prepare(asset: asset, version: offer.version, target: target) { fraction in
                    Task { @MainActor [weak self] in
                        if self?.downloadFraction != nil {
                            self?.downloadFraction = fraction
                        }
                    }
                }
                do {
                    try Task.checkCancellation()
                    guard await prepareForQuit() else {
                        try? FileManager.default.removeItem(at: stage)
                        installMessage = String(localized: "The app did not quit. The update was canceled.")
                        return
                    }
                    try AppUpdateInstaller.scheduleRelaunch(stage: stage, target: target)
                } catch {
                    try? FileManager.default.removeItem(at: stage)
                    throw error
                }
                isInstalling = true
                showsSheet = false
                requestReplacementQuit()
            } catch {
                installMessage = Task.isCancelled ? String(localized: "Update canceled.") : error.localizedDescription
            }
        }
    }

    private func requestReplacementQuit() {
        for window in NSApp.windows {
            window.attachedSheet?.orderOut(nil)
        }
        // terminate: blocks this main-queue turn until the app exits, so a
        // MainActor fallback queued from here never starts. Arm the watchdog
        // off the main queue first.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 2) {
            exit(0)
        }
        NSApp.terminate(nil)
    }

    func cancelInstall() {
        download?.cancel()
    }

    let repository: ReleaseRepository?
    let version: String
    private let defaults: UserDefaults
    private let preferenceKey: String
    private let lastAttemptKey: String
    private let lookup: @Sendable (ReleaseRepository, String) async throws -> AppUpdateOffer?
    private var didStartAutomatic = false

    init(
        repository: ReleaseRepository? = ReleaseRepository(Bundle.main.object(forInfoDictionaryKey: "UpdateRepository") as? String),
        version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
        defaults: UserDefaults = .standard,
        lookup: @escaping @Sendable (ReleaseRepository, String) async throws -> AppUpdateOffer? = GitHubReleaseFeed.check
    ) {
        self.repository = repository
        self.version = version
        self.defaults = defaults
        self.lookup = lookup
        #if DEBUG
            let key = "app_update.debug"
            let defaultEnabled = false
        #else
            let key = "app_update.release"
            let defaultEnabled = true
        #endif
        preferenceKey = key + ".check_on_launch"
        lastAttemptKey = key + ".last_attempt." + (repository?.slug ?? "")
        checksOnLaunch = defaults.object(forKey: preferenceKey) as? Bool ?? defaultEnabled
    }

    func startIfNeeded(now: Date = .now) async {
        guard !didStartAutomatic else { return }
        didStartAutomatic = true
        AppUpdateInstaller.removeLeftovers()
        guard checksOnLaunch, repository != nil else { return }
        if let last = defaults.object(forKey: lastAttemptKey) as? Date,
           (0 ..< 86400).contains(now.timeIntervalSince(last))
        {
            return
        }
        await check(automatic: true, now: now)
    }

    func checkManually() async {
        await check(automatic: false, now: .now)
    }

    private func check(automatic: Bool, now: Date) async {
        guard let repository, !isBusy else { return }
        defaults.set(now, forKey: lastAttemptKey)
        installMessage = ""
        status = .checking
        showsBanner = false
        do {
            if let offer = try await lookup(repository, version) {
                status = .available(offer)
                showsBanner = automatic
            } else {
                status = automatic ? .idle : .upToDate
            }
        } catch {
            status = automatic ? .idle : .failed(error.localizedDescription)
        }
    }
}
