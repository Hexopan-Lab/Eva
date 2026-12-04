// @ts-check
import { defineConfig } from "astro/config";
import tailwindcss from "@tailwindcss/vite";

export default defineConfig({
  // Where the site will be served (GitHub Pages, once the repository is public).
  // SITE_ORIGIN and SITE_BASE override it.
  site: process.env.SITE_ORIGIN || "https://hexopan-lab.github.io",
  base: process.env.SITE_BASE || "/Eva-Agents",
  vite: { plugins: [tailwindcss()] },
});
