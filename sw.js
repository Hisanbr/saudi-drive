// Offline support. Network first (so updates arrive when online), cache as fallback.
// To force everyone onto a new version, change VERSION.
const VERSION = "sdz-40";
// Big files (physics engine, 3D models, sounds, sky + texture photos) live in a second cache that survives updates:
// they are fetched once and then served from the phone. If you change one of those files, give it a new name.
const ASSETS = "sdz-assets-1";
const BIG = ["js/vendor/jolt/jolt-physics.wasm.js", "js/vendor/jolt/jolt-physics.wasm.wasm"];
const isBig = (u) => /\/(skies|textures|models|audio)\/|\/vendor\//.test(u);
const FILES = ["./", "index.html", "manifest.webmanifest", "css/game.css", "js/signs.js", "js/rules.js", "js/level.js", "js/map-jeddah.js", "js/cars.js", "js/assets.js", "js/places-jeddah.js", "js/tuning.js", "audio/mamu-1.ogg", "audio/mamu-2.ogg", "audio/mamu-3.ogg", "audio/mamu-4.ogg", "textures/alhabib-logo.png", "js/RGBELoader.js", "js/net.js", "js/game.js", "js/three.module.min.js", "js/GLTFLoader.js", "js/BufferGeometryUtils.js", "js/meshopt_decoder.module.js", "models/sedan.glb", "models/hatchback-sports.glb", "models/suv.glb", "models/truck.glb", "models/taxi.glb", "models/van.glb", "models/suv-luxury.glb", "models/Textures/colormap.png", "audio/engine.mp3", "audio/skid.mp3", "audio/impact.mp3", "audio/eng-low-v1.ogg", "audio/eng-high-v1.ogg", "icons/icon-192.png", "icons/icon-512.png"];
self.addEventListener("install", (e) => { e.waitUntil(caches.open(VERSION).then((c) => c.addAll(FILES.filter((f) => !isBig("/" + f))))
  .then(() => caches.open(ASSETS)).then((c) => Promise.all([...BIG, ...FILES.filter((f) => isBig("/" + f))].map((f) => c.match(f).then((m) => m || c.add(f).catch(() => {})))))
  .then(() => self.skipWaiting())); });
self.addEventListener("activate", (e) => { e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== VERSION && k !== ASSETS).map((k) => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET") return;
  if (isBig(new URL(e.request.url).pathname)) {   // big files: from the phone first, the network only the first time
    e.respondWith(caches.open(ASSETS).then((c) => c.match(e.request).then((m) => m || fetch(e.request).then((r) => { if (r.ok) c.put(e.request, r.clone()); return r; }))));
    return;
  }
  e.respondWith(fetch(e.request).then((r) => { if (!r.ok) throw new Error(r.status); const copy = r.clone(); caches.open(VERSION).then((c) => c.put(e.request, copy)).catch(() => {}); return r; })
    .catch(() => caches.match(e.request).then((m) => m || caches.match("index.html"))));
});
