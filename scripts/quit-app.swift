import AppKit
import Foundation

/// Path matching keeps a second checkout or a separately installed build running.
let bundle = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()

func matching() -> [NSRunningApplication] {
    NSWorkspace.shared.runningApplications.filter {
        $0.bundleURL?.resolvingSymlinksInPath().path == bundle.path
    }
}

func waitUntilQuit(seconds: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while !matching().isEmpty {
        if Date() >= deadline {
            return false
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return true
}

for app in matching() {
    _ = app.terminate()
}

if !waitUntilQuit(seconds: 10) {
    // A copy stuck inside NSApplication.terminate never finishes another polite
    // request. Force-quit so the bundle can be replaced. Files already on disk stay.
    let notice = "\(bundle.lastPathComponent) did not quit; forcing it to exit.\n"
    FileHandle.standardError.write(Data(notice.utf8))
    for app in matching() {
        _ = app.forceTerminate()
    }
    if !waitUntilQuit(seconds: 2) {
        FileHandle.standardError.write(Data("Quit \(bundle.lastPathComponent) and try again.\n".utf8))
        exit(1)
    }
}
