# Folio — update notes and download routes

- Status: Accepted
- Version: 0.0.5
- Requirements: [Product requirements baseline (through 0.0.1)](../prd/baseline.md)
- Revises: none
- Based on: [在 macOS 15 上用 Textual 渲染更新说明](../adr/0001-macos-15-textual-release-notes.md)

## Incident

The update sheet and Settings showed GitHub release notes as raw Markdown. `MarkdownText` kept line breaks and only interpreted inline marks, so headings and lists stayed as `#` and `-` characters.

Update Now used `URLSession.shared`. On a machine whose system proxy enables both an HTTP proxy and SOCKS on the same port, that session can open the SOCKS path. The SOCKS handshake to `release-assets.githubusercontent.com` fails TLS, so the disk image never arrives. The same image downloads through the HTTP proxy, and a machine with no proxy can download it directly.

After downloading and verifying a disk image, clicking **Update Now** could also stall indefinitely on "Quitting the app to install the update…". `scheduleRelaunch` launched `nohup` as a direct child `Process` of the app, `endSheet` + `DispatchQueue.main.async { NSApp.terminate(nil) }` could be blocked by modal/Settings window lifecycle (or by `applicationShouldTerminate` returning `.terminateLater` if the main window had not appeared), and `relaunch-update.sh` lacked process-group detachment, TERM/KILL escalation, post-exit settling delay (`sleep 0.4`), quarantine removal, and diagnostic logging.

## Implementation boundaries

`MarkdownText` renders release notes with Textual `StructuredText`, the same wrapper the macOS app template uses. Headings, lists, quotes, links, and fenced code come from that package. Folio's deployment target is macOS 15.0, which that package requires.

`UpdateDownloadPlan.routes(for:)` reads the proxies `CFNetworkCopyProxiesForURL` returns for the release asset, keeps HTTP(S) before SOCKS, drops duplicates, and appends a direct connection when the list has none. `UpdateDownloader` tries those routes in order. A transport failure, an untrusted final host, or an HTTP 5xx tries the next route. Any other HTTP status from a trusted host stops the search. A finished file must be HTTPS on `github.com` or `*.githubusercontent.com`. The checksum check is unchanged and runs only after a trusted download.

The first route is the system proxy when one applies, so a working proxy is used before any direct connection. The direct attempt runs only after the proxied attempts fail.

Before launching the swap helper, `AppUpdateCenter` runs its `@MainActor` `prepareForQuit` hook (`environment.documents.flushForQuit()` in Folio) so dirty drawings save cleanly and unresolved conflicts cancel the update before termination begins. `AppUpdateInstaller.scheduleRelaunch` then detaches `relaunch-update.sh` via `/bin/bash -c '/usr/bin/nohup /bin/bash "$1" "$2" "$3" "$4" >> "$5" 2>&1 </dev/null &'` (logging to `~/Library/Logs/<App>/update.log`), waits for the launcher shell to exit `0`, orders out attached sheets, calls `NSApp.terminate(nil)`, and falls back to `exit(0)` after 2 seconds if AppKit still has not exited. `FolioAppDelegate.applicationShouldTerminate` returns `.terminateNow` when no main environment is attached. `relaunch-update.sh` waits up to 120 seconds (escalating with `SIGTERM` at 60s and `SIGKILL` at 90s), sleeps `0.4s` after the old PID disappears so Launch Services releases the exiting instance, verifies the target inode, swaps the bundle atomically with rollback on error, clears `com.apple.quarantine`, relaunches via `/usr/bin/open "$target"`, and removes the stage directory. `AppUpdateInstaller.removeLeftovers` cleans up stale `.app-update-*` directories on launch.

## Failure and recovery

Cancelling the download stops the current route and does not start the next one. A failed route deletes its partial file. If every route fails, the existing download error is shown and the installed app is left in place. A checksum or package mismatch still does not retry over another route. If `prepareForQuit` returns `false` (for example, an unresolved disk conflict in Folio), the stage directory is removed immediately and the update is canceled without launching the helper or quitting. If bundle swap or relaunch fails inside `relaunch-update.sh`, the previous bundle is moved back into place and reopened, and details are recorded in `~/Library/Logs/<App>/update.log`.

## Verification

`AppUpdateTests` covers proxy order (HTTP, then SOCKS, then direct), a proxy-free result, and trusted release hosts. `AppUpdateInstallerTests` covers SHA-256 verification and release asset selection. In the app, open Settings → Updates for a newer GitHub release and confirm the notes show headings and lists, Update Now downloads cleanly with or without a system HTTP proxy, and quitting replaces the installed app bundle and relaunches the new version.
