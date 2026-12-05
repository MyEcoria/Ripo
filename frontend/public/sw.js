// Service worker de Ripo : coquille de l'app hors ligne, jamais l'API.
const VERSION = "ripo-v3";
const NAV_TIMEOUT_MS = 2500;
const SHELL = ["/", "/manifest.webmanifest", "/icons/icon-192.png", "/icons/icon-512.png"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(VERSION).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== location.origin || url.pathname.startsWith("/api/")) return;

  // Pages : réseau d'abord, mais la coquille en cache si le réseau traîne ou manque.
  if (req.mode === "navigate") {
    e.respondWith(navigate(req));
    return;
  }
  // Fichiers statiques : cache d'abord, mis à jour au passage.
  e.respondWith(
    caches.match(req).then((hit) => {
      const net = fetch(req).then((res) => {
        if (res.ok) { const copy = res.clone(); caches.open(VERSION).then((c) => c.put(req, copy)); }
        return res;
      });
      return hit || net;
    }),
  );
});

// Réseau d'abord pour avoir la dernière version ; au-delà de NAV_TIMEOUT_MS, la coquille en cache.
function navigate(req) {
  const net = fetch(req).then((res) => {
    if (res.ok) { const copy = res.clone(); caches.open(VERSION).then((c) => c.put("/", copy)); }
    return res;
  });
  const late = new Promise((resolve) => setTimeout(resolve, NAV_TIMEOUT_MS)).then(() => caches.match("/"));
  return Promise.race([net.catch(() => caches.match("/")), late.then((hit) => hit || net)]);
}
