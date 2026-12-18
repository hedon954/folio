# 拖拽移动

- 状态：已接受
- 版本：0.0.7
- 需求：[PRD 005 — 拖拽移动](../prd/005-drag-move-and-style-panel.md)
- 修订自：无
- 后续修订：[样式面板收起](style-panel-collapse.md)
- 依据：无

## 实现边界

拖拽不改画布格式、排序和素材库，沿用 `WorkspaceStore.move` 的落盘和引用改写。样式面板收起尚未实现，设计见 [样式面板收起](style-panel-collapse.md)。

### 拖拽移动

macOS 三栏笔记与文件管理应用（Apple Notes、Finder、Apple Mail、Bear、Things 3）的标准做法是侧栏使用原生 AppKit `NSOutlineView`（`.sourceList` 样式），文件列表通过原生 `NSDraggingSession` 发起拖拽，完全交由 WindowServer 与 AppKit 负责预览合成、目标高亮、悬停展开、边缘自动滚动与取消回弹，不自绘覆盖层，也不改用抓手光标或底部弹窗式落点区。

- **原生侧栏（`App/UI/SidebarOutlineView.swift`、`App/UI/SidebarOutlineCells.swift`、`App/UI/SidebarOutlineMenus.swift`）**：用 `NSViewRepresentable` 封装透明 `NSScrollView` + `SidebarNSOutlineView`（`style = .sourceList`）。`SidebarOutlineCoordinator` 按规范化路径缓存引用稳定的 `SidebarItem` 节点，保持展开态、选中态、滚动位置和就地重命名在刷新间不丢失。单根目录时顶层直接显示子文件夹；多根目录时根目录以 `.isGroupItem` 分组标题显示。行内使用原生 `NSTableCellView`（绑定 `imageView` 与 `textField` 及右侧等宽数字计数，自动适配 Tahoe 选中反白与原生行拖拽图像），并在重命名期间就地切换为 `RenameTextField`（保留文件夹图标、计数与 PRD 004 的点击外部提交规则）。
- **私有应用内剪贴板类型与原生文件卡片拖拽（`App/UI/WorkspaceDrag.swift`）**：`WorkspaceDragPasteboard.itemType` 使用应用内私有 `NSPasteboard.PasteboardType("top.hedon.folio.workspace-item")`，且 `sourceOperationMaskFor` 仅在 `.withinApplication` 返回 `.move`（外部返回 `[]`），彻底隔离 Finder 外部拖入/拖出并避免误导性的绿色 `+` 复制角标。`CanvasFileCardRow` 上叠加 `FileCardDragSource`（仅在无 `Control` 键的左键事件里命中，悬停、右键菜单、滚轮与 VoiceOver 原样穿透到 SwiftUI）：移动不足 `4pt` 松手触发打开（支持 `⌘ + 点击` 新标签），达到 `4pt` 后通过 `beginDraggingSession(with:event:source:)` 以卡片原始 `bounds` 和按下事件启动原生 `NSDraggingSession`，将当前卡片本身渲染成带轻阴影的半透明浮层，从鼠标按下的精确抓取点无缝抬起；源卡片柔和降不透明度（`0.45`）。
- **原生目标高亮、根目录放下与自动展开**：`NSOutlineViewDataSource` 的 `outlineView(_:pasteboardWriterForItem:)` 使所有非分组标题、非重命名中的文件夹行原生可拖。`outlineView(_:validateDrop:proposedItem:proposedChildIndex:)` 先按指针所在行将行间缝隙重定位到实际悬停的文件夹行（避免滑过行缝时误闪根目录环），仅在指针落到所有行下方的空白区且单根目录时重定位为 `setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)`（多根目录时仅接受落在对应分组标题上），始终使用 `NSOutlineViewDropOnItemIndex` 让 AppKit 原生绘制系统圆角目标环，并自动获得系统级折叠文件夹悬停闪烁展开（含 Force Click）和列表边缘自动滚动。`WorkspaceMove.verdict` 为 `.unchanged` / `.descendant` / `.protectedRoot` 时返回 `[]`（无高亮、松手平滑滑回）；`.move` 与 `.alreadyExists` 返回 `.move`，在 `acceptDrop` 中完成移动或在同名冲突时提示错误并返回 `false` 让系统滑回原位。

`App/Core/Workspace/WorkspaceMove.swift` 提供纯函数 `WorkspaceMove.plan(item:into:occupied:)` 和 `WorkspaceMove.verdict(item:into:isProtectedRoot:occupied:)`。`occupied` 由调用方传入，测试不碰磁盘：

- 目标文件夹的标准路径等于该项自身或该项的当前父目录：`.unchanged`（不触发同名冲突，也不报错）。
- `FileNameRules.rejectMove` 拒绝的自身子孙：抛出 `FolioError.moveIntoDescendant`（verdict 为 `.descendant`）。
- 拼出来的目标路径与该项不同且 `occupied` 为真：抛出 `FolioError.alreadyExists`（verdict 为 `.alreadyExists`）。
- 其余：`.move(URL)`，URL 是目标文件夹加上原来的最后路径分量。

`WorkspaceStore.move` 先算这份计划。`.unchanged` 直接返回原 URL，不调用 `moveItem`，不 `refresh`。根目录保护仍由 `protect` 在计划之前拒绝，侧栏本来也没有根目录行可拖。

