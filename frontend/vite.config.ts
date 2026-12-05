import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// En développement, /api est relayé vers le backend Rust.
export default defineConfig({
  plugins: [react()],
  server: {
    host: true,
    proxy: { "/api": process.env.VITE_API_URL ?? "http://localhost:8080" },
  },
});
