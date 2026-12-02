const completeLanguages = new Set([
  "ar-SA",
  "cs-CZ",
  "de-DE",
  "en",
  "es-ES",
  "eu-ES",
  "fr-FR",
  "gl-ES",
  "id-ID",
  "it-IT",
  "ja-JP",
  "ko-KR",
  "ku-TR",
  "mr-IN",
  "nb-NO",
  "oc-FR",
  "pl-PL",
  "pt-BR",
  "ro-RO",
  "ru-RU",
  "sk-SK",
  "sl-SI",
  "sv-SE",
  "tr-TR",
  "uk-UA",
  "zh-CN",
  "zh-TW",
])

export function excalidrawLanguage(tag: string | undefined): string {
  const normalized = (tag ?? "en").replaceAll("_", "-")
  const lower = normalized.toLowerCase()
  if (lower === "zh" || lower.startsWith("zh-hans") || lower === "zh-cn") return "zh-CN"
  if (lower.startsWith("zh-hant") || lower === "zh-tw" || lower === "zh-hk") return "zh-TW"
  if (completeLanguages.has(normalized)) return normalized
  if (lower === "en" || lower.startsWith("en-")) return "en"
  const language = normalized.split("-")[0]
  const regional = [...completeLanguages].find((code) => code.toLowerCase().startsWith(`${language}-`))
  return regional ?? "en"
}

export function excalidrawLinksTitle(langCode: string): string {
  if (langCode === "zh-CN") return "Excalidraw 链接"
  if (langCode === "zh-TW") return "Excalidraw 連結"
  return "Excalidraw links"
}
