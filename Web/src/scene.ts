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
  fontFamily?: number
  [key: string]: unknown
}

const builtinFontFamilies = new Set([1, 2, 3, 5, 6, 7, 8, 9])

export function usableFontFamily(preferred: number | undefined, elements: readonly SceneElement[]): number | undefined {
  if (preferred == null || !Number.isInteger(preferred)) return undefined
  if (builtinFontFamilies.has(preferred)) return preferred
  return elements.some((element) => element.fontFamily === preferred && element.isDeleted !== true) ? preferred : undefined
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

export function sceneFingerprint(scene: {
  elements: readonly SceneElement[]
  appState: SceneAppState
  fileIds: readonly string[]
}): string {
  return fingerprint(scene)
}

export function sameWatchedAppState(a: SceneAppState, b: SceneAppState): boolean {
  return (
    (a.viewBackgroundColor ?? null) === (b.viewBackgroundColor ?? null) &&
    (a.gridSize ?? null) === (b.gridSize ?? null) &&
    (a.gridStep ?? null) === (b.gridStep ?? null) &&
    (a.gridModeEnabled ?? null) === (b.gridModeEnabled ?? null)
  )
}

export function isSubstantiveChange(
  previous: { elements: readonly SceneElement[]; appState: SceneAppState; fileIds: readonly string[] },
  next: { elements: readonly SceneElement[]; appState: SceneAppState; fileIds: readonly string[] }
): boolean {
  if (
    previous.elements === next.elements &&
    previous.fileIds.length === next.fileIds.length &&
    sameWatchedAppState(previous.appState, next.appState) &&
    previous.fileIds.every((id, index) => id === next.fileIds[index])
  ) {
    return false
  }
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
