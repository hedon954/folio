# 文件列表顺序与就地重命名

- 状态：已接受
- 版本：0.0.6
- 需求：[PRD 004 — 文件列表顺序与就地重命名](../prd/004-file-list-order-and-rename.md)
- 修订自：无
- 依据：无

## 实现边界

文件即真相、重命名校验、拒绝覆盖、引用改写和搜索排序保持原样。本设计改变中间列如何排列画布，以及现有的重命名会话如何取得焦点、如何绘制文件夹行。

`WorkspaceScanner` 已经把 `contentModificationDate` 读进 `CanvasFile.modified`，并显示在卡片上。两处排序都按显示名：`canvases(in:)`，以及 `scanTree` 里的画布那一半。`WorkspaceStore.canvases(in:)` 返回 `scanTree` 缓存的快照；缓存未命中时调用 `canvases(in:)`。这两条路径必须共用同一个排序函数，避免未命中时的顺序和快照不一致。

在 `App/Core/Workspace/WorkspaceScanner.swift` 里、`CanvasFile` 旁边增加纯函数 `CanvasOrder.byRecency(_:)`。它返回一个新数组：

- 有修改时间的文件排在没有修改时间的文件前面。
- 两份都有时间时，较新的在前。时间相同不能留给目录枚举的原始顺序。
- 时间相同的文件，以及都没有时间的文件，按 `name.localizedStandardCompare` 升序。`name` 是 `CanvasFile` 上已经存好的主文件名。
- 文件夹节点仍按现有规则，在 `scanTree` 和 `childFolders` 里对 `FolderNode.name` 做 `localizedStandardCompare`。

`canvasFiles(under:)` 会走过 `canvases(in:)`，因此遍历顺序会变。调用方必须在不采用「最近修改在前」的前提下保持正确：

- `WorkspaceSearchEngine` 发布前已经按标题排序。保留这个排序。`MainSplitView.visibleFiles` 把搜索命中映射成 `modified: nil` 的 `CanvasFile`，不要对搜索结果再跑 `CanvasOrder`。
- `ExcalidrawReferences.catalog` 把入向条目按名称重排，出向条目保持文档顺序。两处都保留。

视图代码不再对文件夹列表排序。`CanvasBrowser` 按 `visibleFiles` 已经排好的顺序渲染 `files`。

### 重命名会话

`AppEnvironment.create` 已经在 `createCanvas` 或 `createFolder` 之后调用 `beginRename`。`StemField` 已经会选中主文件名，并在 Return、Escape 或 `controlTextDidEndEditing` 时提交。这个字段是在 `makeNSView` 里创建的 `NSTextField`。它获取焦点的唯一尝试是一次 `DispatchQueue.main.async`；`window` 仍为 nil 时这次尝试什么也不做，`updateNSView` 又是空的。新文件行要等 `WorkspaceStore.refresh()` 里脱离出去的快照回来才插入，所以那次尝试发生在字段进入窗口之前。用户看得到带边框的字段，字段编辑器从未启动，主文件名也没有被选中。这就是新建文件的缺陷。

SwiftUI 拆掉这个表示时，`controlTextDidEndEditing` 也会提交。随后的快照（创建调用和目录监听都会刷新）可能重建这一行，把没改过的默认名提交掉，并在用户键入之前清掉 `renaming`。

在 `AppEnvironment` 里保持一次重命名会话：`renaming` 加上 `renameText`。`StemField` 绑定 `renameText`，并通过已经会在重建前发生的 `controlTextDidChange` 报告编辑。字段按下面调整。

- 每个字段实例在自己拥有窗口时尝试成为第一响应者（`viewDidMoveToWindow`），并在 `updateNSView` 里重复，直到 `makeFirstResponder` 成功。尝试推迟到下一回合，让 SwiftUI 先把视图插入完成。不要在每次按键时再调用。快照之后换上的字段是新实例，重新做同一次尝试。
- 选区使用会话里保存的 UTF-16 范围，不用 `String.count`。`beginRename` 通过 `RenameStem.range` 把这个范围设成主文件名：画布文件去掉 `.excalidraw`，文件夹用整个名称，并夹在字段字符串的长度以内。编辑器开始时，字段应用保存的范围。字段离开窗口前，把当前选区写回会话。后来的快照创建的字段应用这份范围，因此刷新不会重新选中最初的主文件名，也不会挪动用户已经放过的插入点。
- 在 `dismantleNSView` 里，于字段结束编辑之前把协调器标为无效。该标志置位时，`controlTextDidEndEditing` 既不提交也不取消。Return 提交，Escape 取消。字段成为第一响应者之后，本地鼠标监视器在点击字段以外时提交当前文字，文件和文件夹相同：其他文件、列表空白处、侧栏、文件夹和画布都算字段以外。点击仍然交给原来的目标，所以选中另一个文件会先保存名称再打开它。列表重建仍然不提交。
- 磁盘状态仍只由 `commitRename` 和 `cancelRename` 写入。名称没变时仍走 `destination.path == url.path` 的现有路径，不发生移动。`pendingOpenAfterRename` 在新建画布的重命名结束之后仍然打开画布，包括 Escape，以及一次失败的重命名但原路径仍然存在的情况。

`create` 在 `beginRename` 之前清除正在进行的搜索，因此 `visibleFiles` 是将会包含新文件的文件夹列表。在搜索命中上显式选择「重命名」不清除查询，那一行已经在屏幕上。

