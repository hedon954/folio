# Folio — update notes and download routes

- Status: Accepted
- Version: 0.0.4
- Requirements: [Product requirements baseline (through 0.0.1)](../prd/baseline.md)
- Revises: none
- Based on: [在 macOS 15 上用 Textual 渲染更新说明](../adr/0001-macos-15-textual-release-notes.md)

## Incident

The update sheet and Settings showed GitHub release notes as raw Markdown. `MarkdownText` kept line breaks and only interpreted inline marks, so headings and lists stayed as `#` and `-` characters.

Update Now used `URLSession.shared`. On a machine whose system proxy enables both an HTTP proxy and SOCKS on the same port, that session can open the SOCKS path. The SOCKS handshake to `release-assets.githubusercontent.com` fails TLS, so the disk image never arrives. The same image downloads through the HTTP proxy, and a machine with no proxy can download it directly.

## Implementation boundaries

`MarkdownText` renders release notes with Textual `StructuredText`, the same wrapper the macOS app template uses. Headings, lists, quotes, links, and fenced code come from that package. Folio's deployment target is macOS 15.0, which that package requires.

`UpdateDownloadPlan.routes(for:)` reads the proxies `CFNetworkCopyProxiesForURL` returns for the release asset, keeps HTTP(S) before SOCKS, drops duplicates, and appends a direct connection when the list has none. `UpdateDownloader` tries those routes in order. A transport failure, an untrusted final host, or an HTTP 5xx tries the next route. Any other HTTP status from a trusted host stops the search. A finished file must be HTTPS on `github.com` or `*.githubusercontent.com`. The checksum check is unchanged and runs only after a trusted download.

The first route is the system proxy when one applies, so a working proxy is used before any direct connection. The direct attempt runs only after the proxied attempts fail.

## Failure and recovery

Cancelling the download stops the current route and does not start the next one. A failed route deletes its partial file. If every route fails, the existing download error is shown and the installed app is left in place. A checksum or package mismatch still does not retry over another route.

## Verification

`AppUpdateTests` covers proxy order (HTTP, then SOCKS, then direct), a proxy-free result, and trusted release hosts. In the app, open Settings → Updates for a newer GitHub release and confirm the notes show headings and lists. Update Now should show download progress both when the system HTTP proxy is on and when no proxy is configured.
