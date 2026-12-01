import { Excalidraw, exportToBlob, exportToSvg } from "@excalidraw/excalidraw"
import "@excalidraw/excalidraw/index.css"
import { useEffect, useRef, useState } from "react"
import { createRoot } from "react-dom/client"
import { resolveExportElements } from "./exporter"
import { captureExtras, isSubstantiveChange, serializeScene, type SceneAppState, type SceneElement } from "./scene"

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
}

declare global {
  interface Window {
    __FOLIO_RECEIVE__?: (message: Inbound) => void
    webkit?: { messageHandlers?: { folioBridge?: { postMessage: (payload: unknown) => void } } }
  }
}

const root = document.getElementById("root")
if (!root) throw new Error("Missing root")
createRoot(root).render(<CanvasApp />)

function CanvasApp() {
  const apiRef = useRef<any | null>(null)
  const extrasRef = useRef<Record<string, unknown>>({})
  const sourceRef = useRef("https://excalidraw.com")
  const fingerprintRef = useRef<string | null>(null)
  const applyingLoad = useRef(false)
  const timerRef = useRef<number | null>(null)
  const queueRef = useRef<Inbound[]>([])
  const [theme, setTheme] = useState<"light" | "dark">("light")
  const [libraryItems, setLibraryItems] = useState<unknown[]>([])

  useEffect(() => {
    const deliver = (message: Inbound) => {
      const api = apiRef.current
      if (!api) {
        queueRef.current.push(message)
        return
      }
      apply(api, message)
    }
    window.__FOLIO_RECEIVE__ = deliver
    return () => {
      window.__FOLIO_RECEIVE__ = undefined
    }

    function apply(api: any, message: Inbound) {
      switch (message.type) {
        case "load":
          loadScene(api, message)
          break
        case "flush":
          post({
            type: "flushed",
            sessionId: message.sessionId,
            epoch: message.epoch,
            requestId: message.requestId,
            sceneJson: currentJSON(api),
            isDirty: true,
          })
          break
        case "command":
          runCommand(api, message.action)
          break
        case "syncLibrary":
          setLibraryItems(parseLibrary(message.libraryItems))
          break
        case "exportRequest":
          void exportScene(api, message)
          break
        default:
          break
      }
    }
  }, [])

  return (
    <Excalidraw
      theme={theme}
      excalidrawAPI={(api: any) => {
        apiRef.current = api
        const queued = queueRef.current
        queueRef.current = []
        for (const message of queued) window.__FOLIO_RECEIVE__?.(message)
        post({ type: "ready", sessionId: "web" })
      }}
      onChange={(elements: any, appState: any, files: any) => {
        if (applyingLoad.current) return
        const next = {
          elements,
          appState,
          fileIds: Object.keys(files),
        }
        const previous = fingerprintRef.current
        const changed = previous === null ? false : isSubstantiveChange(JSON.parse(previous), next)
        fingerprintRef.current = JSON.stringify(next)
        if (!changed) return
        post({ type: "dirty", sessionId: "web", epoch: 0 })
        if (timerRef.current) window.clearTimeout(timerRef.current)
        timerRef.current = window.setTimeout(() => {
          post({ type: "change", sessionId: "web", epoch: 0, sceneJson: currentJSON(apiRef.current) })
        }, 350)
      }}
      onLinkOpen={(_element, event) => {
        event.detail.nativeEvent.preventDefault()
      }}
      UIOptions={{
        canvasActions: {
          loadScene: false,
          saveToActiveFile: false,
          export: false,
          saveAsImage: false,
        },
      }}
      initialData={{ libraryItems: libraryItems as never[] }}
    />
  )

  function loadScene(api: any, message: Inbound) {
    applyingLoad.current = true
    const parsed = JSON.parse(message.sceneJson || "{}") as Record<string, unknown>
    extrasRef.current = captureExtras(parsed)
    if (typeof parsed.source === "string") sourceRef.current = parsed.source
    const elements = (parsed.elements as SceneElement[]) ?? []
    const appState = (parsed.appState as Record<string, unknown>) ?? {}
    const files = (parsed.files as BinaryFiles) ?? {}
    api.addFiles(Object.values(files) as never)
    api.updateScene({ elements: elements as never, appState: { ...appState, theme: message.theme } as never })
    fingerprintRef.current = JSON.stringify({ elements, appState, fileIds: Object.keys(files) })
    if (message.theme) setTheme(message.theme)
    setLibraryItems(parseLibrary(message.libraryItems))
    post({ type: "loaded", sessionId: message.sessionId, epoch: message.epoch })
    queueMicrotask(() => {
      applyingLoad.current = false
    })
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
      api.toggleSidebar({ name: "library" })
      break
    default:
      break
  }
}

function dispatchCanvasKey(key: string, shift: boolean) {
  document.dispatchEvent(new KeyboardEvent("keydown", {
    key,
    code: "KeyZ",
    metaKey: true,
    ctrlKey: true,
    shiftKey: shift,
    bubbles: true,
    cancelable: true,
  }))
}

async function exportScene(api: any, message: Inbound) {
  const appState = api.getAppState()
  const selected = Object.keys(appState.selectedElementIds ?? {}).filter((id) => appState.selectedElementIds?.[id])
  const elements = message.scope === "all"
    ? api.getSceneElementsIncludingDeleted().filter((element: SceneElement) => !element.isDeleted)
    : resolveExportElements(api.getSceneElementsIncludingDeleted(), selected)
  if (elements.length === 0) {
    post({ type: "exportResponse", requestId: message.requestId, elementCount: 0, error: "There is nothing to export." })
    return
  }
  const exportBackground = message.background !== "transparent"
  const files = api.getFiles()
  try {
    if (message.format === "png") {
      const blob = await exportToBlob({
        elements: elements as never,
        appState: { ...appState, exportBackground } as never,
        files: files as never,
        exportPadding: 16,
        mimeType: "image/png",
        quality: 1,
        getDimensions: (width: number, height: number) => ({ width: width * 2, height: height * 2, scale: 2 }),
      })
      const dataBase64 = await blobToBase64(blob)
      post({ type: "exportResponse", requestId: message.requestId, dataBase64, elementCount: elements.length })
      return
    }
    const svg = await exportToSvg({
      elements: elements as never,
      appState: { ...appState, exportBackground, exportEmbedScene: message.embedScene === true } as never,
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

function blobToBase64(blob: Blob) {
  return new Promise<string>((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => {
      const result = String(reader.result ?? "")
      resolve(result.slice(result.indexOf(",") + 1))
    }
    reader.onerror = () => reject(reader.error)
    reader.readAsDataURL(blob)
  })
}

function post(payload: Record<string, unknown>) {
  window.webkit?.messageHandlers?.folioBridge?.postMessage(payload)
}

document.addEventListener("click", (event) => {
  const target = event.target
  if (target instanceof Element && target.closest("a")) event.preventDefault()
})
