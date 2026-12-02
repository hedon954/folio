import { readFileSync, readdirSync } from "node:fs"
import { describe, expect, it } from "vitest"
import { assignGap, localeGap, type LocaleNode } from "../localeGap"
import { appendLocaleGap, patchExcalidrawSource } from "../localePlugin"
import { excalidrawLanguage, excalidrawLinksTitle } from "../language"

describe("excalidraw language", () => {
  it("uses the same Chinese as Folio", () => {
    expect(excalidrawLanguage("zh-Hans")).toBe("zh-CN")
    expect(excalidrawLanguage("zh-CN")).toBe("zh-CN")
    expect(excalidrawLanguage("zh-Hant")).toBe("zh-TW")
    expect(excalidrawLanguage("zh-TW")).toBe("zh-TW")
    expect(excalidrawLanguage("zh-HK")).toBe("zh-TW")
  })

  it("keeps English variants in English and falls back when Excalidraw has no complete translation", () => {
    expect(excalidrawLanguage("en")).toBe("en")
    expect(excalidrawLanguage("en-GB")).toBe("en")
    expect(excalidrawLanguage("fr-FR")).toBe("fr-FR")
    expect(excalidrawLanguage("xx-YY")).toBe("en")
    expect(excalidrawLanguage(undefined)).toBe("en")
  })

  it("names the canvas link group in the same language", () => {
    expect(excalidrawLinksTitle("zh-CN")).toBe("Excalidraw 链接")
    expect(excalidrawLinksTitle("zh-TW")).toBe("Excalidraw 連結")
    expect(excalidrawLinksTitle("en")).toBe("Excalidraw links")
  })
})

const allowedIdentical = new Set([
  "imageExportDialog.button.exportToPng",
  "imageExportDialog.button.exportToSvg",
  "overwriteConfirm.action.excalidrawPlus.title",
])

describe("excalidraw locale gaps", () => {
  it("gives Simplified and Traditional Chinese every English canvas string", async () => {
    const english = applyGap(await loadLocale("en-"), "en")
    for (const lang of ["zh-CN", "zh-TW"]) {
      const translated = applyGap(await loadLocale(`${lang}-`), lang)
      const missing = Object.keys(english).filter((key) => translated[key] == null || translated[key] === "")
      const stillEnglish = Object.keys(english).filter(
        (key) => translated[key] === english[key] && /[A-Za-z]{3,}/.test(english[key]) && !allowedIdentical.has(key),
      )
      expect(missing).toEqual([])
      expect(stillEnglish).toEqual([])
    }
  })

  it("translates labels that Excalidraw hardcodes outside the catalog", async () => {
    const additions = flatten(localeGap("en"))
    for (const lang of ["zh-CN", "zh-TW"]) {
      const translated = applyGap(await loadLocale(`${lang}-`), lang)
      const missing = Object.keys(additions).filter((key) => !translated[key] || translated[key] === additions[key])
      expect(missing).toEqual([])
    }
  })

  it("patches both Excalidraw bundles", () => {
    for (const build of ["dev", "prod"]) {
      const source = readFileSync(`node_modules/@excalidraw/excalidraw/dist/${build}/index.js`, "utf8")
      const patched = patchExcalidrawSource(source)
      expect(patched).toContain('"labels.toggleTheme"')
      expect(patched).toContain('("stats.gridStep")')
      expect(patched).toContain('("labels.excalidrawLinks")')
      expect(patched).toContain('("mermaid.generate")')
      expect(patched).not.toContain('"Excalidraw links"')
      expect(patched).not.toContain('"Grid step"')
      expect(patched).not.toContain('"Enter fullscreen"')
    }
  })

  it("merges a locale module without replacing its existing export", () => {
    const patched = appendLocaleGap("var labels = { paste: 'Paste' };\nexport { labels };\n", "zh-CN")
    expect(patched).toContain("assignGap(labels, __folioGap.labels);")
    expect(patched).toContain("const search = __folioGap.search;")
    expect(patched).toContain("export { ")
    expect(patched).toContain("search")
  })
})

async function loadLocale(prefix: string): Promise<Record<string, LocaleNode>> {
  const dir = new URL("../../node_modules/@excalidraw/excalidraw/dist/dev/locales/", import.meta.url)
  const file = readdirSync(dir).find((name) => name.startsWith(prefix) && name.endsWith(".js") && !name.endsWith(".map"))
  if (!file) throw new Error(prefix)
  return import(new URL(file, dir).href) as Promise<Record<string, LocaleNode>>
}

function applyGap(mod: Record<string, LocaleNode>, lang: string): Record<string, string> {
  const tree: Record<string, LocaleNode> = {}
  for (const [key, value] of Object.entries(mod)) {
    if (key === "default" || typeof value !== "object" || value == null) continue
    tree[key] = structuredClone(value)
  }
  const gap = localeGap(lang)
  if (typeof gap === "object") {
    for (const [section, patch] of Object.entries(gap)) {
      if (typeof tree[section] !== "object" || tree[section] == null) tree[section] = {}
      assignGap(tree[section] as { [key: string]: LocaleNode }, patch)
    }
  }
  return flatten(tree)
}

function flatten(node: LocaleNode | Record<string, LocaleNode>, prefix = ""): Record<string, string> {
  const out: Record<string, string> = {}
  if (typeof node !== "object" || node == null) return out
  for (const [key, value] of Object.entries(node)) {
    const path = prefix ? `${prefix}.${key}` : key
    if (typeof value === "string") out[path] = value
    else Object.assign(out, flatten(value, path))
  }
  return out
}
