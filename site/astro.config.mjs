// @ts-check

import tailwindcss from "@tailwindcss/vite"
import { defineConfig } from "astro/config"
import react from "@astrojs/react"

// https://astro.build/config
export default defineConfig({
  site: "https://kav-sw19.github.io",
  base: "/dokutsu",
  trailingSlash: "always",
  vite: {
    plugins: [tailwindcss()],
  },
  integrations: [react()],
})
