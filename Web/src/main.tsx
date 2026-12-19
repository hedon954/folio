import "./assetPath"
import { Excalidraw, MainMenu, exportToBlob, exportToCanvas, exportToSvg, restoreAppState, restoreElements } from "@excalidraw/excalidraw"
import "@excalidraw/excalidraw/index.css"
import "./liquid-glass.css"
import { Component, useCallback, useEffect, useRef, useState, type ReactNode } from "react"
import { createRoot } from "react-dom/client"
import { resolveExportElements } from "./exporter"
import { excalidrawLanguage, excalidrawLinksTitle } from "./language"
import { captureExtras, sameWatchedAppState, sceneFingerprint, serializeScene, usableFontFamily, type SceneAppState, type SceneElement } from "./scene"
import { applyStylePanelCollapsed, installStylePanel, setStylePanelLanguage } from "./stylePanel"

type BinaryFiles = Record<string, { id: string; dataURL: string; mimeType: string }>

type Inbound = {
  type: string
  sessionId?: string
  epoch?: number
  sceneJson?: string
  theme?: "light" | "dark"
  accentColor?: string
  libraryItems?: string
  requestId?: string
  action?: string
  format?: string
  scope?: string
  background?: string
  embedScene?: boolean
  preferredFontFamily?: number
  language?: string
  key?: string
  value?: unknown
  save?: boolean
  topInset?: number
  tool?: string
  stylePanelCollapsed?: boolean
}

declare global {
  interface Window {
    __FOLIO_RECEIVE__?: (message: Inbound) => void
    webkit?: { messageHandlers?: { folioBridge?: { postMessage: (payload: unknown) => void } } }
  }
}

const UI_OPTIONS = {
  canvasActions: {
    loadScene: false,
    saveToActiveFile: false,
    export: false,
    saveAsImage: false,
    toggleTheme: false,
  },
  welcomeScreen: false,
} as const

type ErrorBoundaryProps = {
  onError: (error: Error) => void
  children: ReactNode
}

type ErrorBoundaryState = {
  hasError: boolean
}

class CanvasErrorBoundary extends Component<ErrorBoundaryProps, ErrorBoundaryState> {
  state: ErrorBoundaryState = { hasError: false }

  static getDerivedStateFromError(): ErrorBoundaryState {
    return { hasError: true }
  }

  componentDidCatch(error: Error) {
    this.props.onError(error)
  }

  render() {
    if (this.state.hasError) return null
    return this.props.children
  }
}

const root = document.getElementById("root")
if (!root) throw new Error("Missing root")
installStylePanel()
createRoot(root).render(<CanvasApp />)

function watchedState(appState: Record<string, unknown> | undefined): SceneAppState {
  return {
    viewBackgroundColor: typeof appState?.viewBackgroundColor === "string" ? appState.viewBackgroundColor : "#ffffff",
    gridSize: typeof appState?.gridSize === "number" ? appState.gridSize : null,
    gridStep: typeof appState?.gridStep === "number" ? appState.gridStep : null,
    gridModeEnabled: typeof appState?.gridModeEnabled === "boolean" ? appState.gridModeEnabled : false,
  }
}

