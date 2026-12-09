# Liquid Glass 壳层与原生工具栏桥接

- 状态：已接受
- 版本：0.0.4
- 需求：[PRD 003 — Liquid Glass 工作区壳层与原生画布工具栏](../prd/003-liquid-glass-canvas-shell.md)
- 修订自：[v0.0.2 工作区与引用](v0.0.2-2026-12-02.md)（顶部绘图工具栏、全高画布、居中状态胶囊、可收起搜索、工作区根目录切换、统一右键菜单）
- 依据：无

## 实现边界

文件即真相的引擎、原子保存、冲突处理、引用目录，以及此前版本的场景恢复保持不变。本设计在六个边界上重组窗口壳层，以及原生壳到 Excalidraw 外观的桥接。

![Folio v0.0.4 Liquid Glass 壳层与离线画布架构](../assets/imgs/v0.0.4-architecture.png)

*可编辑的图源：[folio-liquid-glass-architecture.excalidraw](../assets/diagrams/folio-liquid-glass-architecture.excalidraw)。*

![Folio v0.0.4 实际运行中的 Liquid Glass 工作区](../assets/imgs/v0.0.4-workspace.png)

**原生顶部绘图工具栏（`App/UI/CanvasToolDock.swift`）。** 有文档处于活动状态时，`MainSplitView` 和 `StandaloneCanvas`（`App/Application/FolioMain.swift`）都把 `CanvasToolDock` 放在 `ToolbarItem(placement: .principal)`。工具栏是一颗高 `36pt` 的 macOS 26 Liquid Glass 胶囊（`glassEffect(.regular, in: .capsule)`；macOS 15 上回退到系统材质），里面是 `34×32` 的工具块，字形 `13pt`、字重 `.light`，密度与 Excalidraw 一致：工具锁定（`Q`）、抓手、选区（`1`）、矩形（`2`）、菱形（`3`）、椭圆（`4`）、箭头（`5`）、线条（`6`）、画笔（`7`）、文字（`8`，衬线 `A`）、图片（`9`）、橡皮擦（`0`），以及「更多工具」菜单。菜单的模板 `NSImage`（`ExcalidrawShapesIcon`）画的是 Excalidraw 的三角、圆、方标记，并打开画框、激光笔、切换网格、画布内查找和清空画布。

**工具状态与原生文件选择桥（`App/Engines/Excalidraw/ExcalidrawRuntime.swift`、`App/Session/DocumentSession.swift`）。** `DocumentSession` 暴露 `@Published` 的 `activeTool`、`toolLocked`、`libraryOpen`，以及 `selectTool`、`toggleToolLock`、`toggleLibrary`、`setAppearance`、`setTopInset`。`ExcalidrawRuntime` 解码来自 Web 包的 `CanvasInbound.toolState(tool:locked:libraryOpen:)`，因此在画布里按下的快捷键会立刻更新原生工具栏；并实现 `WKUIDelegate.webView(_:runOpenPanelWith:initiatedByFrame:completionHandler:)`，用 `NSOpenPanel` 让 Excalidraw 的图片工具插入本地图片。

**Web 外观与 Liquid Glass 样式（`Web/src/main.tsx`、`Web/src/liquid-glass.css`）。** Web 层隐藏与原生壳重复的顶部绘图条（`.shapes-section`）、右上角操作（`.layer-ui__wrapper__top-right`）和左上角汉堡按钮，保留左侧属性检视器（`.selected-shape-actions`）和浮动素材库（`.sidebar`）。`toggleLibrary` 调用 Excalidraw v0.18 的 `toggleSidebar({ name: "default", tab: "library" })`。`liquid-glass.css` 把当前 macOS 强调色映射到 Excalidraw 的主 CSS 变量（含滑块轨道），把底部控件定为 `36px`、`bottom: 16px`，在 `prefers-reduced-transparency` 时改为不透明，并注册 `window.blur` 监听，关掉任何打开的 DOM `.context-menu`，使画布菜单和原生菜单不会同时存在。

