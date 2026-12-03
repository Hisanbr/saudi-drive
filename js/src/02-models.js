// =====================================================================
// VEHICLE & PEOPLE MODELS
// =====================================================================
const GEO = {};
function initGeo() {
  GEO.body = new THREE.BoxGeometry(1.8, 0.62, 4.3);
  GEO.cabin = new THREE.BoxGeometry(1.6, 0.55, 2.2);
  GEO.wheel = new THREE.CylinderGeometry(0.34, 0.34, 0.26, 14).rotateZ(Math.PI / 2);
  GEO.lamp = new THREE.BoxGeometry(0.32, 0.12, 0.06);
  GEO.shadow = new THREE.PlaneGeometry(2.1, 4.6).rotateX(-Math.PI / 2);
}
// cars are made from their side outline (cars.js), extruded across the width; geometry shared per model, colour per car
function carGeo(key) {
  GEO.cars = GEO.cars || {};
  if (GEO.cars[key]) return GEO.cars[key];
  const C = window.CARS[key] || window.CARS.sedan, W = C.width;
  const shapeOf = (pts) => { const s = new THREE.Shape(); pts.forEach(([z, y], i) => (i ? s.lineTo(z, y) : s.moveTo(z, y))); return s; };
  const ext = (pts, w, bevel) => { const e = new THREE.ExtrudeGeometry(shapeOf(pts), bevel ? { depth: w, bevelEnabled: true, bevelSize: 0.05, bevelThickness: 0.06, bevelSegments: 2 } : { depth: w, bevelEnabled: false }); e.rotateY(Math.PI / 2); e.translate(-w / 2, 0, 0); e.computeVertexNormals(); return e; };
  // the windows sit a touch proud of the body (the body's rounded edge would hide them otherwise)
  const cx = C.glass.reduce((s, p) => s + p[0], 0) / C.glass.length, cy = C.glass.reduce((s, p) => s + p[1], 0) / C.glass.length;
  const gp = C.glass.map(([z, y]) => [cx + (z - cx) * 1.06, cy + (y - cy) * 1.1 + 0.015]);
  const body = ext(C.side, W, true), glass = ext(gp, W + 0.18, false);
  const top = C.glass.slice().sort((a, b) => b[1] - a[1]).slice(0, 2), y = Math.max(top[0][1], top[1][1]) + 0.025;
  const z0 = Math.min(top[0][0], top[1][0]), z1 = Math.max(top[0][0], top[1][0]);
  const roof = new THREE.BoxGeometry(W - 0.2, 0.05, z1 - z0 + 0.1); roof.translate(0, y, -(z0 + z1) / 2);
  return (GEO.cars[key] = { C, body, glass, roof, rim: new THREE.CylinderGeometry(C.wr * 0.62, C.wr * 0.62, 0.28, 12).rotateZ(Math.PI / 2) });
}
const CAR_KEYS = () => Object.keys(window.CARS);
// ---- Kenney Car Kit models (models/*.glb, CC0). Loaded before boot; if any fails, that car uses the outline model.
import { MeshoptDecoder } from "./meshopt_decoder.module.js";
import * as BGU from "./BufferGeometryUtils.js";
const KM = {}, HERO = { root: null, err: "" };
function loadModels() {
  const H = (window.CARS[CARKEY] || {}).hero;
  const hero = H ? new Promise((res) => { const L = new GLTFLoader(); L.setMeshoptDecoder(MeshoptDecoder);
    // v0.42: phones load the lighter copy (lo, ~1/3 of the triangles, made with gltf-transform simplify) unless Car detail = full
    HERO.file = H.lo && (SET.carDetail ? SET.carDetail === "lo" : TOUCH) ? H.lo : H.file;
    L.load(`models/${HERO.file}`, (g) => { HERO.root = g.scene; res(); }, undefined, (e) => { HERO.err = String(e && e.message || e); res(); }); }) : Promise.resolve();
  const names = new Set([...Object.values(window.CARS || {}).map((c) => c.model), ...(window.TRAFFIC_LOOKS || []).map((t) => t.model)].filter(Boolean));
  const L = new GLTFLoader();
  const one = (n) => new Promise((res) => L.load(`models/${n}.glb`, (g) => { try { KM[n] = prepModel(g.scene); } catch (e) { console.warn("model", n, e); } res(); }, undefined, () => res()));
  return Promise.race([Promise.all([...[...names].map(one), hero]), new Promise((r) => setTimeout(r, 25000))]);
}
// one palette texture (colormap.png): the car's paint is the palette cell its body uses most; we repaint that cell per colour
function prepModel(root) {
  let map = null, body = null; const wheels = [];
  root.traverse((o) => {
    if (!o.isMesh) return;
    map = map || o.material.map;
    if (/^wheel/.test(o.name) || /^wheel/.test(o.parent && o.parent.name)) return;
    if (/body/.test(o.name) || /body/.test(o.parent && o.parent.name)) body = body || o;
  });
  root.children.forEach((o) => { if (/^wheel/.test(o.name)) wheels.push(o.name); });
  const cnt = {};
  if (body && body.geometry.attributes.uv) {
    const uv = body.geometry.attributes.uv, idx = body.geometry.index;
    const n = idx ? idx.count : uv.count;
    for (let i = 0; i < n; i++) { const k = idx ? idx.getX(i) : i; const c = Math.floor(clamp(uv.getX(k), 0, 0.999) * 16) + "," + Math.floor(clamp(uv.getY(k), 0, 0.999) * 4); cnt[c] = (cnt[c] || 0) + 1; }
  }
  // the paint = the most-used palette cell that is a real colour (greys are bumpers, trim, tyres, glass)
  let paint = null;
  if (map && map.image) {
    const cv = document.createElement("canvas"); cv.width = 16; cv.height = 4; const cx = cv.getContext("2d"); cx.drawImage(map.image, 0, 0, 16, 4);
    const px = cx.getImageData(0, 0, 16, 4).data;
    paint = Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a]).find((k) => { const [c, r] = k.split(",").map(Number), i = (r * 16 + c) * 4; return Math.max(px[i], px[i + 1], px[i + 2]) - Math.min(px[i], px[i + 1], px[i + 2]) > 45; }) || null;
  }
  const box = new THREE.Box3().setFromObject(root), size = box.getSize(new THREE.Vector3());
  return { root, map, paint, wheels, box, size, mats: {} };
}
function paintTex(M, color) {
  if (M.mats[color]) return M.mats[color];
  let tex = M.map;
  if (M.paint && M.map && M.map.image) {
    const img = M.map.image, cv = document.createElement("canvas"); cv.width = img.width; cv.height = img.height;
    const cx = cv.getContext("2d"); cx.drawImage(img, 0, 0);
    const cw = cv.width / 16, ch = cv.height / 4, [pc, pr] = M.paint.split(",").map(Number);
    const target = new THREE.Color(color), avg = (col) => { const d = cx.getImageData(col * cw, pr * ch, cw, ch).data; let r = 0, g = 0, b = 0; for (let i = 0; i < d.length; i += 4) { r += d[i]; g += d[i + 1]; b += d[i + 2]; } const q = d.length / 4; return [r / q, g / q, b / q]; };
    const a0 = avg(pc);
    // the paint usually spans the cell and its twin column (light/shade pair): repaint both if they're the same hue
    const cols = [pc]; for (const nb of [pc - 1, pc + 1]) if (nb >= 0 && nb < 16) { const a = avg(nb); if (Math.hypot(a[0] - a0[0], a[1] - a0[1], a[2] - a0[2]) < 70) cols.push(nb); }
    const L0 = Math.max(20, (a0[0] + a0[1] + a0[2]) / 3);
    for (const col of cols) {
      const im = cx.getImageData(col * cw, pr * ch, cw, ch), d = im.data;
      for (let i = 0; i < d.length; i += 4) { const k = clamp(((d[i] + d[i + 1] + d[i + 2]) / 3) / L0, 0.55, 1.3); d[i] = clamp(target.r * 255 * k, 0, 255); d[i + 1] = clamp(target.g * 255 * k, 0, 255); d[i + 2] = clamp(target.b * 255 * k, 0, 255); }
      cx.putImageData(im, col * cw, pr * ch);
    }
    tex = new THREE.CanvasTexture(cv); tex.flipY = false; tex.colorSpace = THREE.SRGBColorSpace;
  }
  return (M.mats[color] = new THREE.MeshLambertMaterial({ map: tex }));
}
function kenneyMesh(color, key, model, keep) {
  const M = KM[model], C = window.CARS[key] || window.CARS.sedan;
  const g = new THREE.Group(), s = C.len / M.size.z;
  const mat = keep ? (M.mats.own = M.mats.own || new THREE.MeshLambertMaterial({ map: M.map })) : paintTex(M, color);
  const inner = M.root.clone(true);
  inner.traverse((o) => { if (o.isMesh) { o.material = mat; o.castShadow = true; } });
  inner.scale.setScalar(s); inner.rotation.y = Math.PI;   // Kenney cars face +z; ours face -z
  inner.position.set(-(M.box.min.x + M.box.max.x) / 2 * s * -1, -M.box.min.y * s, (M.box.min.z + M.box.max.z) / 2 * s);
  g.add(inner);
  const wheels = M.wheels.map((n) => { const w = inner.getObjectByName(n); w.rotation.order = "YXZ"; return { o: w, front: /front/.test(n), y0: w.rotation.y, sg: Math.abs(w.rotation.y) > 1.5 ? -1 : 1 }; });
  const W = M.size.x * s, H = M.size.y * s, front = C.len / 2, back = -C.len / 2;
  const head = new THREE.MeshBasicMaterial({ color: 0xfff6d0 }), tail = new THREE.MeshBasicMaterial({ color: 0x7a0f14 });
  const lampG = new THREE.BoxGeometry(0.26, 0.08, 0.03);
  for (const x of [-0.33, 0.33]) {
    const h = new THREE.Mesh(lampG, head); h.position.set(x * W, H * 0.4, -front - 0.02); g.add(h);
    const t = new THREE.Mesh(lampG, tail); t.position.set(x * W, H * 0.45, -back + 0.02); g.add(t);
  }
  const sh = new THREE.Mesh(GEO.shadow, MAT.shadow); sh.scale.set(W / 1.8, 1, C.len / 4.3); sh.position.y = 0.03; g.add(sh);
  const none = new THREE.Object3D();
  g.userData = { tail, cab: none, roof: none, body: inner, C, front, back, headMat: head, wheels, wr: 0.3 * s, kenney: true, hx: W / 2 - 0.06, indY: H * 0.42, revY: H * 0.32 };
  return g;
}
// ---- HERO CAR (v0.34): a detailed model (models/hero/*.glb, meshopt-compressed) for YOUR car only.
// Sized to the garage numbers, front turned to -z, the four wheels found by material + position and put on pivots
// (spin + steer), the rest merged per material (few draw calls), paint recoloured, glass made see-through.
function heroMesh(color) {
  const C = CAR, H = C.hero, g = new THREE.Group(), inner = new THREE.Group(), src = HERO.root;
  inner.add(src); g.add(inner);
  src.updateMatrixWorld(true);
  const b0 = new THREE.Box3().setFromObject(src), sz = b0.getSize(new THREE.Vector3()), c0 = b0.getCenter(new THREE.Vector3());
  const s = C.len / sz.z, flip = H.front === "+z";
  src.scale.multiplyScalar(s); src.position.set(-c0.x * s, -b0.min.y * s, -c0.z * s);
  if (flip) inner.rotation.y = Math.PI;
  g.updateMatrixWorld(true);
  const re = (r) => (r ? new RegExp(r, "i") : null), wRe = re(H.wheels), tRe = re(H.tyre), pRe = re(H.paint), gRe = re(H.glass), lRe = re(H.lights);
  const inv = new THREE.Matrix4().copy(g.matrixWorld).invert(), tmp = new THREE.Box3(), meshes = [];
  src.traverse((o) => { if (o.isMesh) meshes.push(o); });
  const boxOf = (o) => tmp.setFromObject(o).clone().applyMatrix4(inv);
  // wheels: tyres give each corner's centre and radius; other wheel parts join the nearest tyre
  const corners = {};
  for (const o of meshes) if (tRe && tRe.test(o.material.name)) { const b = boxOf(o), c = b.getCenter(new THREE.Vector3()); if (Math.abs(c.x) < C.width * 0.25) continue; corners[(c.x < 0 ? "L" : "R") + (c.z < 0 ? "F" : "B")] = { c, r: (b.max.y - b.min.y) / 2, parts: [] }; }
  for (const o of meshes) {
    if (!wRe || !wRe.test(o.material.name)) continue;
    const b = boxOf(o), c = b.getCenter(new THREE.Vector3()); let best = null, bd = 1e9;
    for (const k in corners) { const d = c.distanceTo(corners[k].c); if (d < bd) { bd = d; best = corners[k]; } }
    if (best && bd < best.r * 0.8 && b.max.y - b.min.y < best.r * 2.3) { best.parts.push(o); o.userData.wheel = true; }
  }
  const wheels = [];
  for (const k in corners) {
    const W = corners[k], pv = new THREE.Group(); pv.position.copy(W.c); pv.rotation.order = "YXZ"; g.add(pv);
    for (const o of W.parts) pv.attach(o);
    wheels.push({ o: pv, front: k[1] === "F", y0: 0, sg: 1 });
  }
  // materials: paint, glass, lights; then merge the body per material
  const col = new THREE.Color(color), mats = new Map();
  const fix = (m) => {
    if (mats.has(m)) return mats.get(m);
    let n = m;
    if (pRe && pRe.test(m.name)) { n = m.clone(); n.color = col.clone(); n.roughness = 0.28; n.metalness = 0.35; n.userData.paint = true; }
    else if (gRe && gRe.test(m.name)) { n = m.clone(); n.transparent = true; n.opacity = 0.38; n.color = new THREE.Color(0x1d2429); n.roughness = 0.05; n.metalness = 0.2; n.depthWrite = false; n.map = null; }
    else if (lRe && lRe.test(m.name)) { n = m.clone(); n.emissive = new THREE.Color(0x2a2a2a); }
    mats.set(m, n); return n;
  };
  const groups = new Map();
  for (const o of meshes) {
    if (o.userData.wheel) { o.material = fix(o.material); o.castShadow = true; continue; }
    const m = fix(o.material), geo = o.geometry.clone(), M = new THREE.Matrix4().multiplyMatrices(inv, o.matrixWorld);
    // un-pack compressed attributes so the pieces can be joined
    const out = new THREE.BufferGeometry();
    for (const an of ["position", "normal", "uv"]) { const at = geo.getAttribute(an); if (!at) continue; const n = at.itemSize, arr = new Float32Array(at.count * n);
      for (let i = 0; i < at.count; i++) { arr[i * n] = at.getX(i); if (n > 1) arr[i * n + 1] = at.getY(i); if (n > 2) arr[i * n + 2] = at.getZ(i); } out.setAttribute(an, new THREE.BufferAttribute(arr, n)); }
    if (geo.index) out.setIndex(Array.from(geo.index.array)); out.applyMatrix4(M);
    const key = m.uuid + (out.getAttribute("uv") ? "u" : "") + (out.getAttribute("normal") ? "n" : "");
    if (!groups.has(key)) groups.set(key, { m, list: [] }); groups.get(key).list.push(out);
    o.parent.remove(o);
  }
  const body = new THREE.Group(); g.add(body);
  for (const { m, list } of groups.values()) {
    let geo = null; try { geo = list.length > 1 ? BGU.mergeGeometries(list) : list[0]; } catch (e) { geo = null; }
    const parts = geo ? [geo] : list;
    for (const pg of parts) { if (!pg.getAttribute("normal")) pg.computeVertexNormals(); const mm = new THREE.Mesh(pg, m); mm.castShadow = !m.transparent; body.add(mm); }
  }
  inner.remove(src);
  // lamps you can switch: soft glowing patches over the model's own lamps (head: white, tail: red, brighter when braking)
  const bb = new THREE.Box3().setFromObject(body).applyMatrix4(inv), W = bb.max.x - bb.min.x, Ht = bb.max.y - bb.min.y, front = -bb.min.z, back = -bb.max.z;
  const head = new THREE.MeshBasicMaterial({ color: 0xe8e2c8, transparent: true, opacity: 0.35, blending: THREE.AdditiveBlending, depthWrite: false });
  const tail = new THREE.MeshBasicMaterial({ color: 0x7a0f14, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false });
  const lampG = new THREE.PlaneGeometry(0.3, 0.1), Lm = H.lamps || { front: [0.34, 0.55], rear: [0.36, 0.6] };
  for (const sd of [-1, 1]) {
    const h = new THREE.Mesh(lampG, head); h.position.set(sd * Lm.front[0] * W, Lm.front[1] * Ht, -front - 0.03); h.rotation.y = Math.PI; g.add(h);
    const t = new THREE.Mesh(lampG, tail); t.position.set(sd * Lm.rear[0] * W, Lm.rear[1] * Ht, -back + 0.03); g.add(t);
  }
  const sh = new THREE.Mesh(GEO.shadow, MAT.shadow); sh.scale.set(C.width / 1.8, 1, C.len / 4.3); sh.position.y = 0.03; g.add(sh);
  const none = new THREE.Object3D(), wr = Object.values(corners)[0] ? Object.values(corners)[0].r : C.wr;
  g.userData = { tail, cab: none, roof: none, body, C, front, back, headMat: head, wheels, wr, kenney: true, hero: true,
    paintMats: [...mats.values()].filter((m) => m.userData.paint), hx: C.width / 2 - 0.08, indY: Ht * 0.5, revY: Ht * 0.5 };
  return g;
}
function carMesh(color, key = "sedan", look = null, player = false) {
  if (player && HERO.root && CAR.hero) { try { return heroMesh(color); } catch (e) { HERO.err = "build: " + e.message; console.warn("hero car", e); } }
  const model = look ? look.model : (window.CARS[key] || {}).model;
  if (model && KM[model]) return kenneyMesh(color, key, model, look && look.keep);
  const g = new THREE.Group(), S = carGeo(key), C = S.C, paint = new THREE.MeshLambertMaterial({ color });
  const body = new THREE.Mesh(S.body, paint); g.add(body);
  const cab = new THREE.Mesh(S.glass, MAT.glass); g.add(cab);
  const roof = new THREE.Mesh(S.roof, paint); g.add(roof);
  const hx = C.width / 2 - 0.04, ws = C.wr / 0.34;
  for (const z of C.wheels) for (const sd of [-1, 1]) {
    const w = new THREE.Mesh(GEO.wheel, MAT.tyre); w.scale.set(1, ws, ws); w.position.set(sd * hx, C.wr, z); g.add(w);
    const rim = new THREE.Mesh(S.rim, MAT.rim); rim.position.set(sd * (hx + 0.02), C.wr, z); g.add(rim);
  }
  const front = C.side.reduce((m, p) => Math.max(m, p[0]), 0), back = C.side.reduce((m, p) => Math.min(m, p[0]), 0);
  const head = new THREE.MeshBasicMaterial({ color: 0xfff6d0 }), tail = new THREE.MeshBasicMaterial({ color: 0x7a0f14 });
  for (const x of [-0.6, 0.6]) {
    const h = new THREE.Mesh(GEO.lamp, head); h.position.set(x * C.width / 1.8, C.wr + 0.4, -front - 0.05); g.add(h);
    const t = new THREE.Mesh(GEO.lamp, tail); t.position.set(x * C.width / 1.8, C.wr + 0.46, -back + 0.05); g.add(t);
  }
  const grille = new THREE.Mesh(new THREE.BoxGeometry(0.7, 0.12, 0.04), MAT.dark); grille.position.set(0, C.wr + 0.26, -front - 0.07); g.add(grille);
  const sh = new THREE.Mesh(GEO.shadow, MAT.shadow); sh.scale.set(C.width / 1.8, 1, C.len / 4.3); sh.position.y = 0.03; g.add(sh);
  g.traverse((o) => { if (o.isMesh && o !== sh) o.castShadow = true; });
  g.userData = { tail, cab, roof, body, C, front, back, headMat: head };
  return g;
}
function truckMesh() {
  const g = new THREE.Group();
  const cargo = new THREE.Mesh(new THREE.BoxGeometry(2.4, 2.6, 6.5), lam(0xe8e2d4)); cargo.position.set(0, 1.9, 1.1); g.add(cargo);
  const cab = new THREE.Mesh(new THREE.BoxGeometry(2.3, 2.1, 1.8), lam(0x2f6fb3)); cab.position.set(0, 1.55, -3.1); g.add(cab);
  for (const z of [-3.2, 0.5, 3.3]) for (const x of [-1.05, 1.05]) { const w = new THREE.Mesh(GEO.wheel, MAT.tyre); w.scale.set(1.1, 1.3, 1.3); w.position.set(x, 0.45, z); g.add(w); }
  const sh = new THREE.Mesh(new THREE.PlaneGeometry(2.6, 9).rotateX(-Math.PI / 2), MAT.shadow); sh.position.y = 0.03; g.add(sh);
  return g;
}
function pedMesh(c) {
  const g = new THREE.Group();
  const b = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.26, 1.35, 7), lam(c)); b.position.y = 0.68; g.add(b);
  const h = new THREE.Mesh(new THREE.SphereGeometry(0.15, 8, 6), lam(0xb98a62)); h.position.y = 1.5; g.add(h);
  return g;
}
function camelMesh() {
  const g = new THREE.Group(), m = lam(0xb98a4e);
  const body = new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.8, 2), m); body.position.y = 1.7; g.add(body);
  const hump = new THREE.Mesh(new THREE.SphereGeometry(0.5, 8, 6), m); hump.position.set(0, 2.15, 0.1); g.add(hump);
  const neck = new THREE.Mesh(new THREE.BoxGeometry(0.3, 1.1, 0.3), m); neck.position.set(0, 2.2, -1.1); neck.rotation.x = 0.5; g.add(neck);
  const head = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.3, 0.65), m); head.position.set(0, 2.75, -1.45); g.add(head);
  for (const [x, z] of [[-0.25, -0.75], [0.25, -0.75], [-0.25, 0.75], [0.25, 0.75]]) { const l = new THREE.Mesh(new THREE.BoxGeometry(0.16, 1.4, 0.16), m); l.position.set(x, 0.7, z); g.add(l); }
  return g;
}
const place = (obj, x, y, a, h = 0) => { obj.position.set(x, h, -y); obj.rotation.y = -a; };

