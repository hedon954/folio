# 更新说明与下载路线

- 状态：已接受
- 版本：0.0.5
- 需求：[产品需求基线（至 0.0.1）](../prd/baseline.md)
- 修订自：无
- 依据：[在 macOS 15 上用 Textual 渲染更新说明](../adr/0001-macos-15-textual-release-notes.md)

## 事故

更新表单和设置里把 GitHub 发布说明显示成了原始 Markdown。`MarkdownText` 只保留换行并解释行内标记，标题和列表因此仍是 `#` 和 `-`。

「立即更新」使用 `URLSession.shared`。系统代理在同一端口同时打开 HTTP 代理和 SOCKS 时，这个会话可能走 SOCKS。到 `release-assets.githubusercontent.com` 的 SOCKS 握手在 TLS 上失败，磁盘映像下不来。同一份映像经 HTTP 代理可以下载；没有代理的机器也可以直接下载。

下载并校验磁盘映像之后，点击 **Update Now** 还可能一直停在 “Quitting the app to install the update…”。`scheduleRelaunch` 把 `nohup` 作为应用的直接子进程 `Process` 启动；`endSheet` 加上 `DispatchQueue.main.async { NSApp.terminate(nil) }` 可能被模态窗口或设置窗口的生命周期挡住（主窗口还没出现时，`applicationShouldTerminate` 返回 `.terminateLater` 也会挡住）。`relaunch-update.sh` 当时没有脱离进程组、没有 TERM/KILL 升级、没有退出后的 `sleep 0.4` 安定时间、没有清除隔离属性，也没有诊断日志。

## 实现边界

`MarkdownText` 用 Textual 的 `StructuredText` 渲染发布说明，包装方式和 macOS 应用模板相同。标题、列表、引用、链接和围栏代码都来自这个包。Folio 的部署目标是 macOS 15.0，这是该包的要求。

`UpdateDownloadPlan.routes(for:)` 读取 `CFNetworkCopyProxiesForURL` 为发布资源返回的代理，把 HTTP(S) 放在 SOCKS 前面，去掉重复项，并在列表里没有直连时补上直连。`UpdateDownloader` 按这个顺序尝试。传输失败、最终主机不可信，或 HTTP 5xx，会试下一条路线。来自可信主机的其他 HTTP 状态则停止查找。完成的文件必须是 `github.com` 或 `*.githubusercontent.com` 上的 HTTPS。校验和检查不变，只在可信下载完成之后进行。

第一条路线是适用时的系统代理，所以可用的代理先于任何直连。直连只在代理尝试失败之后进行。

启动替换助手之前，`AppUpdateCenter` 运行它的 `@MainActor` `prepareForQuit` 钩子（Folio 里是 `environment.documents.flushForQuit()`），让未保存的画布先落盘；未解决的冲突会在退出开始前取消更新。`AppUpdateInstaller.scheduleRelaunch` 随后用 `/bin/bash -c '/usr/bin/nohup /bin/bash "$1" "$2" "$3" "$4" >> "$5" 2>&1 </dev/null &'` 把 `relaunch-update.sh` 脱离出去（日志写到 `~/Library/Logs/<App>/update.log`），等启动用的 shell 以 `0` 退出，收起附着的表单，调用 `NSApp.terminate(nil)`。若 AppKit 两秒后仍未退出，则回退到 `exit(0)`。没有挂上主环境时，`FolioAppDelegate.applicationShouldTerminate` 返回 `.terminateNow`。`relaunch-update.sh` 最多等 120 秒（60 秒时 `SIGTERM`，90 秒时 `SIGKILL`），旧 PID 消失后再 `sleep 0.4`，让 Launch Services 放开正在退出的实例；然后核对目标 inode，原子替换应用包，失败时回滚，清除 `com.apple.quarantine`，用 `/usr/bin/open "$target"` 重新打开，并删除暂存目录。`AppUpdateInstaller.removeLeftovers` 在启动时清掉残留的 `.app-update-*` 目录。

## 失败与恢复

取消下载会停下当前路线，不会开始下一条。失败的路线删除自己的半截文件。所有路线都失败时，显示原有的下载错误，已安装的应用留在原地。校验和或包不匹配时，仍然不会改走另一条路线重试。`prepareForQuit` 返回 `false` 时（例如 Folio 里有未解决的磁盘冲突），立刻删除暂存目录，取消更新，不启动助手，也不退出。`relaunch-update.sh` 里应用包替换或重新打开失败时，把原来的包移回原处并重新打开，细节记在 `~/Library/Logs/<App>/update.log`。

## 验证

`AppUpdateTests` 覆盖代理顺序（HTTP，然后 SOCKS，然后直连）、没有代理的结果，以及可信的发布主机。`AppUpdateInstallerTests` 覆盖 SHA-256 校验和发布资源的选择。在应用里打开设置 → 更新，对着一个更新的 GitHub 发布：说明应显示出标题和列表；无论有没有系统 HTTP 代理，「立即更新」都能下载完成；退出后替换已安装的应用包并打开新版本。
