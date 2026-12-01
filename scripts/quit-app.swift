import AppKit
import Foundation

// Path matching keeps a second checkout or a separately installed build running.
let bundle = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let running = NSWorkspace.shared.runningApplications.filter {
    $0.bundleURL?.resolvingSymlinksInPath().path == bundle.path
}

for app in running {
    _ = app.terminate()
}

let deadline = Date().addingTimeInterval(10)
while running.contains(where: { !$0.isTerminated }) {
    guard Date() < deadline else {
        FileHandle.standardError.write(Data("Quit \(bundle.lastPathComponent) and try again.\n".utf8))
        exit(1)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
}
