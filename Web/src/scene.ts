export type SceneElement = {
  id: string
  type?: string
  isDeleted?: boolean
  versionNonce?: number
  updated?: number
  x?: number
  frameId?: string | null
  containerId?: string | null
  boundElements?: { id: string }[] | null
  fileId?: string | null
  customData?: unknown
  text?: string
  [key: string]: unknown
}

export type SceneAppState = {
  viewBackgroundColor?: string
  gridSize?: number | null
  gridStep?: number | null
  gridModeEnabled?: boolean
}

const managedKeys = new Set(["type", "version", "source", "elements", "appState", "files"])
const ignoredElementKeys = new Set(["versionNonce", "updated"])
const watchedAppState = ["viewBackgroundColor", "gridSize", "gridStep", "gridModeEnabled"] as const

export function captureExtras(raw: Record<string, unknown>): Record<string, unknown> {
  const extras: Record<string, unknown> = {}
  for (const [key, value] of Object.entries(raw)) {
    if (!managedKeys.has(key)) extras[key] = value
  }
  return extras
}

export function isSubstantiveChange(
  previous: { elements: readonly SceneElement[]; appState: SceneAppState; fileIds: readonly string[] },
  next: { elements: readonly SceneElement[]; appState: SceneAppState; fileIds: readonly string[] }
): boolean {
  return fingerprint(previous) !== fingerprint(next)
}

export function serializeScene(input: {
  elements: readonly SceneElement[]
  appState: SceneAppState
  files: Record<string, unknown>
  extras: Record<string, unknown>
  source?: string
}): string {
  const payload: Record<string, unknown> = {
    type: "excalidraw",
    version: 2,
    source: input.source ?? "https://excalidraw.com",
    elements: input.elements,
    appState: {
      viewBackgroundColor: input.appState.viewBackgroundColor ?? "#ffffff",
      gridSize: input.appState.gridSize ?? null,
      gridStep: input.appState.gridStep ?? null,
      gridModeEnabled: input.appState.gridModeEnabled ?? false,
    },
    files: input.files,
    ...input.extras,
  }
  return JSON.stringify(payload)
}

function fingerprint(scene: {
  elements: readonly SceneElement[]
  appState: SceneAppState
  fileIds: readonly string[]
}): string {
  const elements = scene.elements.map((element) => {
    const copy: Record<string, unknown> = {}
    for (const [key, value] of Object.entries(element)) {
      if (!ignoredElementKeys.has(key)) copy[key] = value
    }
    return copy
  })
  const appState: Record<string, unknown> = {}
  for (const key of watchedAppState) appState[key] = scene.appState[key] ?? null
  return JSON.stringify({ elements, appState, fileIds: [...scene.fileIds].sort() })
}