`WorkspaceFileGuard.prepareFileOperation` 改为 `async -> Bool`。`DocumentCoordinator` 里，路径等于源路径或以 `源路径/` 为前缀的每个已打开会话都调用 `flushForClose()`；有一个返回 `false` 就返回 `false`。没有打开的会话时返回 `true`。`createCanvas`、`rename`、`trash` 继续忽略这个布尔值，维持它们现在的冲突行为。只有 `move` 在得到 `false` 时抛出新的 `FolioError.moveBlockedByConflict`，文案是 `Resolve the file conflict before moving.`，并写入 `Resources/Localizable.xcstrings` 的 `zh-Hans`（请先处理文件冲突，再移动。）和 `zh-Hant`（請先處理檔案衝突，再移動。）。此时还没有 `moveItem`。

`moveItem` 成功之后：

- `noteMoved` 仍调用一次，参数是被拖的那一个 URL 和它的新 URL。`DocumentCoordinator.noteMoved` 处理路径等于源路径或以 `源路径/` 为前缀的所有会话，新 URL 用已经存在的 `ExcalidrawReferences.relocated`。会话字典、主窗口标签、独立窗口和当前标签的更新方式与移动单个文件相同。`onFileMoved` 仍只发这一次，`rewriteReferences` 因此按文件夹前缀改写引用。
- `selectedFolder`（规范为目录 URL，保证与 `FolderNode.url` 的 `.tag` 完全相等）和 `expandedFolders` 里落在该前缀上的路径用同一个 `relocated` 改写；文件移动同时就地更新内存中的 `canvasesByFolder` 再调用 `refresh()`，使列表与角标立即平滑更新，消除异步扫描前的空窗跳变。
- 被移动的是文件夹时，把目标的各级祖先放进 `expandedFolders`（`FolderReveal.ancestorPaths` 已有），并发布一个不写入偏好的 `pendingReveal`。`SidebarPane` 已有的 `ScrollViewReader` 在它变化时滚到新行，滚完清空。被移动的是文件时不设置 `pendingReveal`，也不改当前选中文件夹，除非选中路径本身落在被移动的前缀上。

一次成功的文件拖拽：

1. 在文件卡片上按下并拖动至少 `4pt`，`FileCardDragSource` 通过 `beginDraggingSession` 从鼠标按下的精确抓取点无缝抬起该卡片的半透明副本，源卡片轻柔变淡。
2. 拖到侧栏 `NSOutlineView` 的目标文件夹行上，`validateDrop` 命中该行并返回 `.move`，系统自动绘制原生的圆角目标环（悬停在折叠父文件夹上自动闪烁展开）。
3. 松手后 `acceptDrop` 触发 `workspace.move`，刷盘并调用 `moveItem`，`noteMoved` 把活跃会话指到新路径，`rewriteReferences` 改写干净的来源文件。
4. 文件列表在首帧平滑移除该卡片，目标文件夹角标立即更新；随后 `refresh()` 以磁盘快照兜底。

一次成功的文件夹拖拽由 `NSOutlineView` 的 `pasteboardWriterForItem` 原生发起，走同一套 `validateDrop` / `acceptDrop` 与 `workspace.move`；拖到单根目录的侧栏底部空白处（或多根目录的对应分组标题）即可移回根目录。

## 失败与恢复

- **放回当前父目录。** `plan` 返回 `.unchanged`。不调用 `moveItem`，不提示，选中和展开集合不变。
- **目标同名或移入自身。** 放下回调里的 `plan` 抛错，显示既有的 `alreadyExists` 或 `moveIntoDescendant` 文案，并返回 `false`。磁盘路径不变，拖拽弹回。异步的 `move` 不会开始。
- **冲突或刷盘失败。** 放下回调已经返回 `true`。`prepareFileOperation` 返回 `false` 后提示 `moveBlockedByConflict`。已经刷成功的画布保持保存结果，文件夹或文件仍在原路径。冲突横幅不因这次拖拽消失。
- **`moveItem` 在计划通过之后失败。** 不调用 `noteMoved`，不改选中和展开集合。提示 `localizedDescription`。原路径还在。
- **移动文件夹时半路刷新。** 展开路径和选中路径在 `refresh` 之前改写，新树按新路径恢复展开。`pendingReveal` 不写入 `UserDefaults`，重启后不会再滚一次。
- **引用来源处于冲突。** 沿用 `rewriteReferences`：跳过该文件，移动照常完成，这条引用在下次编目里显示为不可用。

移动失败不会自动重试，也不会删除源文件。

## 验证

新增 `Tests/CoreTests/WorkspaceMoveTests.swift`，只覆盖 `WorkspaceMove.plan`。在内存里构造文件 URL，`occupied` 用闭包表示，不创建临时目录。断言四件事：父目录与当前父目录相同得到 `.unchanged`；目标最后路径分量被另一个路径占用时抛出 `FolioError.alreadyExists`；目标是文件夹自己或它的子孙时抛出 `FolioError.moveIntoDescendant`；空闲的另一文件夹得到拼接后的目标 URL。这就是新的移动计划。

不要再为 `ExcalidrawReferences.relocated` 或文件夹名称排序加测试。前缀改写已经由 `ExcalidrawReferenceTests` 覆盖。会话跟随和侧栏滚入是协作行为，放到运行中的应用里按 PRD 005 的验收清单看。

`make verify` 是格式、SwiftLint、Web 包和测试套件（含 `WorkspaceMoveTests`）的通过门槛。Issue 7 的性能脚本不在范围内，不要添加。
