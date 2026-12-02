import { describe, expect, it } from "vitest"
import { captureExtras, isSubstantiveChange, serializeScene, usableFontFamily, type SceneElement } from "../scene"
import { resolveExportElements } from "../exporter"

const base = { elements: [] as SceneElement[], appState: { viewBackgroundColor: "#ffffff" }, fileIds: [] as string[] }

describe("scene", () => {
  it("keeps a built-in font and drops a font that exists only in another scene", () => {
    expect(usableFontFamily(8, [])).toBe(8)
    expect(usableFontFamily(42, [{ id: "a", fontFamily: 42 }])).toBe(42)
    expect(usableFontFamily(42, [])).toBeUndefined()
    expect(usableFontFamily(42, [{ id: "a", fontFamily: 42, isDeleted: true }])).toBeUndefined()
  })

  it("ignores viewport changes and reports real edits", () => {
    const start = { ...base, elements: [{ id: "a", x: 1, versionNonce: 1, updated: 1 }] }
    for (let index = 0; index < 50; index += 1) {
      const scrolled = {
        ...start,
        elements: [{ id: "a", x: 1, versionNonce: index + 2, updated: index + 2 }],
      }
      expect(isSubstantiveChange(start, scrolled)).toBe(false)
    }
    expect(isSubstantiveChange(start, { ...start, elements: [{ id: "a", x: 4, versionNonce: 9, updated: 9 }] })).toBe(true)
  })

  it("keeps tombstones, files, custom data, and unknown top-level keys", () => {
    const raw = {
      type: "excalidraw",
      version: 2,
      customPluginMeta: { v: 1 },
      elements: [],
      appState: {},
      files: {},
    }
    const extras = captureExtras(raw)
    const elements: SceneElement[] = [
      { id: "image", type: "image", isDeleted: true, fileId: "file", customData: { k: "v" } },
    ]
    const json = serializeScene({
      elements,
      appState: {},
      files: { file: { id: "file", dataURL: "data:image/png;base64,AA" } },
      extras,
    })
    const parsed = JSON.parse(json) as {
      customPluginMeta: { v: number }
      elements: SceneElement[]
      files: Record<string, unknown>
    }
    expect(parsed.customPluginMeta).toEqual({ v: 1 })
    expect(parsed.elements[0]?.isDeleted).toBe(true)
    expect(parsed.elements[0]?.customData).toEqual({ k: "v" })
    expect(parsed.files.file).toBeTruthy()
  })
})

describe("exporter", () => {
  it("includes the frame and its children, not an outside arrow", () => {
    const elements: SceneElement[] = [
      { id: "frame", type: "frame" },
      { id: "rect-1", type: "rectangle", frameId: "frame" },
      { id: "rect-2", type: "rectangle", frameId: "frame" },
      { id: "arrow", type: "arrow" },
    ]
    const exported = resolveExportElements(elements, ["frame"]).map((element) => element.id)
    expect(exported).toEqual(["frame", "rect-1", "rect-2"])
  })
})