function CanvasApp() {
  const apiRef = useRef<any | null>(null)
  const readySentRef = useRef(false)
  const sessionIdRef = useRef("web")
  const epochRef = useRef(0)
  const extrasRef = useRef<Record<string, unknown>>({})
  const sourceRef = useRef("https://excalidraw.com")
  const lastFingerprintRef = useRef<string | null>(null)
  const lastElementsRef = useRef<readonly SceneElement[] | null>(null)
  const lastAppStateRef = useRef<SceneAppState | null>(null)
  const lastFilesRef = useRef<unknown>(null)
  const applyingLoad = useRef(false)
  const lastFontRef = useRef<number | null>(null)
  const lastToolStateRef = useRef<string>("")
  const timerRef = useRef<number | null>(null)
  const queueRef = useRef<Inbound[]>([])
  const [theme, setTheme] = useState<"light" | "dark">("light")
  const [langCode, setLangCode] = useState(() => excalidrawLanguage(navigator.language))

  useEffect(() => {
    setStylePanelLanguage(langCode)
  }, [langCode])

  const handleRenderError = useCallback((error: Error) => {
    if (timerRef.current) {
      window.clearTimeout(timerRef.current)
      timerRef.current = null
    }
    post({
      type: "error",
      sessionId: sessionIdRef.current,
      epoch: epochRef.current,
      message: error.message || "The drawing engine failed.",
    })
  }, [])

  const applyMessage = useCallback((api: any, message: Inbound) => {
    switch (message.type) {
      case "load":
        if (message.language) setLangCode(excalidrawLanguage(message.language))
        if (typeof message.stylePanelCollapsed === "boolean") applyStylePanelCollapsed(message.stylePanelCollapsed)
        loadScene(api, message)
        break
      case "setStylePanelCollapsed":
        if (typeof message.stylePanelCollapsed === "boolean") applyStylePanelCollapsed(message.stylePanelCollapsed)
        break
      case "setLanguage":
        if (message.language) setLangCode(excalidrawLanguage(message.language))
        break
      case "setAppearance":
        if (message.accentColor) applyAccent(message.accentColor)
        if (message.theme === "light" || message.theme === "dark") {
          setTheme(message.theme)
          api.updateScene?.({ appState: { theme: message.theme } })
        }
        break
      case "setInsets":
        if (typeof message.topInset === "number") applyTopInset(message.topInset)
        break
      case "setTool":
        if (message.tool) {
          api.setActiveTool?.({ type: message.tool })
          publishToolState(api.getAppState?.(), lastToolStateRef)
        }
        break
      case "toggleToolLock": {
        const current = api.getAppState?.()?.activeTool
        if (current) {
          api.setActiveTool?.({ ...current, locked: !current.locked })
          publishToolState(api.getAppState?.(), lastToolStateRef)
        }
        break
      }
      case "flush":
        if (timerRef.current) {
          window.clearTimeout(timerRef.current)
          timerRef.current = null
        }
        post({
          type: "flushed",
          sessionId: sessionIdRef.current,
          epoch: epochRef.current,
          requestId: message.requestId,
          sceneJson: currentJSON(api),
          isDirty: true,
        })
        break
      case "command":
        runCommand(api, message.action)
        break
      case "syncLibrary":
        api.updateLibrary?.({ libraryItems: parseLibrary(message.libraryItems), openLibraryMenu: false })
        break
      case "exportRequest":
        void exportScene(api, message)
        break
      case "setExtra":
        if (message.key) {
          if (message.value == null) delete extrasRef.current[message.key]
          else extrasRef.current[message.key] = message.value
          if (message.save === true) {
            post({ type: "change", sessionId: sessionIdRef.current, epoch: epochRef.current, sceneJson: currentJSON(api) })
          }
        }
        break
      default:
        break
    }
  }, [])

  useEffect(() => {
    const deliver = (message: Inbound) => {
      const api = apiRef.current
      if (!api) {
        queueRef.current.push(message)
        return
      }
      applyMessage(api, message)
    }
    window.__FOLIO_RECEIVE__ = deliver
    return () => {
      window.__FOLIO_RECEIVE__ = undefined
      if (timerRef.current) {
        window.clearTimeout(timerRef.current)
        timerRef.current = null
      }
    }
  }, [applyMessage])

  const handleAPI = useCallback(
    (api: any) => {
      apiRef.current = api
      const queued = queueRef.current
      queueRef.current = []
      for (const message of queued) applyMessage(api, message)
      if (!readySentRef.current) {
        readySentRef.current = true
        post({ type: "ready", sessionId: sessionIdRef.current })
      }
    },
    [applyMessage],
  )

  return (
    <CanvasErrorBoundary onError={handleRenderError}>
      <Excalidraw
        langCode={langCode}
        theme={theme}
        excalidrawAPI={handleAPI}
        onChange={(elements: any, appState: any, files: any) => {
          publishToolState(appState, lastToolStateRef)
          if (applyingLoad.current || lastFingerprintRef.current === null) return
          const family = appState?.currentItemFontFamily
          if (typeof family === "number" && family !== lastFontRef.current) {
            lastFontRef.current = family
            post({ type: "fontFamily", family })
          }
          const nextAppState = watchedState(appState)
          if (
            elements === lastElementsRef.current &&
            files === lastFilesRef.current &&
            lastAppStateRef.current !== null &&
            sameWatchedAppState(lastAppStateRef.current, nextAppState)
          ) {
            return
          }
          const nextElements = Array.from(elements ?? []) as SceneElement[]
          const nextFingerprint = sceneFingerprint({
            elements: nextElements,
            appState: nextAppState,
            fileIds: Object.keys(files ?? {}),
          })
          const changed = nextFingerprint !== lastFingerprintRef.current
          lastElementsRef.current = elements ?? null
          lastFilesRef.current = files ?? null
          lastAppStateRef.current = nextAppState
          lastFingerprintRef.current = nextFingerprint
          if (!changed) return
          const sid = sessionIdRef.current
          const ep = epochRef.current
          post({ type: "dirty", sessionId: sid, epoch: ep })
          if (timerRef.current) window.clearTimeout(timerRef.current)
          timerRef.current = window.setTimeout(() => {
            if (sessionIdRef.current !== sid || epochRef.current !== ep) return
            post({ type: "change", sessionId: sid, epoch: ep, sceneJson: currentJSON(apiRef.current) })
          }, 350)
        }}
        onLinkOpen={(_element, event) => {
          event.detail.nativeEvent.preventDefault()
        }}
        UIOptions={UI_OPTIONS}
      >
        <MainMenu>
          <MainMenu.DefaultItems.LoadScene />
          <MainMenu.DefaultItems.SaveToActiveFile />
          <MainMenu.DefaultItems.SearchMenu />
          <MainMenu.DefaultItems.Help />
          <MainMenu.DefaultItems.ClearCanvas />
          <MainMenu.Separator />
          <MainMenu.Group title={excalidrawLinksTitle(langCode)}>
            <MainMenu.DefaultItems.Socials />
          </MainMenu.Group>
          <MainMenu.Separator />
          <MainMenu.DefaultItems.ToggleTheme />
          <MainMenu.DefaultItems.ChangeCanvasBackground />
        </MainMenu>
      </Excalidraw>
    </CanvasErrorBoundary>
  )

  function loadScene(api: any, message: Inbound) {
    applyingLoad.current = true
    if (timerRef.current) {
      window.clearTimeout(timerRef.current)
      timerRef.current = null
    }
    if (message.sessionId) sessionIdRef.current = message.sessionId
    if (typeof message.epoch === "number") epochRef.current = message.epoch
    try {
      const parsed = JSON.parse(message.sceneJson || "{}") as Record<string, unknown>
      extrasRef.current = captureExtras(parsed)
      if (typeof parsed.source === "string") sourceRef.current = parsed.source
      const rawElements = Array.isArray(parsed.elements) ? (parsed.elements as SceneElement[]) : []
      const elements = restoreElements(rawElements as never, null, {
        repairBindings: true,
        refreshDimensions: false,
      }) as unknown as SceneElement[]
      const rawAppState = (parsed.appState as Record<string, unknown>) ?? {}
      const preferred = usableFontFamily(message.preferredFontFamily, elements)
      const files = (parsed.files as BinaryFiles) ?? {}
      const fileValues = Object.values(files)
      if (fileValues.length > 0) {
        api.addFiles(fileValues as never)
      }
      const nextTheme = message.theme ?? "light"
      if (message.accentColor) applyAccent(message.accentColor)
      if (typeof message.topInset === "number") applyTopInset(message.topInset)
      const restoredAppState = restoreAppState(rawAppState as never, null)
      const nextAppState = {
        ...restoredAppState,
        isLoading: false,
        theme: nextTheme,
        ...(preferred != null ? { currentItemFontFamily: preferred } : {}),
      }
      api.updateScene({
        elements: elements as never,
        appState: nextAppState as never,
      })
      const liveAppState = api.getAppState?.() ?? nextAppState
      const loadedFont = preferred
        ?? (typeof rawAppState.currentItemFontFamily === "number" ? rawAppState.currentItemFontFamily : undefined)
        ?? (typeof liveAppState?.currentItemFontFamily === "number" ? liveAppState.currentItemFontFamily : undefined)
      lastFontRef.current = loadedFont ?? null
      if (elements.length > 0) {
        api.scrollToContent?.(elements, { fitToViewport: false, animate: false })
      }
      const liveElements = (api.getSceneElementsIncludingDeleted?.() ?? elements) as SceneElement[]
      const liveFiles = api.getFiles?.() ?? files
      const initialAppState = watchedState(liveAppState)
      lastElementsRef.current = liveElements
      lastFilesRef.current = liveFiles
      lastAppStateRef.current = initialAppState
      lastFingerprintRef.current = sceneFingerprint({
        elements: liveElements,
        appState: initialAppState,
        fileIds: Object.keys(liveFiles ?? {}),
      })
      setTheme(nextTheme)
      const libItems = parseLibrary(message.libraryItems)
      if (libItems.length > 0) {
        api.updateLibrary?.({ libraryItems: libItems, openLibraryMenu: false })
      }
      post({ type: "loaded", sessionId: sessionIdRef.current, epoch: epochRef.current })
    } catch (error) {
      post({
        type: "error",
        sessionId: sessionIdRef.current,
        epoch: epochRef.current,
        message: error instanceof Error ? error.message : "Failed to load Excalidraw file.",
      })
    } finally {
      window.setTimeout(() => {
        applyingLoad.current = false
      }, 60)
    }
  }

  function currentJSON(api: any | null) {
    if (!api) return "{}"
    return serializeScene({
      elements: api.getSceneElementsIncludingDeleted(),
      appState: api.getAppState(),
      files: api.getFiles(),
      extras: extrasRef.current,
      source: sourceRef.current,
    })
  }
}

