# 架构决策基线（至 0.0.4）

- 状态：已接受
- 版本：至 0.0.4
- 日期：2026-12-18
- 本文部分替代的决策：无
- 替代本文的决策：无
- 依据：[产品需求基线（至 0.0.4）](../prd/baseline.md)
- 由以下设计实现：[更新说明与下载路线](../tdd/update-delivery.md)

本基线保留已归档 [ADR 0001](../archive/v0.0.4/adr/0001-macos-15-textual-release-notes.md) 中仍然有效的决策、理由和验证边界。

## 仍然有效的决策

Folio 的部署目标是 macOS 15.0，与 macOS 模板一致。更新说明使用模板中的 `MarkdownText`：引入 Textual 0.5.0，并用 `StructuredText` 渲染标题、列表、引用、链接和代码。安装包下载先走已配置的 HTTP 代理，再走 SOCKS，最后直连。

这样做是为了和 macOS 模板、以及同一层 `MarkdownText` 保持同一套实现。只提高系统版本、仍用 `AttributedString` 解析行内标记，标题和列表会继续显示为原文。继续停在 macOS 14 则会和模板分叉；Textual 0.5.0 的最低系统就是 macOS 15。

## 代价

- macOS 14 不能安装 0.0.4 及之后的版本。已发布的 0.0.1、0.0.2、0.0.3 仍是当时以 macOS 14 为目标的构建。
- 构建需要能取得 Textual 0.5.0 及其依赖。

## 如何验证

- `project.yml` 中 `MACOSX_DEPLOYMENT_TARGET` 为 `15.0`，Folio 目标依赖 Textual 0.5.0。
- `App/Updates/MarkdownText.swift` 使用 `StructuredText`。
- `make test TEST_FILTER=FolioTests/AppUpdateTests` 通过。
