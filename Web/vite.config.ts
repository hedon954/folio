import react from "@vitejs/plugin-react"
import { defineConfig } from "vite"
import { folioLocalePlugin } from "./src/localePlugin"

export default defineConfig({
  plugins: [folioLocalePlugin(), react()],
  base: "./",
  build: {
    outDir: "dist",
    assetsDir: "assets",
    emptyOutDir: true,
    chunkSizeWarningLimit: 2000,
  },
})