function runCommand(api: any, action: string | undefined) {
  switch (action) {
    case "undo":
      dispatchCanvasKey("z", false)
      break
    case "redo":
      dispatchCanvasKey("z", true)
      break
    case "zoomToFit":
      api.scrollToContent(undefined, { fitToViewport: true })
      break
    case "toggleLibrary":
      api.toggleSidebar({ name: "default", tab: "library" })
      break
    case "toggleGrid": {
      const current = api.getAppState?.()
      api.updateScene?.({ appState: { gridModeEnabled: !current?.gridModeEnabled } })
      break
    }
    case "findOnCanvas":
      api.updateScene?.({ appState: { openSidebar: { name: "default", tab: "search" } } })
      break
    case "clearCanvas":
      api.updateScene?.({ elements: [] })
      break
    default:
      break
  }
}

function dispatchCanvasKey(key: string, shift: boolean) {
  document.dispatchEvent(
    new KeyboardEvent("keydown", {
      key,
      code: "KeyZ",
      metaKey: true,
      ctrlKey: true,
      shiftKey: shift,
      bubbles: true,
      cancelable: true,
    }),
  )
}

async function exportScene(api: any, message: Inbound) {
  const appState = api.getAppState()
  const selected = Object.keys(appState.selectedElementIds ?? {}).filter((id) => appState.selectedElementIds?.[id])
  const elements =
    message.scope === "all"
      ? api.getSceneElementsIncludingDeleted().filter((element: SceneElement) => !element.isDeleted)
      : resolveExportElements(api.getSceneElementsIncludingDeleted(), selected)
  if (elements.length === 0) {
    post({ type: "exportResponse", requestId: message.requestId, elementCount: 0, error: "There is nothing to export." })
    return
  }
  const exportBackground = message.background !== "transparent"
  const exportWithDarkMode =
    message.theme === "dark" ? true : message.theme === "light" ? false : appState.theme === "dark"
  const files = api.getFiles()
  try {
    if (message.format === "png") {
      if (message.embedScene === true) {
        const blob = await exportToBlob({
          elements: elements as never,
          appState: { ...appState, exportBackground, exportWithDarkMode, exportEmbedScene: true } as never,
          files: files as never,
          exportPadding: 16,
          mimeType: "image/png",
          quality: 1,
          getDimensions: (width: number, height: number) => ({ width: width * 2, height: height * 2, scale: 2 }),
        })
        const dataBase64 = arrayBufferToBase64(await blob.arrayBuffer())
        post({ type: "exportResponse", requestId: message.requestId, dataBase64, elementCount: elements.length })
        return
      }
      const canvas = await exportToCanvas({
        elements: elements as never,
        appState: { ...appState, exportBackground, exportWithDarkMode } as never,
        files: files as never,
        exportPadding: 16,
        getDimensions: (width: number, height: number) => ({ width: width * 2, height: height * 2, scale: 2 }),
      })
      const dataURL = canvas.toDataURL("image/png")
      const dataBase64 = dataURL.slice(dataURL.indexOf(",") + 1)
      post({ type: "exportResponse", requestId: message.requestId, dataBase64, elementCount: elements.length })
      return
    }
    const svg = await exportToSvg({
      elements: elements as never,
      appState: { ...appState, exportBackground, exportWithDarkMode, exportEmbedScene: message.embedScene === true } as never,
      files: files as never,
      exportPadding: 16,
    })
    post({
      type: "exportResponse",
      requestId: message.requestId,
      svgString: svg.outerHTML,
      elementCount: elements.length,
    })
  } catch (error) {
    post({
      type: "exportResponse",
      requestId: message.requestId,
      elementCount: 0,
      error: error instanceof Error ? error.message : "Export failed.",
    })
  }
}

