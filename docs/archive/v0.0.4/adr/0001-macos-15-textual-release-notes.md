# ADR 0001 — 在 macOS 15 上用 Textual 渲染更新说明

- 状态：已接受
- 版本：0.0.4
- 日期：2026-12-03
- 本文部分替代的决策：无
- 替代本文的决策：无
- 依据：[产品需求基线（至 0.0.4）](../../../prd/baseline.md)
- 由以下设计实现：[更新说明与下载路线](../../../tdd/update-delivery.md)
- 归档至：[架构决策基线（至 0.0.4）](../../../adr/baseline.md)

## 背景

Folio 用 Hedonary 的 macOS 模板初始化时，部署目标是 macOS 15，更新说明由 Textual 0.5.0 的 `StructuredText` 渲染。随后的产品规格把系统要求写成 macOS 14，实现提交随之删除了 Textual，并改用只解析行内标记的 `AttributedString`。标题和列表因此显示为原文。

Textual 0.5.0 的最低系统是 macOS 15。模板和 LumenPDF 都停在这个版本，并用同一层 `MarkdownText` 包装。Folio 继续锁在 macOS 14 会和模板分叉。

已发布的 0.0.1、0.0.2、0.0.3 仍按当时的 macOS 14 目标构建。这项决定从当前未发布的开发版本开始生效。

## 决策

Folio 的部署目标改为 macOS 15.0，与 macOS 模板一致。更新说明恢复模板中的 `MarkdownText`：引入 Textual 0.5.0，并用 `StructuredText` 渲染。安装包下载仍使用已写入模板的代理路线：先 HTTP 代理，再 SOCKS，最后直连。

## 考虑过的其他方案

- 继续以 macOS 14 为最低系统，自己解析更新说明。这能覆盖标题和列表，但和模板、LumenPDF 不是同一套实现，后续还要单独维护。
- 只把部署目标改成 macOS 15，仍用 `AttributedString`。系统要求对齐了，更新说明的渲染仍然和模板不一致。

## 这项决策的影响

### 好处

- `project.yml` 的系统版本、Textual 依赖和 `MarkdownText` 与模板一致。
- 更新说明中的标题、列表、引用、链接和代码块由 Textual 渲染。

### 成本与限制

- macOS 14 不能再安装当前开发版本。已发布的 0.0.1 至 0.0.3 不受影响。
- 构建需要能取得 Textual 0.5.0 及其依赖。

## 如何验证

- `project.yml` 中 `MACOSX_DEPLOYMENT_TARGET` 为 `15.0`，Folio 目标依赖 Textual 0.5.0。
- `App/Updates/MarkdownText.swift` 使用 `StructuredText`。
- `make test TEST_FILTER=FolioTests/AppUpdateTests` 通过。

## 参考资料

- [Hedonary macOS 模板的 MarkdownText](https://github.com/hedon954/swift-macos-app-template/blob/main/App/Updates/MarkdownText.swift)
- [Textual 0.5.0](https://github.com/gonzalezreal/textual/blob/0.5.0/Package.swift)
