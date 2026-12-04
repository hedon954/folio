import CryptoKit
import Foundation
import Security

enum InstallFailure: String, LocalizedError {
    case location = "Move the app to a writable Applications folder and try again, or install it from the release page."
    case download = "The update could not be downloaded. Try again later."
    case checksum = "The disk image failed SHA-256 verification."
    case package = "The signing identity, bundle identifier, or version does not match the expected update."
    case replace = "The app could not be replaced. Your current version was kept."

    var errorDescription: String? {
        NSLocalizedString(rawValue, comment: "")
    }
}

enum AppUpdateInstaller {
    static func prepare(
        asset: UpdateAsset, version: String, target: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let manager = FileManager.default
        let parent = target.deletingLastPathComponent()
        guard manager.isWritableFile(atPath: parent.path),
              !target.path.contains("/AppTranslocation/"),
              try target.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly != true
        else { throw InstallFailure.location }

        let image = try await UpdateDownloader.fetch(asset.url, progress: progress)
        defer { try? manager.removeItem(at: image) }
        try verifyDigest(at: image, expected: asset.sha256)
        let stage = parent.appending(component: ".app-update-" + UUID().uuidString)
        try manager.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let mount = stage.appending(component: "volume")
            try manager.createDirectory(at: mount, withIntermediateDirectories: false)
            try command("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", mount.path, image.path])
            // Detach before handing the staged app to the relaunch helper.
            defer { try? command("/usr/bin/hdiutil", ["detach", "-force", mount.path]) }
            let apps = try manager.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "app" }
            guard apps.count == 1, let source = apps.first,
                  try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
            else { throw InstallFailure.package }
            let candidate = stage.appending(component: "Candidate.app")
            try command("/usr/bin/ditto", [source.path, candidate.path])
            try validate(candidate, replacing: target, version: version)
            try Task.checkCancellation()
            return stage
        } catch {
            // A mounted volume is read-only. Never recursively traverse it during cleanup.
            if (try? URL(fileURLWithPath: stage.path + "/volume").resourceValues(forKeys: [.isVolumeKey]).isVolume) != true {
                try? manager.removeItem(at: stage)
            }
            throw error
        }
    }

    static func verifyDigest(at file: URL, expected: String) throws {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: data)
        }
        guard hasher.finalize().map({ String(format: "%02x", $0) }).joined() == expected else { throw InstallFailure.checksum }
    }

    static func validate(_ candidate: URL, replacing target: URL, version: String) throws {
        guard let old = Bundle(url: target), let new = Bundle(url: candidate),
              let identifier = old.bundleIdentifier, new.bundleIdentifier == identifier,
              let newVersion = new.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let actual = AppVersion(newVersion), actual == AppVersion(version),
              let oldVersion = old.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let installed = AppVersion(oldVersion), installed < actual else { throw InstallFailure.package }

        try command("/usr/bin/codesign", ["--verify", "--deep", "--strict", candidate.path])
        var oldCode: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(target as CFURL, [], &oldCode) == errSecSuccess, let oldCode,
              SecCodeCopySigningInformation(oldCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { throw InstallFailure.package }
        // Ad-hoc builds have no signing certificate. Certificate-signed builds retain their designated requirement.
        if (info as NSDictionary?)?[kSecCodeInfoCertificates] != nil {
            var requirement: SecRequirement?
            var newCode: SecStaticCode?
            guard SecCodeCopyDesignatedRequirement(oldCode, [], &requirement) == errSecSuccess, let requirement,
                  SecStaticCodeCreateWithPath(candidate as CFURL, [], &newCode) == errSecSuccess, let newCode,
                  SecStaticCodeCheckValidity(newCode, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), requirement) == errSecSuccess
            else { throw InstallFailure.package }
        }
    }

    static func scheduleRelaunch(stage: URL, target: URL) throws {
        guard let script = Bundle.main.url(forResource: "relaunch-update", withExtension: "sh") else { throw InstallFailure.replace }
        let helper = stage.appending(component: "relaunch.sh")
        try FileManager.default.copyItem(at: script, to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        let log = prepareLog(for: target)
        // Detach the updater from this app's process lifetime so quitting does not terminate the swap helper.
        let command = """
        /usr/bin/nohup /bin/bash "$1" "$2" "$3" "$4" >> "$5" 2>&1 </dev/null &
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command, "--", helper.path, String(getpid()), target.path, stage.path, log.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw InstallFailure.replace
        }
        guard process.terminationStatus == 0 else { throw InstallFailure.replace }
    }

    static func prepareLog(for target: URL) -> URL {
        let appName = target.deletingPathExtension().lastPathComponent
        let folderName = appName.isEmpty ? "App" : appName
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appending(component: "Logs").appending(component: folderName)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let log = directory.appending(component: "update.log")
        if !FileManager.default.fileExists(atPath: log.path) {
            FileManager.default.createFile(atPath: log.path, contents: nil)
        }
        return log
    }

    static func removeLeftovers(near target: URL = Bundle.main.bundleURL) {
        let manager = FileManager.default
        let parent = target.deletingLastPathComponent()
        guard let entries = try? manager.contentsOfDirectory(
            at: parent,
            includingPropertiesForKeys: [.creationDateKey],
            options: []
        ) else { return }
        let cutoff = Date().addingTimeInterval(-600)
        for entry in entries where entry.lastPathComponent.hasPrefix(".app-update-") {
            let created = (try? entry.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantFuture
            guard created < cutoff else { continue }
            let volume = entry.appending(component: "volume")
            if (try? volume.resourceValues(forKeys: [.isVolumeKey]).isVolume) != true {
                try? manager.removeItem(at: entry)
            }
        }
    }

    private static func command(_ path: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw InstallFailure.package }
    }
}