function parseLibrary(value: string | undefined): unknown[] {
  if (!value) return []
  try {
    const parsed = JSON.parse(value) as unknown
    return Array.isArray(parsed) ? parsed : []
  } catch {
    return []
  }
}

function arrayBufferToBase64(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer)
  let binary = ""
  const chunkSize = 0x8000
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize))
  }
  return btoa(binary)
}

function applyAccent(color: string) {
  document.documentElement.style.setProperty("--folio-accent", color)
}

function applyTopInset(topInset: number) {
  document.documentElement.style.setProperty("--folio-top-inset", `${Math.max(12, Math.round(topInset))}px`)
}

function publishToolState(appState: any, lastRef: { current: string }) {
  if (!appState) return
  const tool = typeof appState.activeTool?.type === "string" ? appState.activeTool.type : "selection"
  const locked = Boolean(appState.activeTool?.locked)
  const libraryOpen = appState.openSidebar?.name === "default" && (appState.openSidebar?.tab ?? "library") === "library"
  const key = `${tool}|${locked ? 1 : 0}|${libraryOpen ? 1 : 0}`
  if (key === lastRef.current) return
  lastRef.current = key
  post({ type: "toolState", tool, locked, libraryOpen })
}

function post(payload: Record<string, unknown>) {
  window.webkit?.messageHandlers?.folioBridge?.postMessage(payload)
}

document.addEventListener("click", (event) => {
  const target = event.target
  if (target instanceof Element && target.closest("a")) event.preventDefault()
})

window.addEventListener("blur", () => {
  if (document.querySelector(".context-menu")) {
    document.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", code: "Escape", bubbles: true }))
  }
})
