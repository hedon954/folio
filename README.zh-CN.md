# Folio

[English](README.md) · 简体中文

通过 GitHub 的 **Use this template** 新建产品时，在新仓库根目录运行 `make init`。向导会逐项询问产品名称、Bundle ID、公开更新仓库（可选）、版本号和构建号。回车采用显示的默认值，在预览页输入编号可单独修改一项，回车保存。再次运行可修改现有配置。

在 Apple Silicon Mac 上准备完整 Xcode（Swift 6）、Homebrew 和 Python 3。团队成员克隆已配置的仓库后可直接执行以下命令。

```sh
make setup
make run
make verify
```

CI 验证和发布构建默认使用 `macos-26` arm64 运行器。仓库的 Actions 变量 `MACOS_CI_RUNNER` 可覆盖两个工作流的运行器。

确认效果后，用 `make upgrade` 安装到本机。向导维护 `Config/App.xcconfig`、中英文 README 的标题和 Codex 环境显示名。内部 scheme 为 `SwiftApp`，最低系统版本在 `project.yml` 中配置。

在 `Config/App.xcconfig` 将 `UPDATE_REPOSITORY` 设为产品自己的公开 GitHub 仓库（格式为 `owner/repo`）。留空时，设置窗口仅显示版本和构建号。配置后可通过应用菜单或设置的「更新」页手动检查，以 Markdown 阅读发行说明，点击「立即更新」下载、校验、安装并重启。每次发布上传一个 Universal 2 DMG，应用使用 GitHub 为该附件提供的 SHA-256 校验下载。磁盘映像或只读目录内的 App 需先移到可写目录。Release 默认允许启动检查，24 小时内最多一次，Debug 默认关闭。

- `make upgrade` 构建 arm64 Release，退出目标目录里的旧版本并更新安装包。从 Dock 再次启动即可。默认目录为 `/Applications`，可用 `make upgrade INSTALL_DIR="$HOME/Applications"` 覆盖。
- `make run` 打开当前 checkout 的 arm64 Debug 构建。`make test TEST_FILTER=SwiftAppTests/AppBundleTests` 运行指定测试。
- `make release` 完成验证，产出 `build/release/<应用名>-<版本>.dmg`，并校验包内 Mach-O 同时包含 arm64 和 x86_64。推送与应用版本一致的 `v*` 标签会触发 GitHub Release。默认使用 ad-hoc 签名，模板未配置 Apple 公证。
- `make` 查看全部命令。自动化入口与工程 skills 随仓库一起分发。

产品需求、架构决策、技术设计与发布说明的维护入口见[项目文档](docs/README.md)。

## 在 Codex 中使用

在 Codex 打开当前产品仓库即可使用随仓库分发的 skills。例如输入「`$define-requirements` 帮我梳理首次导入的用户流程」，或者「`$design-feature` 为中断后继续导入设计技术方案」。

| 要做的事 | Skill |
| --- | --- |
| 梳理需求与验收条件 | `define-requirements` |
| 比较并记录长期架构决策 | `record-decision` |
| 在编码前评审技术方案 | `design-feature` |
| 实现功能或修复问题 | `implement-macos-change` |
| 验收本次改动 | `verify-macos-change` |
| 准备或发布 macOS 版本 | `release-macos-app` |

## 语言

macOS 应用默认跟随系统设置中的首选语言。初始化向导和 Make 帮助也使用该设置，终端设置的 `LC_ALL` 或 `LC_MESSAGES` 可覆盖它。两者均支持英文和中文（简体和繁体），其他语言回退到英文。更新说明按发布者提供的 Markdown 原文显示。
