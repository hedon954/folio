import type { SceneElement } from "./scene"

export function resolveExportElements(elements: readonly SceneElement[], selectedIds: readonly string[]): SceneElement[] {
  const live = elements.filter((element) => !element.isDeleted)
  if (selectedIds.length === 0) return live
  const selected = new Set(selectedIds)
  const included = new Set<string>()
  for (const element of live) {
    if (!selected.has(element.id)) continue
    included.add(element.id)
    if (element.type === "frame") {
      for (const child of live) {
        if (child.frameId === element.id) included.add(child.id)
      }
    }
    for (const bound of element.boundElements ?? []) included.add(bound.id)
    if (element.containerId) included.add(element.containerId)
  }
  return live.filter((element) => included.has(element.id))
}