新建文件夹时，`create` 在 `beginRename` 之前用 `WorkspaceStore.setFolderExpanded(_:true)` 展开父文件夹。展开工作区根目录没有额外效果：根目录不是可展开的行。`SidebarPane` 已经有 `ScrollViewReader`，行 id 是 `node.url.path`。`CanvasBrowser` 需要一个 reader，并在每张卡片上使用稳定的 `file.url.path`。`renaming` 已设置且这个 id 存在时，把它滚入可见区域。行当时还不在树里的话，下一个快照之后再试一次。

### 文件夹行外观

`FolderRow` 把 `Label` 换成含有第二个文件夹图标和拉满宽度的 `StemField` 的 `HStack`，并丢掉 `.badge`。该文件夹被选中时，行的 `.tag` 与 `folderSelection` 一致，于是侧栏把强调色胶囊画过被拉长的字段，被强调的行再把字段文字翻成选中标签的颜色。

- 重命名期间始终显示同一个文件夹 `Label` 图标槽，以及同一个 `.badge(workspace.canvases(in:).count)`。
- `StemField` 的侧栏形态使用小控件尺寸、单行、截断、圆角边框、`textColor = .labelColor`、`drawsBackground = true`、`backgroundColor = .textBackgroundColor`。水平拥抱优先级为 `.required`，边框包住名称，而不是整行。在 `viewDidMoveToSuperview` 和布局时把 `cell?.backgroundStyle` 设为 `.normal`，避免被强调的容器把文字重新涂色。
- `CanvasFileCardRow` 使用的卡片形态保持现在的边框字段。它只增加上面的焦点、主文件名选区和 dismantle 行为。
- `renaming` 就是当前选中的文件夹时，`SidebarPane.folderSelection` 的 getter 返回 nil，列表因此不画胶囊。这次会话期间，setter 忽略写入 nil，并保持 `WorkspaceStore.selectedFolder` 不变。写入非 nil 仍然会改变选中的文件夹。会话结束之后，getter 再次返回 `selectedFolder`。

整个会话期间，`selectedFolder` 仍是中间列的数据来源。

### 一次成功的新建

1. `newCanvas` 或 `newFolder` 运行 `create`。
2. 用现有的唯一 `Untitled` 名称创建文件或目录。`refresh()` 开始一次脱离的扫描。监听器可能再开始一次。两次扫描都不写 `renaming`。
3. 搜索被清除。若是文件夹，父文件夹被展开。
4. `beginRename` 保存规范化 URL、完整的最后路径分量，以及初始的主文件名范围。
5. 快照替换 `canvasesByFolder` 或 `roots`。`CanvasOrder` 把新画布放在它所在文件夹的第一位。新行出现，滚入可见区域，字段成为第一响应者，主文件名被选中。
6. 用户键入并按 Return。`commitRename` 结束会话，路径有变化时在磁盘上重命名，然后在当前视图打开新画布。Escape 结束会话且不移动文件，仍然打开新画布。新建文件夹不打开画布。

## 失败与恢复

- **创建抛错。** `create` 显示 `alertMessage`，不调用 `beginRename`。没有进入重命名的对象。
- **名称不合法或目标已被占用。** `workspace.rename` 抛错，`commitRename` 显示错误，原来的 URL 留在磁盘上。若这次会话是新建画布且该 URL 仍然存在，则打开它。不会写下第二条路径。
- **键入过程中快照重建。** dismantle 不提交。新字段绑定同一份 `renameText`，并再次成为第一响应者。磁盘名保持提交前的名字。
- **选中高亮被抑制。** 列表写入 nil 不会清掉 `selectedFolder`，中间列不会变成空的 “No Folder Selected”。改选另一个文件夹仍然会更新 `selectedFolder`。
- **字段还开着就退出。** 未提交的字符只活在 `renameText` 里，不写到旁路文件。字段仍在窗口中时，若 AppKit 结束编辑，就走现有的提交路径和通常的校验。从未提交成功的名称留在磁盘上的原名。重新打开后，文件按修改时间排列。
- **没有修改时间。** 文件仍然列出，排在该文件夹里所有有时间的文件之后。

重命名失败不会自动重试，也不会删除新文件。

## 验证

为 `CanvasOrder.byRecency` 增加 `Tests/CoreTests/CanvasOrderTests.swift`。在内存里构造 `CanvasFile`，不碰磁盘。断言三种结果：较新的日期在较旧的日期前面；nil 日期排在每一个有日期的文件后面；相同日期（含两个都是 nil）即使输入数组被反过来，也按 `name` 的 `localizedStandardCompare` 排列。这就是排序规则。不要再加测试去复述文件夹的名称排序、搜索标题排序，或 `StemField` 的 AppKit 调用。

Issue 7 的性能脚本和基准不在范围内，不要添加。

在运行中的应用里按 PRD 004 的验收清单检查：对照卡片副标题的修改时间顺序、保存后该画布回到顶部、文件夹和搜索结果仍按名称、`⌘N` 后焦点选中主文件名、Escape 保留默认名并打开文件、搜索中新建、在已折叠的父文件夹里新建文件夹、侧栏字段的图标、数量和标签色边框、重命名当前选中文件夹时文件列表仍然有内容、名称冲突，以及字段打开时发生一次刷新。

`make verify` 是格式、SwiftLint、Web 包和测试套件（含 `CanvasOrderTests`）的通过门槛。
