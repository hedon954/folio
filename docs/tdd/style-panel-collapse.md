# 样式面板收起

- 状态：已接受
- 版本：0.0.8
- 需求：[PRD 006 — 样式面板收起](../prd/006-style-panel-collapse.md)
- 修订自：[拖拽移动](drag-move-and-style-panel.md)
- 依据：无

## 实现边界

样式面板只在 Web 包里加一枚浮在检视器外面的按钮，不改画布格式、选区和保存。收起选择由原生偏好保存，因为画布页的回环端口每次启动都会变，页面 `localStorage` 跨不过这次重启。

Excalidraw 0.18 的属性检视器是 `.selected-shape-actions`，由 React 在有选区时挂上、没有选区时卸下。往它的 DOM 子节点里插按钮会被下一次渲染清掉。按钮放在 Excalidraw 外面。

`Web/src/stylePanel.ts` 由 `Web/src/main.tsx` 在启动时调用一次 `installStylePanel()`。它在 `document.body` 上放一个 `#folio-style-panel-chrome`，里面只有一枚 `type="button"` 的按钮。用 `MutationObserver` 观察子树，判断 `.selected-shape-actions` 是否存在；存在时再挂 `ResizeObserver`。面板不存在，或画布上有 `.Modal` 时，按钮 `hidden`，这样按钮不会盖住对话框。

收起类名 `folio-style-panel-collapsed` 加在 `document.documentElement` 上，不改 Excalidraw 根节点的 `className`。`Web/src/liquid-glass.css`：

- 收起时 `.selected-shape-actions` 使用 `translateX(calc(-100% - 24px))`、`opacity: 0` 和 `pointer-events: none`。面板里的按钮自己写了 `visibility: visible`，所以收起时还要把这块面板及其后代的 `visibility` 设为 `hidden`，否则复制、删除这些按钮会留在画面上。画布点击穿过原位置。
- 还原按钮固定在 `left: 8px`，`top` 与面板顶部对齐，尺寸 24×24。收起后它留在左边界，使用玻璃背景，方便找到。
- 展开时按钮放在可见卡片（`.selected-shape-actions` 里的 `.Island`）右上角内侧，背景透明，只显示箭头，避免和面板自己的玻璃叠在一起看不清。坐标来自这块卡片的 `getBoundingClientRect()`。滑动动画结束后再量一次，避免按钮停在平移过程中的位置。收起后仍用这块卡片的 `top`，因为横向平移不改变顶部。
- 按钮的层叠高于画布界面层（Excalidraw 的 `--zIndex-layerUI` 为 4）。对话框打开时按钮隐藏，避免盖住模态层。
- `@media (prefers-reduced-motion: reduce)` 去掉 `transform` 的过渡。降低透明度时按钮改为不透明表面。

`DocumentSession` 在 `load` 里带上 `stylePanelCollapsed`，值来自 `StylePanelPreference`（`UserDefaults` 键 `stylePanelCollapsed`）。页面点击按钮后向 `folioBridge` 发送 `stylePanelCollapsed`。`DocumentCoordinator` 把新值发给每一个已打开的画布，包括主窗口和独立窗口。页面收到 `setStylePanelCollapsed` 后只改显示，不再回传。

同一次启动里，页面仍把选择写入 `localStorage` 的 `folio.stylePanelCollapsed`，值为 `"1"` 或缺省，并监听 `storage`，以便同一端口上的页面重载先按上次选择出现。原生 `load` 到达后以偏好为准。写入 `localStorage` 抛错时只保留内存中的当前值。

按钮的 `aria-label` 随画布语言切换：`zh-CN` 为「收起样式面板」/「显示样式面板」，`zh-TW` 为「收合樣式面板」/「顯示樣式面板」，其余为 `Hide style panel` / `Show style panel`。`main.tsx` 在语言变化时调用 `setStylePanelLanguage`。点击时 `stopPropagation`，不改 Excalidraw 的 `appState`，因此不会走进 `onChange` 的保存。

一次成功的收起：选区使 `.selected-shape-actions` 出现，观察器把按钮放到它的右上角。点击后根元素带上收起类名，面板让出画面，按钮改到左边界，偏好写成已收起，其他画布窗口跟着收起。取消选区后面板节点消失，按钮隐藏。再次选中时类名还在，面板保持让出，按钮直接出现在左边界。

## 失败与恢复

- **`localStorage` 不可用。** 本次页面仍可收起和展开。原生偏好仍能在下次启动时恢复。
- **偏好读不到。** `UserDefaults` 缺省为展开。
- **Web 进程重载。** 页面先从同一端口的 `localStorage` 恢复，随后 `load` 再用偏好校正。不把收起写进画布文件。

## 验证

不要为样式面板的布尔开关或按钮文案加测试。按钮位置和跨窗口同步是协作行为，放到运行中的应用里按 PRD 006 的验收清单看。退出再打开后，已收起的选择仍在。
