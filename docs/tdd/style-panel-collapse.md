# 样式面板收起

- 状态：待评审
- 版本：未发布
- 需求：[PRD 006 — 样式面板收起](../prd/006-style-panel-collapse.md)
- 修订自：[拖拽移动](drag-move-and-style-panel.md)
- 依据：无

本文是尚未实现的设计。0.0.7 没有交付收起按钮，也没有 `Web/src/stylePanel.ts`。

## 实现边界

样式面板只在 Web 包里加一枚浮在检视器外面的按钮，不改画布格式、选区和保存。

Excalidraw 0.18 的属性检视器是 `.selected-shape-actions`，由 React 在有选区时挂上、没有选区时卸下。往它的 DOM 子节点里插按钮会被下一次渲染清掉。按钮放在 Excalidraw 外面。

新增 `Web/src/stylePanel.ts`，由 `Web/src/main.tsx` 在启动时调用一次 `installStylePanel()`。它在 `document.body` 上放一个 `#folio-style-panel-chrome`，里面只有一枚 `type="button"` 的按钮。用 `MutationObserver` 观察 `.excalidraw` 子树，判断 `.selected-shape-actions` 是否存在；存在时再挂 `ResizeObserver`。面板不存在时按钮 `hidden`。

收起类名 `folio-style-panel-collapsed` 加在 `document.documentElement` 上，不改 Excalidraw 根节点的 `className`。`Web/src/liquid-glass.css`：

- 收起时 `.selected-shape-actions` 使用 `translateX(calc(-100% - 24px))`、`visibility: hidden` 和 `pointer-events: none`，画布点击穿过原位置。
- 还原按钮固定在 `left: 8px`、`top: var(--folio-top-inset)`，尺寸 28×28，圆角与岛一致，背景用现有的 `--island-bg-color`。
- 展开时按钮改为绝对定位，贴在 `.selected-shape-actions` 的右上角内侧 6px。坐标来自 `getBoundingClientRect()`，在观察回调里更新。
- 按钮的层叠高于画布，低于 Excalidraw 的 `.Modal`。
- `@media (prefers-reduced-motion: reduce)` 去掉 `transform` 的过渡。降低透明度沿用文件里已有的不透明 `--island-bg-color`。

状态存在 `localStorage` 的 `folio.stylePanelCollapsed`，值为 `"1"` 或缺省。模块加载时若已是 `"1"`，先加上收起类名，再让面板出现，避免先闪出再收起。点击在收起与展开之间切换，并写回 `localStorage`。写入抛错时只保留内存中的当前值。监听 `storage` 事件，使同一源上的其他画布窗口同步。`LoopbackAssetServer` 的各画布页是同一个源，因此主窗口和独立窗口读到同一份值。

按钮的 `aria-label` 随 `excalidrawLanguage` 切换：`zh-CN` 为「收起样式面板」/「显示样式面板」，`zh-TW` 为「收合樣式面板」/「顯示樣式面板」，其余为 `Hide style panel` / `Show style panel`。点击时 `stopPropagation`，不改 Excalidraw 的 `appState`，因此不会走进 `onChange` 的保存。

一次成功的收起：选区使 `.selected-shape-actions` 出现，观察器把按钮放到它的右上角。点击后根元素带上收起类名，面板让出画面，按钮改到左边界。取消选区后面板节点消失，按钮隐藏。再次选中时类名还在，面板保持让出，按钮直接出现在左边界。

## 失败与恢复

- **`localStorage` 不可用。** 本次运行仍可收起和展开。重新加载画布页后类名不存在，面板按展开出现。
- **Web 进程重载。** `installStylePanel()` 随页面再跑一遍，从 `localStorage` 恢复类名。不向原生桥要这份状态。

## 验证

不要为样式面板的布尔开关或按钮文案加测试。按钮位置是协作行为，实现之后放到运行中的应用里按 PRD 006 的验收清单看。
