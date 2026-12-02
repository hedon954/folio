import type { Plugin } from "vite"
import { localeGap } from "./localeGap"

const gapModule = decodeURIComponent(new URL("./localeGap.ts", import.meta.url).pathname)

const actionLabels: Record<string, string> = {
  "Change text alignment": "labels.changeTextAlign",
  "Change vertical alignment": "labels.changeVerticalAlign",
  "Change edge roundness": "labels.changeEdgeRoundness",
  "Change arrowheads": "labels.changeArrowheads",
  "Change arrow types": "labels.arrowtypes",
  "Go to a collaborator": "labels.goToCollaborator",
  "Toggle theme": "labels.toggleTheme",
}

const wrappedLabels: Record<string, string> = {
  "Grid step": "stats.gridStep",
  Canvas: "stats.canvasHeading",
  "Write Mermaid diagram defintion here...": "mermaid.placeholder",
  "Item name": "publishDialog.itemName",
  "Enter fullscreen": "labels.enterFullscreen",
  "Excalidraw Embedded Content": "labels.embeddedContent",
  "Excalidraw links": "labels.excalidrawLinks",
  "AI Beta": "labels.aiBeta",
  "Describe what you want to see...": "mermaid.describe",
  "Currently we use Mermaid as a middle step, so you'll get best results if you describe a diagram, workflow, flow chart, and similar.":
    "mermaid.middleStep",
}

const buttonLabels: Record<string, string> = {
  Generate: "mermaid.generate",
  Preview: "mermaid.preview",
  Insert: "mermaid.button",
}

export function patchExcalidrawSource(code: string): string {
  if (!code.includes('("stats.generalStats")') || code.includes("folio-locale-ui")) return code
  const found = code.match(/(\w+)\("stats\.generalStats"\)/)
  if (!found) return code
  const translate = found[1]
  let next = code
  for (const [phrase, key] of Object.entries(actionLabels)) {
    next = replaceLabel(next, phrase, `"${key}"`)
  }
  for (const [phrase, key] of Object.entries(buttonLabels)) {
    next = replaceLabel(next, phrase, `${translate}("${key}")`)
  }
  for (const [phrase, key] of Object.entries(wrappedLabels)) {
    next = replaceOnce(next, `"${phrase}"`, `${translate}("${key}")`)
  }
  return `${next}\n/* folio-locale-ui */\n`
}

export function folioLocalePlugin(): Plugin {
  return {
    name: "folio-locale",
    enforce: "pre",
    resolveId(source) {
      if (source === "folio-locale-gap") return "\0folio-locale-gap"
      return null
    },
    load(id) {
      if (id !== "\0folio-locale-gap") return null
      return `export { assignGap, localeGap } from ${JSON.stringify(gapModule)};`
    },
    transform(code, id) {
      const file = id.split("?")[0]
      if (!file.includes("/@excalidraw/excalidraw/dist/") || !file.endsWith(".js")) return null
      if (file.endsWith("/index.js")) {
        const patched = patchExcalidrawSource(code)
        return patched === code ? null : { code: patched, map: null }
      }
      const lang = localeFileLanguage(file)
      if (!lang || code.includes("folio-locale-gap")) return null
      return { code: appendLocaleGap(code, lang), map: null }
    },
  }
}

function localeFileLanguage(file: string): string | null {
  if (file.includes("/locales/zh-CN-")) return "zh-CN"
  if (file.includes("/locales/zh-TW-")) return "zh-TW"
  if (file.includes("/locales/en-")) return "en"
  return null
}

export function appendLocaleGap(code: string, lang: string): string {
  const exported = parseExports(code)
  const gap = localeGap(lang)
  if (typeof gap !== "object") return code
  const mutations: string[] = []
  const created: string[] = []
  for (const section of Object.keys(gap)) {
    const local = exported[section]
    if (local) mutations.push(`assignGap(${local}, __folioGap.${section});`)
    else created.push(section)
  }
  const createdLines = created.map((name) => `const ${name} = __folioGap.${name};`)
  const exportLine = created.length > 0 ? `export { ${created.join(", ")} };` : ""
  return `${code}
import { assignGap, localeGap as __folioLocaleGap } from "folio-locale-gap";
const __folioGap = __folioLocaleGap(${JSON.stringify(lang)});
${mutations.join("\n")}
${createdLines.join("\n")}
${exportLine}
/* folio-locale-gap */
`
}

function parseExports(code: string): Record<string, string> {
  const matches = [...code.matchAll(/export\s*\{([\s\S]*?)\}/g)]
  const last = matches.at(-1)
  if (!last) throw new Error("Folio locale patch could not find an export list")
  const map: Record<string, string> = {}
  for (const part of last[1].split(",")) {
    const trimmed = part.trim()
    if (!trimmed) continue
    const renamed = trimmed.match(/^([A-Za-z0-9_$]+)\s+as\s+([A-Za-z0-9_$]+)$/)
    if (renamed) {
      map[renamed[2]] = renamed[1]
      continue
    }
    const plain = trimmed.match(/^([A-Za-z0-9_$]+)$/)
    if (!plain) throw new Error(`Folio locale patch could not parse export "${trimmed}"`)
    map[plain[1]] = plain[1]
  }
  return map
}

function replaceLabel(code: string, phrase: string, replacement: string): string {
  const spaced = `label: "${phrase}"`
  const tight = `label:"${phrase}"`
  const hasSpaced = code.includes(spaced)
  const hasTight = code.includes(tight)
  if (hasSpaced === hasTight) throw new Error(`Folio expected one Excalidraw label for "${phrase}"`)
  return replaceOnce(code, hasSpaced ? spaced : tight, hasSpaced ? `label: ${replacement}` : `label:${replacement}`)
}

function replaceOnce(code: string, from: string, to: string): string {
  const found = code.indexOf(from)
  if (found < 0) throw new Error(`Folio could not find Excalidraw text: ${from}`)
  if (code.indexOf(from, found + from.length) >= 0) {
    throw new Error(`Folio expected one Excalidraw label, found more than one: ${from}`)
  }
  return code.slice(0, found) + to + code.slice(found + from.length)
}
