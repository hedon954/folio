# Folio

[English](README.md) · 简体中文

Folio 是一个完全离线的 macOS 应用，用来浏览和编辑本机的 [Excalidraw](https://excalidraw.com) 文件。把一个或多个文件夹加入工作区后，即可打开、搜索和整理其中的 `.excalidraw`。磁盘上的文件是这张画的唯一副本。

Folio 支持 macOS 15 及以上。绘图、字体、导出和缩略图都不访问网络。

![Folio Liquid Glass 工作区、原生顶部绘图工具栏与全高画布](docs/assets/imgs/v0.0.4-workspace.png)

## 能做什么

- 在原生三栏 Liquid Glass 窗口（macOS 15 上自动回退系统材质）里浏览文件夹，按文件名和画布文字搜索，通过侧栏右键快速切换或管理工作区根目录，并在当前视图、新标签页或独立窗口中打开画布。
- 新建、重命名、移动画布和文件夹，移至废纸篓，以及维护 `.excalidraw` 文件间的双向引用。目标路径已存在时，Folio 会拒绝覆盖。
- 在全高无边界画布中结合原生顶部工具栏绘图 Dock（支持 `1`–`9`、`0`、`Q` 快捷键）、跟随系统外观与强调色以及浮动素材库进行编辑。真正的修改会自动保存；缩放和选择不会写文件；关闭或退出前会等保存完成。
- 画布还有未保存修改时，如果文件在 Folio 之外被改动，Folio 会询问另存副本、载入磁盘版本，还是保留当前画布。
- 将选区或整张画布导出为 SVG 或 PNG，复制到剪贴板，并可以选择把场景嵌入文件。
- 从「设置」或「检查更新…」检查更新。更新窗口以格式化 Markdown 显示发布说明，并安装来自 GitHub Releases、经过校验的 Universal 2 磁盘映像。

不包含协作、云账号和其他绘图格式。发行包使用 ad-hoc 签名，未做公证。

## 开发

在 Apple Silicon Mac 上安装完整的 Xcode（Swift 6）、Homebrew 和 Python 3，然后执行：

```sh
make setup
make run
make verify
```

- `make run` 打开当前检出目录的 arm64 Debug 构建。`make test TEST_FILTER=FolioTests/AppBundleTests` 运行指定测试。
- `make upgrade` 构建 arm64 Release，退出目标位置的旧版本并安装新构建。之后从 Dock 重新打开。默认安装到 `/Applications`，可用 `make upgrade INSTALL_DIR="$HOME/Applications"` 覆盖。
- `make release` 完成验证，生成 `build/release/Folio-<版本>.dmg`，并检查每个 Mach-O 都包含 arm64 和 x86_64。
- `make` 列出全部命令。

产品名称、Bundle ID、版本和 `UPDATE_REPOSITORY` 在 `Config/App.xcconfig`。最低系统版本在 `project.yml`。CI 默认使用 `macos-26` arm64 运行器，可用 Actions 变量 `MACOS_CI_RUNNER` 覆盖。

从一张源图替换应用图标：

```sh
python3 scripts/make-app-icon.py ~/Downloads/folio-icon.jpeg Resources/Assets.xcassets/AppIcon.appiconset
```

脚本会去掉纯色背景，并写出 macOS 需要的各个图标尺寸。产品需求、技术设计和发布说明从[项目文档](docs/README.md)进入。

## 发布

推送与 `MARKETING_VERSION` 一致的 `v*` 标签会触发 GitHub Release。工作流会再次构建磁盘映像，并连同该版本的更新日志一起发布。可用 `make release-notes RELEASE_TAG=vX.Y.Z` 预览正文。

## 语言

应用跟随系统设置中的首选语言。Make 帮助也使用该设置，除非终端设置了 `LC_ALL` 或 `LC_MESSAGES`。两者都支持英文和中文（简体与繁体），其他语言回退到英文。更新说明按发布者提供的 Markdown 原文显示。
