// Offline support. Network first (so updates arrive when online), cache as fallback.
// To force everyone onto a new version, change VERSION.
const VERSION = "sdz-31";
const FILES = ["./", "index.html", "manifest.webmanifest", "css/game.css", "js/signs.js", "js/rules.js", "js/level.js", "js/map-jeddah.js", "js/cars.js", "js/net.js", "js/game.js", "js/three.module.min.js", "js/GLTFLoader.js", "js/BufferGeometryUtils.js", "models/sedan.glb", "models/hatchback-sports.glb", "models/suv.glb", "models/truck.glb", "models/taxi.glb", "models/van.glb", "models/suv-luxury.glb", "models/Textures/colormap.png", "audio/engine.mp3", "audio/skid.mp3", "audio/impact.mp3", "icons/icon-192.png", "icons/icon-512.png"];
self.addEventListener("install", (e) => { e.waitUntil(caches.open(VERSION).then((c) => c.addAll(FILES)).then(() => self.skipWaiting())); });
self.addEventListener("activate", (e) => { e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== VERSION).map((k) => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET") return;
  e.respondWith(fetch(e.request).then((r) => { if (!r.ok) throw new Error(r.status); const copy = r.clone(); caches.open(VERSION).then((c) => c.put(e.request, copy)).catch(() => {}); return r; })
    .catch(() => caches.match(e.request).then((m) => m || caches.match("index.html"))));
});
