import { reactRouter } from "@react-router/dev/vite";
import tailwindcss from "@tailwindcss/vite";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";
import tsconfigPaths from "vite-tsconfig-paths";

export default defineConfig(({ command }) => ({
  plugins: [tailwindcss(), reactRouter(), tsconfigPaths()],
  // Bundle Phosphor into the server build so only the icons we use ship.
  // Left external, the server loads every icon at startup (about 850 ms of
  // a 1.3 s import), which lands on each Vercel cold start. Build only: in
  // dev, Vite would transform every icon file on the first SSR request.
  ssr: command === "build" ? { noExternal: ["@phosphor-icons/react"] } : {},
  // The native apps live beside the web app but are never part of it. Gradle
  // writes thousands of files under android/ on every build, and the watcher
  // reloaded open pages for each of them. Anchored to this folder, because a
  // worktree can itself be named android or ios.
  server: { watch: { ignored: ["android", "ios"].map((dir) => fileURLToPath(new URL(`./${dir}/**`, import.meta.url))) } },
}));