**全高无边界画布与底部基线（`App/UI/SplitViewBridge.swift`、`App/UI/CanvasDetailPane.swift`）。** `SplitViewBridge` 设置 `detailItem.allowsFullHeightLayout = true` 和 `detailItem.titlebarSeparatorStyle = .none`，画布因此延伸到透明标题栏下方。`CanvasDetailPane` 承载全高的 `WebViewContainer`，推送实时的 macOS 外观和强调色，把更新、冲突和加载错误通知浮在工具栏下方，并用 `ViewThatFits` 画一颗底部居中的 `CanvasStatusPill`（高 `36pt`，距底 `16pt`），在路径和保存阶段之间自适应，同时避开 Excalidraw 左下角的缩放控件和右下角的帮助按钮。`SidebarPane` 的 `SidebarFooterBar` 把 `15pt` 的设置齿轮对齐（`padding(.bottom, 8)`，计入 Tahoe 浮动侧栏的内边距），`WorkspacePanes` 把文件计数页脚放在同一条水平线上。

**可收起的工具栏搜索与玻璃控件（`App/UI/MainSplitView.swift`、`App/UI/CanvasChrome.swift`）。** 搜索默认是工具栏上的放大镜按钮，点击或按 `⌘F` 展开 `WorkspaceSearchField`。`WorkspaceSearchField` 处理 `controlTextDidEndEditing`，并安装一个本地 `NSEvent` 鼠标按下监视器（在 `dismantleNSView` 里拆除）：查询为空时，用户点击外面，字段收回成按钮。`CanvasChrome.swift` 集中提供 `.glassButton()` 和 `.prominentGlassButton()`，供 `ExportSheet`、`SettingsView` 和 `AppUpdateSheet` 与分组 SwiftUI 表单一起使用。

**工作区根目录切换与统一右键菜单（`App/Core/Workspace/WorkspaceStore.swift`、`App/Application/AppEnvironment.swift`、`App/UI/SidebarPane.swift`、`App/UI/WorkspacePanes.swift`）。** `WorkspaceStore.switchRoot(to:)` 用选定的一个文件夹替换已保存的根目录列表。`AppEnvironment.switchWorkspace()` 先刷盘并关闭主窗口已打开的标签页，再调用 `switchRoot(to:)`，因此不会留下未保存的编辑。侧栏去掉顶部的「添加文件夹」工具栏按钮，并在空白处右键菜单里用 SF Symbols 和 `.keyboardShortcut(...)` 提示分组列出新建文件夹、新建 Excalidraw、添加文件夹、切换工作区和移除文件夹。`WorkspacePanes.blankAreaMenu` 为文件列表提供同样的结构。

## 失败与恢复

- **切换工作区时有未保存修改或冲突：** 任一主窗口标签页刷盘失败，或遇到未解决的磁盘冲突时，`AppEnvironment.switchWorkspace()` 在调用 `WorkspaceStore.switchRoot(to:)` 之前中止。现有工作区根目录和已打开的文档保持原样。
- **取消图片选择：** 在 `runOpenPanelWith` 里取消 `NSOpenPanel` 时调用 `completionHandler(nil)`，Excalidraw 回到选区，不改场景，也不触发保存。
- **Web 进程重载或桥接重置：** 画布重载后，`DocumentSession` 在 `ready` 时重新应用外观、强调色、语言和顶部内边距，并用第一条 `toolState` 事件重置工具栏状态。
- **较旧的 macOS 与辅助功能回退：** 没有 `#available(macOS 26.0, *)` 的系统回退到标准系统材质和带边框的按钮。打开「降低透明度」后，浮动玻璃通知、状态胶囊和 Web 浮动表面改为不透明背景。

## 验证

- `make verify` 运行 SwiftFormat、SwiftLint 严格模式、Vite Web 包构建和完整 XCTest（Apple Silicon `arm64` 上 `30 tests, 0 failures`）。
- `make release RELEASE_TAG=v0.0.4` 构建并校验 Universal 2（`x86_64 arm64`）磁盘映像（`build/release/Folio-0.0.4.dmg`）。
- 在运行中的应用里检查：
  1. 在主窗口和独立窗口打开一幅画。顶部工具栏正中是 `CanvasToolDock`，`1`–`9` / `0` / `Q` 双向同步，「更多工具」显示 `ExcalidrawShapesIcon`，图片（`9`）打开 `NSOpenPanel`。
  2. 从右上角工具栏切换素材库并选中一个图形。浮动素材库和左侧属性检视器都能打开，且不被工具栏裁切。
  3. 检查三列底部基线（设置齿轮、文件计数、Excalidraw 缩放/撤销、`CanvasStatusPill`、帮助按钮），并切换「降低透明度」、系统强调色和深色模式。
  4. 展开搜索（`⌘F`），保持为空，点击画布，确认它自动收起。
  5. 在侧栏（含切换工作区）、文件列表和画布的空白处右键。点击外面或窗口失焦时，画布菜单关闭。
