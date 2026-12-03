// =====================================================================
// ASSETS (Update 0): HDR skies for lighting + reflections, PBR road / pavement / sand textures (data in js/assets.js).
// Loaded in the background after boot; the game starts with the textures drawn in code and swaps when ready.
// Setting "Textures" (pause menu): low = drawn in code (no download) · medium = 1K · high = 2K.
// =====================================================================
import { RGBELoader } from "./RGBELoader.js";
const ASSET = { q: null, tex: "none", sky: null, skyKey: null, envTex: null, busy: false, errs: [], swapped: [] };
const TEXQ = () => SET.tex || (TOUCH ? "med" : "high");
const UVM = { asphalt: 4, walk: 4, sand: 9000 };   // metres per 1.0 of UV on that material (see MB in the world code, and the ground plane)
function texLoad(url, srgb) {
  return new THREE.TextureLoader().loadAsync(url).then((t) => {
    t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = srgb ? THREE.SRGBColorSpace : THREE.NoColorSpace;
    t.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy()); return t;
  });
}
// swap a material everywhere in the scene (also inside material arrays)
function swapMat(old, m) {
  scene.traverse((o) => {
    if (!o.isMesh) return;
    if (o.material === old) o.material = m;
    else if (Array.isArray(o.material)) o.material = o.material.map((x) => (x === old ? m : x));
  });
}
async function loadTextures() {
  const q = (ASSET.q = TEXQ()); if (q === "low") { ASSET.tex = "code"; return; }
  const res = q === "high" ? "2k" : "1k";
  for (const [name, a] of Object.entries((window.ASSETS || {}).textures || {})) {
    const old = MAT[a.mat]; if (!old) continue;
    try {
      const [c, n, r] = await Promise.all([texLoad(`${a.dir}/${res}/color.jpg`, true), texLoad(`${a.dir}/${res}/normal.jpg`, false), texLoad(`${a.dir}/${res}/roughness.jpg`, false)]);
      const rep = (UVM[a.mat] || 4) / a.tile; [c, n, r].forEach((t) => t.repeat.set(rep, rep));
      const m = new THREE.MeshStandardMaterial({ map: c, normalMap: n, roughnessMap: r, roughness: 1, metalness: 0, color: a.tint ?? 0xffffff,
        side: old.side, polygonOffset: old.polygonOffset, polygonOffsetFactor: old.polygonOffsetFactor, envMapIntensity: 0.35 });
      m.normalScale.set(0.8, 0.8);
      swapMat(old, m); MAT[a.mat] = m; old.dispose(); ASSET.swapped.push(name);
    } catch (e) { ASSET.errs.push(name + ": " + (e.message || e)); }
  }
  ASSET.tex = res;
}
// sky light for the current time of day: the HDR photo becomes the environment (soft light + reflections)
async function loadSky() {
  const key = timeKey(), a = ((window.ASSETS || {}).skies || {})[key];
  if (!a || ASSET.skyKey === key || TEXQ() === "low") return;
  ASSET.skyKey = key;
  try {
    const hdr = await new RGBELoader().loadAsync(a.file);
    if (ASSET.skyKey !== key) { hdr.dispose(); return; }   // time changed while loading
    hdr.mapping = THREE.EquirectangularReflectionMapping;
    const pm = new THREE.PMREMGenerator(renderer), env = pm.fromEquirectangular(hdr).texture; pm.dispose(); hdr.dispose();
    if (ASSET.envTex) ASSET.envTex.dispose();
    ASSET.envTex = env; ASSET.sky = key; scene.environment = env;   // lights world PBR materials
    // your car's paint and bonnet reflect the real sky now
    const was = MYCAR.env;
    PM.traverse((o) => { if (o.isMesh && o.material && o.material.envMap === was) o.material.envMap = env; });
    if (MYCAR.bonnet) MYCAR.bonnet.traverse((o) => { if (o.isMesh && o.material && o.material.envMap) o.material.envMap = env; });
    MYCAR.env = env;
  } catch (e) { ASSET.errs.push("sky " + key + ": " + (e.message || e)); ASSET.skyKey = null; }
}
async function loadAssets() {
  if (ASSET.busy) return; ASSET.busy = true;
  try { await loadSky(); await loadTextures(); } finally { ASSET.busy = false; }
}
const assetInfo = () => ({ q: ASSET.q, tex: ASSET.tex, sky: ASSET.sky, swapped: ASSET.swapped, errs: ASSET.errs, env: !!(scene && scene.environment) });
