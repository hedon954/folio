const storageKey = "folio.stylePanelCollapsed"
const collapsedClass = "folio-style-panel-collapsed"

let collapsed = readCollapsed()
let language = "en"
let button: HTMLButtonElement | null = null
let panelObserver: MutationObserver | null = null
let resizeObserver: ResizeObserver | null = null
let observedPanel: Element | null = null
let observedRoot: Element | null = null
let themeObserver: MutationObserver | null = null

export function installStylePanel() {
  if (button) return
  applyClass()
  const chrome = document.createElement("div")
  chrome.id = "folio-style-panel-chrome"
  button = document.createElement("button")
  button.type = "button"
  button.hidden = true
  button.innerHTML = '<svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><path d="M10 3.2 5.2 8 10 12.8" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></svg>'
  button.addEventListener("click", (event) => {
    event.preventDefault()
    event.stopPropagation()
    setCollapsed(!collapsed, true)
  })
  chrome.append(button)
  document.body.append(chrome)
  panelObserver = new MutationObserver(() => {
    sync()
    requestAnimationFrame(() => sync())
  })
  panelObserver.observe(document.documentElement, { childList: true, subtree: true })
  window.addEventListener("storage", (event) => {
    if (event.key !== storageKey) return
    setCollapsed(event.newValue === "1", false)
  })
  window.addEventListener("resize", () => place())
  document.addEventListener("pointerup", () => window.setTimeout(() => sync(), 40))
  document.addEventListener("keyup", () => window.setTimeout(() => sync(), 40))
  sync()
}

export function setStylePanelLanguage(code: string) {
  language = code
  updateLabel()
}

export function applyStylePanelCollapsed(value: boolean) {
  setCollapsed(value, false)
}

function setCollapsed(value: boolean, persist: boolean) {
  collapsed = value
  applyClass()
  if (persist) {
    writeCollapsed(value)
    window.webkit?.messageHandlers?.folioBridge?.postMessage({ type: "stylePanelCollapsed", collapsed: value })
  } else {
    writeCollapsed(value)
  }
  sync()
  window.setTimeout(() => place(), 260)
}

function sync() {
  const root = document.querySelector(".excalidraw")
  if (root !== observedRoot) {
    themeObserver?.disconnect()
    observedRoot = root
    if (root) {
      themeObserver = new MutationObserver(() => place())
      themeObserver.observe(root, { attributes: true, attributeFilter: ["class"] })
    }
  }
  const panel = document.querySelector(".excalidraw .selected-shape-actions")
  if (panel !== observedPanel) {
    resizeObserver?.disconnect()
    observedPanel = panel
    if (panel) {
      resizeObserver = new ResizeObserver(() => place())
      resizeObserver.observe(panel)
      panel.addEventListener("transitionend", () => place())
    }
  }
  place()
}

function place() {
  if (!button) return
  const panel = document.querySelector(".excalidraw .selected-shape-actions")
  const modalOpen = document.querySelector(".excalidraw .Modal") !== null
  if (!(panel instanceof HTMLElement) || modalOpen || !panel.isConnected) {
    button.hidden = true
    return
  }
  const card = panel.querySelector(".Island")
  const target = card instanceof HTMLElement ? card : panel
  const rect = target.getBoundingClientRect()
  const panelStyle = getComputedStyle(panel)
  const hiddenByCanvas = !collapsed && (!panel.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }) || panelStyle.display === "none" || panelStyle.visibility === "hidden" || Number(panelStyle.opacity) === 0)
  if (hiddenByCanvas || rect.width < 1 || rect.height < 1 || target.getClientRects().length === 0) {
    button.hidden = true
    return
  }
  button.hidden = false
  button.classList.toggle("is-collapsed", collapsed)
  button.classList.toggle("is-dark", document.querySelector(".excalidraw.theme--dark") !== null)
  const left = collapsed ? "8px" : `${Math.round(rect.right - 32)}px`
  const top = collapsed ? `${Math.round(rect.top)}px` : `${Math.round(rect.top + 6)}px`
  if (button.style.left !== left) button.style.left = left
  if (button.style.top !== top) button.style.top = top
  updateLabel()
}

function updateLabel() {
  if (!button) return
  const hide = language === "zh-CN" ? "收起样式面板" : language === "zh-TW" ? "收合樣式面板" : "Hide style panel"
  const show = language === "zh-CN" ? "显示样式面板" : language === "zh-TW" ? "顯示樣式面板" : "Show style panel"
  const label = collapsed ? show : hide
  button.setAttribute("aria-label", label)
  button.title = label
}

function applyClass() {
  document.documentElement.classList.toggle(collapsedClass, collapsed)
}

function readCollapsed(): boolean {
  try {
    return localStorage.getItem(storageKey) === "1"
  } catch {
    return false
  }
}

function writeCollapsed(value: boolean) {
  try {
    if (value) localStorage.setItem(storageKey, "1")
    else localStorage.removeItem(storageKey)
  } catch {
    // The in-memory choice still applies for this page.
  }
}
