/* =====================================================================
   SAUDI DRIVE — engine.  Data lives in level.js (map), rules.js (fines), signs.js (signs).
   Sections: utils · settings · route builder · world · agents · player · rules · HUD · input ·
             camera · loop & auto-quality · test mode & autopilot
   ===================================================================== */
import * as THREE from "three";
import { GLTFLoader } from "./GLTFLoader.js";

const LV = window.LEVEL, FINES = window.FINES, MIST = window.MISTAKES, SIGNS = window.SIGNS, SNAMES = window.SIGN_NAMES;
const $ = (s) => document.querySelector(s);
import { D2R, F, RT, clamp, wrapA, TYPES, RING, ZB, URBAN, MEDIAN, LANE, lanesOfPt, edgeOf, cornerR, levelToNet, mapToNet, freeRoute, buildRouteLine, findRoute, buildNetRoute, indexNet, nodeAt, nearestEdge, edgeEnd, junctionPath, ringPath } from "./net.js";
const V3 = (x, y, h = 0) => new THREE.Vector3(x, h, -y);
const fmt = (n) => n.toLocaleString("en-US");

// ---------------- settings (remembered on this device) ----------------
const SET = Object.assign({ ctl: "wheel", cam: "chase", vib: true, cards: true, quality: "auto", steer: 1 }, (() => {
  try { return JSON.parse(localStorage.getItem("sdz.settings") || "{}"); } catch (e) { return {}; }
})());
const saveSet = () => { try { localStorage.setItem("sdz.settings", JSON.stringify(SET)); } catch (e) {} };
const TOUCH = matchMedia("(pointer: coarse)").matches || "ontouchstart" in window;

// =====================================================================
// NETWORK + MISSION ROUTE  (built in net.js)
// =====================================================================
// Game mode: "mission" (level.js route, checkpoints) or "free" (Jeddah district, drive anywhere, fines but no checkpoints).
// Chosen in the menu; the page reloads into the other mode. #free in the address also opens free drive.
// MODE: "mission" = Training route (level.js), "free" = Jeddah free drive, "jm:N" = Jeddah mission N (map-jeddah.js).
// Chosen in the menu; changing it reloads the page (#<mode>-go starts straight away). #free / #jm:0 in the address work too.
const MODE = (() => {
  const h = decodeURIComponent(location.hash); const m = h.match(/(free|jm:\d+|mission|taxi|delivery)/); if (m) return m[1]; if (/go/.test(h)) return "mission";
  try { return localStorage.getItem("sdz.mode") || "mission"; } catch (e) { return "mission"; }
})();
const FREE = (MODE === "free" || MODE === "taxi" || MODE === "delivery" || MODE.startsWith("jm:")) && !!window.JEDDAH;   // Jeddah world: no checkpoints
const JOBK = FREE && (MODE === "taxi" || MODE === "delivery") ? MODE : null;   // taxi shift / delivery run: chained random jobs
const JM = FREE && MODE.startsWith("jm:") ? (window.JEDDAH.missions || [])[+MODE.slice(3)] || null
  : JOBK === "taxi" ? { name: "Taxi shift", brief: "Pick up 3 passengers and drive them smoothly: no hard braking, no sharp turns.", job: true }
  : JOBK === "delivery" ? { name: "Delivery run", brief: "4 fragile parcels across Jeddah, then back to the depot. Smooth and legal.", job: true } : null;
const NET = FREE ? mapToNet(window.JEDDAH) : levelToNet(LV);   // the map as a road network (see net.js)
// a place on a hand-made map: {from: node id, to: node id, at: metres from 'from'} -> {e, dir, s}
const spot = (d) => {
  for (const e of NET.edges) {
    if (e.n0.def.id === d.from && e.n1.def.id === d.to) return { e, dir: 1, s: clamp(d.at, 2, e.len - 2) };
    if (e.n1.def.id === d.from && e.n0.def.id === d.to) return { e, dir: -1, s: clamp(e.len - d.at, 2, e.len - 2) };
  }
  throw new Error("map-jeddah.js: no road from " + d.from + " to " + d.to);
};
// random place on a city street or avenue, 450-1500 m (straight line) from a point
let jobSeed = 12345; const jobRnd = () => ((jobSeed = (jobSeed * 16807) % 2147483647) / 2147483647);   // jobs: own random sequence (tests can repeat it)
const randomSpot = (x, y, min = 450, max = 1500) => {
  for (let t = 0; t < 400; t++) {
    const e = NET.edges[(jobRnd() * NET.edges.length) | 0]; if (!URBAN(e.pts[0].type) || e.len < 90) continue;
    let dir = jobRnd() < 0.5 ? 1 : -1; if (e.oneway) dir = e.oneway;
    const s = 35 + jobRnd() * (e.len - 70), p = e.pts[Math.round(s / e.len * (e.pts.length - 1))], d = Math.hypot(p.x - x, p.y - y);
    if (d >= min && d <= max) return { e, dir, s };
  }
  return { e: NET.spawn ? NET.spawn.e : NET.edges[0], dir: 1, s: 20 };
};
let TARGET = JM && !JM.job ? spot(JM.to) : null;
if (JM && !JM.job) NET.spawn = spot(JM.from);
if (JM && JM.job) { NET.spawn = randomSpot(0, 0, 0, 700); TARGET = randomSpot(NET.spawn.e.pts[0].x, NET.spawn.e.pts[0].y); }
const RT_ = JM ? buildNetRoute(NET, findRoute(NET, NET.spawn, TARGET), NET.spawn, TARGET)   // Jeddah mission: GPS route
  : FREE ? freeRoute(NET) : buildRouteLine(NET, LV);                                          // free drive / Training route
indexNet(NET);
const { R } = RT_;
const zoneAt = (s, z) => RT_.zones.some((q) => q.z === z && s >= q.s0 && s <= q.s1);
const sampleAt = (s) => {
  let lo = 0, hi = R.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (R[m].s <= s) lo = m; else hi = m; }
  return R[lo];
};
const pointAt = (s, d = 0) => {
  const p = sampleAt(s), q = R[Math.min(R.length - 1, p.i + 1)];
  const t = q.s > p.s ? clamp((s - p.s) / (q.s - p.s), 0, 1) : 0;
  const x = p.x + (q.x - p.x) * t, y = p.y + (q.y - p.y) * t, r = RT(p.ta);
  return { x: x + r[0] * d, y: y + r[1] * d, a: p.ta, p };
};
function locate(px, py, hint) {
  let lo = 0, hi = R.length - 2, best = null;
  if (hint != null) { lo = Math.max(0, hint - 50); hi = Math.min(R.length - 2, hint + 50); }
  for (let i = lo; i <= hi; i++) {
    const A = R[i], B = R[i + 1], dx = B.x - A.x, dy = B.y - A.y, L2 = dx * dx + dy * dy || 1;
    const t = clamp(((px - A.x) * dx + (py - A.y) * dy) / L2, 0, 1);
    const qx = A.x + dx * t, qy = A.y + dy * t, dist = Math.hypot(px - qx, py - qy);
    if (!best || dist < best.dist) best = { i, t, dist, qx, qy };
  }
  if (hint != null && best.dist > 30) return locate(px, py, null);
  const A = R[best.i], B = R[best.i + 1], r = RT(A.ta);
  best.s = A.s + (B.s - A.s) * best.t;
  best.d = (px - best.qx) * r[0] + (py - best.qy) * r[1];
  best.p = best.t < 0.5 ? A : B;
  return best;
}

// =====================================================================
// WORLD
// =====================================================================
const canvas = $("#c");
let renderer, scene, camera, sun, SKY, HEMI;
// quality levels: pixel ratio, how far you can see (fog), real shadows
const QL = [{ pr: 2, fog: 700, aa: true, sh: true }, { pr: 1.5, fog: 560, aa: false, sh: true }, { pr: 1.25, fog: 450, aa: false, sh: false }, { pr: 1, fog: 340, aa: false, sh: false }];
let qLevel = SET.quality === "auto" ? (TOUCH ? 2 : 0) : +SET.quality;

const MAT = {};
const lam = (c, o = {}) => new THREE.MeshLambertMaterial(Object.assign({ color: c }, o));
// small textures drawn in code (no image files): asphalt grain, pavement tiles, sand, building windows
function canvasTex(w, h, draw, rep = 1) {
  const cv = document.createElement("canvas"); cv.width = w; cv.height = h; draw(cv.getContext("2d"), w, h);
  const t = new THREE.CanvasTexture(cv); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; t.repeat.set(rep, rep); return t;
}
const noise = (c, w, h, base, amp, n) => { c.fillStyle = base; c.fillRect(0, 0, w, h); for (let i = 0; i < n; i++) { const v = (Math.random() - 0.5) * amp; c.fillStyle = v > 0 ? `rgba(255,255,255,${v})` : `rgba(0,0,0,${-v})`; c.fillRect(Math.random() * w, Math.random() * h, 1 + Math.random() * 2, 1 + Math.random() * 2); } };
function initMats() {
  MAT.asphalt = lam(0xffffff, { side: THREE.DoubleSide, map: canvasTex(128, 128, (c, w, h) => noise(c, w, h, "#5d6066", 0.22, 2600)) });
  MAT.white = lam(0xf4f4f4, { side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2 });
  MAT.yellow = lam(0xf0c02c, { side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2 });
  MAT.walk = lam(0xffffff, { side: THREE.DoubleSide, map: canvasTex(128, 128, (c, w, h) => { noise(c, w, h, "#d8cfbd", 0.12, 900); c.strokeStyle = "rgba(120,105,85,.45)"; c.lineWidth = 2; for (let i = 0; i <= 4; i++) { c.beginPath(); c.moveTo(i * 32, 0); c.lineTo(i * 32, h); c.stroke(); c.beginPath(); c.moveTo(0, i * 32); c.lineTo(w, i * 32); c.stroke(); } }) });
  MAT.curb = lam(0xffffff, { side: THREE.DoubleSide, map: canvasTex(64, 16, (c, w, h) => { for (let i = 0; i < 4; i++) { c.fillStyle = i % 2 ? "#f2f2f2" : "#c4302b"; c.fillRect(i * 16, 0, 16, h); } }) });   // red-white kerb paint
  MAT.island = lam(0x7aa356, { side: THREE.DoubleSide });
  MAT.sand = lam(0xffffff, { map: canvasTex(256, 256, (c, w, h) => noise(c, w, h, "#e3cb9b", 0.16, 5000), 900) });
  MAT.dune = lam(0xdcbf8c);
  MAT.green = lam(0x2f7d4a, { side: THREE.DoubleSide, transparent: true, opacity: 0.55, polygonOffset: true, polygonOffsetFactor: -3 });
  MAT.pole = lam(0x8f969c);
  MAT.trunk = lam(0x8a6a45);
  MAT.leaf = lam(0x3f7d3a);
  MAT.dark = lam(0x22262b);
  MAT.glass = lam(0x2a3640);
  MAT.tyre = lam(0x1b1b1b);
  MAT.rim = lam(0xb9c0c7);
  MAT.cone = lam(0xff7a1a);
  MAT.bump = lam(0xf2c12e);
  MAT.signBack = lam(0x9aa0a6, { side: THREE.FrontSide });
  MAT.shadow = new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.25, depthWrite: false });
}

// mesh builder, split into 300 m squares so the 3D engine skips squares that are out of view (big maps stay fast)
const CHUNK = 300;
class MB {
  constructor() { this.c = new Map(); }
  quad(a, b, c, d, h) {
    const k = Math.floor(a[0] / CHUNK) + "," + Math.floor(a[1] / CHUNK);
    let m = this.c.get(k); if (!m) this.c.set(k, (m = { p: [], i: [], uv: [] }));
    const n = m.p.length / 3;
    for (const q of [a, b, c, d]) { m.p.push(q[0], q[2] ?? h, -q[1]); m.uv.push(q[0] / 4, q[1] / 4); }   // texture laid flat on the ground, 4 m per tile
    m.i.push(n, n + 1, n + 2, n, n + 2, n + 3);
  }
  mesh(mat) {
    const grp = new THREE.Group();
    for (const m of this.c.values()) {
      const g = new THREE.BufferGeometry();
      g.setAttribute("position", new THREE.Float32BufferAttribute(m.p, 3)); g.setAttribute("uv", new THREE.Float32BufferAttribute(m.uv, 2));
      g.setIndex(m.i); g.computeVertexNormals(); g.computeBoundingSphere();
      const ms = new THREE.Mesh(g, mat); ms.matrixAutoUpdate = false; ms.receiveShadow = true; grp.add(ms);
    }
    return grp;
  }
}
const off2 = (p, d) => { const r = RT(p.a); return [p.x + r[0] * d, p.y + r[1] * d]; };
function ribbon(mb, pts, dl, dr, h, dash) {
  let acc = 0;
  for (let i = 0; i < pts.length - 1; i++) {
    const A = pts[i], B = pts[i + 1], L = Math.hypot(B.x - A.x, B.y - A.y);
    const on = !dash || (acc % dash[0]) < dash[1];
    acc += L;
    if (!on) continue;
    const l0 = typeof dl === "function" ? dl(A) : dl, r0 = typeof dr === "function" ? dr(A) : dr;
    const l1 = typeof dl === "function" ? dl(B) : dl, r1 = typeof dr === "function" ? dr(B) : dr;
    mb.quad(off2(A, l0), off2(A, r0), off2(B, r1), off2(B, l1), h);
  }
}
const box2 = (cx, cy, a, du0, du1, dv0, dv1) => {   // rectangle in a local frame (u right, v forward)
  const f = F(a), r = RT(a), P = (u, v) => [cx + r[0] * u + f[0] * v, cy + r[1] * u + f[1] * v];
  return [P(du0, dv0), P(du1, dv0), P(du1, dv1), P(du0, dv1)];
};

const WORLD = { corners: [], solids: [], cones: [], bumps: [], crossings: [], lights: [], signs: [], arms: [] };
const roadPts = [];  // for building placement

const walkW = (t) => (t === "avenue" || t === "avenue3" ? 4.5 : 3.5);   // pavement width
function drawRoad(B, seg, opts = {}) {
  const pts = seg.pts, city = URBAN(seg.type), ave = MEDIAN(seg.type), hwy = seg.type === "highway" || ave;
  ribbon(B.asphalt, pts, (p) => -p.hw, (p) => p.hw, 0.02);
  if (ave) {   // Jeddah-style raised median with planting, open where a U-turn opening is
    let run = [];
    const flush = () => { if (run.length > 3) { ribbon(B.curb, run, (p) => -(p.med || 1.2) / 2, (p) => (p.med || 1.2) / 2, 0.17); ribbon(B.island, run.slice(1, -1), (p) => -(p.med || 1.2) / 2 + 0.2, (p) => (p.med || 1.2) / 2 - 0.2, 0.19); } run = []; };
    pts.forEach((p) => { if (p.uo) flush(); else run.push(p); }); flush();
  } else if (seg.center === "double") { ribbon(B.white, pts, -0.28, -0.12, 0.04); ribbon(B.white, pts, 0.12, 0.28, 0.04); }
  else if (seg.center === "solid") ribbon(B.white, pts, -0.08, 0.08, 0.04);
  else ribbon(B.white, pts, -0.08, 0.08, 0.04, [9, 4]);
  if (hwy) {
    const lanes = Math.max(2, lanesOfPt(pts[pts.length >> 1]));
    for (let k = 1; k < lanes; k++) for (const sd of [-1, 1]) ribbon(B.white, pts, (p) => sd * ((p.med || 0) / 2 + k * LANE) - 0.07, (p) => sd * ((p.med || 0) / 2 + k * LANE) + 0.07, 0.04, [9, 4]);
    if (!ave) { ribbon(B.yellow, pts, (p) => -p.hw + 0.2, (p) => -p.hw + 0.35, 0.04); ribbon(B.yellow, pts, (p) => p.hw - 0.35, (p) => p.hw - 0.2, 0.04); }
  } else if (!city) {
    ribbon(B.white, pts, (p) => -p.hw + 0.15, (p) => -p.hw + 0.3, 0.04);
    ribbon(B.white, pts, (p) => p.hw - 0.3, (p) => p.hw - 0.15, 0.04);
  }
  const W = walkW(seg.type);
  if (seg.type === "city") for (const sd of [-1, 1]) ribbon(B.white, pts, (p) => sd * (p.hw - edgeOf(p)) - 0.06, (p) => sd * (p.hw - edgeOf(p)) + 0.06, 0.04, [6, 3]);   // lane edge: the kerbside strip is for parking/turning
  if (city && !opts.noWalk) {
    ribbon(B.walk, pts, (p) => p.hw, (p) => p.hw + W, 0.15);
    ribbon(B.walk, pts, (p) => -p.hw - W, (p) => -p.hw, 0.15);
    ribbon(B.curb, pts, (p) => p.hw, (p) => p.hw + 0.25, 0.16);
    ribbon(B.curb, pts, (p) => -p.hw - 0.25, (p) => -p.hw, 0.16);
  }
  pts.forEach((p, i) => { if (i % 4 === 0) roadPts.push({ x: p.x, y: p.y, hw: p.hw + (city ? W : 1) }); });
}
const straightPts = (x, y, a, len, hw) => {
  const f = F(a), out = [];
  for (let i = 0; i <= len; i += 1) out.push({ x: x + f[0] * i, y: y + f[1] * i, a, hw });
  return out;
};

function buildWorld() {
  const B = { asphalt: new MB(), white: new MB(), yellow: new MB(), walk: new MB(), curb: new MB(), island: new MB(), green: new MB(), bump: new MB() };
  // roads (every edge of the network, route or not)
  NET.edges.forEach((e) => e.segs.forEach((seg) => drawRoad(B, seg)));
  // junction / roundabout approaches: stop, give-way and lights, by the control set for that approach
  const approach = (n, e) => { const E = edgeEnd(e, n), r = RT(E.hIn); return { E, f: F(E.hIn), r, x: E.p.x, y: E.p.y, hw: E.p.hw, a: E.hIn }; };
  NET.nodes.forEach((n) => {
    if (n.kind === "junction") {
      // asphalt: convex shape through the mouths of all arms (+ the corner between neighbouring arms)
      const P = [];
      const arms = n.edges.map((e) => approach(n, e)).sort((p, q) => wrapA(p.a - n.a) - wrapA(q.a - n.a));
      arms.forEach((A) => { P.push([A.x - A.r[0] * A.hw, A.y - A.r[1] * A.hw], [A.x + A.r[0] * A.hw, A.y + A.r[1] * A.hw]); });
      arms.forEach((A, i) => {
        const Bn = arms[(i + 1) % arms.length];
        if (Bn === A || Math.abs(Math.abs(wrapA(Bn.a - A.a)) - Math.PI / 2) > 0.6) return;   // only neighbours at about 90°
        // corner = where the kerb line of A (on B's side) meets the kerb line of B (on A's side)
        const kerb = (X, Y) => { const s = Math.hypot(X.x + X.r[0] * X.hw - Y.x, X.y + X.r[1] * X.hw - Y.y) < Math.hypot(X.x - X.r[0] * X.hw - Y.x, X.y - X.r[1] * X.hw - Y.y) ? 1 : -1; return [X.x + X.r[0] * X.hw * s, X.y + X.r[1] * X.hw * s]; };
        const a0 = kerb(A, Bn), b0 = kerb(Bn, A), den = A.f[0] * Bn.f[1] - A.f[1] * Bn.f[0];
        if (Math.abs(den) < 0.2) return;
        const t = ((b0[0] - a0[0]) * Bn.f[1] - (b0[1] - a0[1]) * Bn.f[0]) / den, q = [a0[0] + A.f[0] * t, a0[1] + A.f[1] * t];
        if (Math.hypot(q[0] - n.cx, q[1] - n.cy) >= 2 * n.B) return;
        // rounded kerb corner: arc of radius R centred in the corner block, tangent to both kerb lines
        const R = Math.min(cornerR(n.hw), t - 0.5), c = [q[0] - (A.f[0] + Bn.f[0]) * R, q[1] - (A.f[1] + Bn.f[1]) * R];
        if (R < 1) { P.push(q); return; }
        const path = [], st = 9;
        const hd = (dx, dy) => Math.atan2(dx, dy);
        path.push({ x: a0[0], y: a0[1], a: hd(A.f[0], A.f[1]) });
        for (let k = 0; k <= st; k++) {   // from A's kerb (tangent point c + Bn.f·R) round to Bn's kerb (c + A.f·R)
          const th = (k / st) * Math.PI / 2, cs = Math.cos(th), sn = Math.sin(th);
          const dir = [Bn.f[0] * cs + A.f[0] * sn, Bn.f[1] * cs + A.f[1] * sn], tg = [A.f[0] * cs - Bn.f[0] * sn, A.f[1] * cs - Bn.f[1] * sn];
          const x = c[0] + dir[0] * R, y = c[1] + dir[1] * R;
          path.push({ x, y, a: hd(tg[0], tg[1]) }); P.push([x, y]);
        }
        path.push({ x: b0[0], y: b0[1], a: hd(-Bn.f[0], -Bn.f[1]) });
        path.c = c; path.R = R; path.W = walkW(n.type); WORLD.corners.push(path);
        if (URBAN(n.type)) {   // pavement + red-white kerb round the corner, on the block side
          const W = walkW(n.type), rt = RT(path[0].a), side = rt[0] * -Bn.f[0] + rt[1] * -Bn.f[1] > 0 ? 1 : -1;
          ribbon(B.walk, path, side > 0 ? 0 : -W, side > 0 ? W : 0, 0.15);
          ribbon(B.curb, path, side > 0 ? 0 : -0.25, side > 0 ? 0.25 : 0, 0.16);
          path.forEach((p) => { const r = RT(p.a); roadPts.push({ x: p.x + r[0] * side * W / 2, y: p.y + r[1] * side * W / 2, hw: W / 2 + 1 }); });
        }
      });
      P.sort((p, q) => Math.atan2(p[0] - n.cx, p[1] - n.cy) - Math.atan2(q[0] - n.cx, q[1] - n.cy));
      for (let i = 0; i < P.length; i++) { const p = P[i], q = P[(i + 1) % P.length]; B.asphalt.quad([n.cx, n.cy], p, q, q, 0.02); }
      roadPts.push({ x: n.cx, y: n.cy, hw: n.B + 3 });
      n.edges.forEach((e) => {
        const ctl = n.ctl[e.id]; if (!ctl) return;
        const A = approach(n, e), c = [A.x, A.y];
        if (ctl === "stop" || ctl === "light") B.white.quad(...box2(c[0], c[1], A.a, 0, A.hw, -0.55, -0.05), 0.045);
        if (ctl === "none") for (let u = 0.2; u < A.hw; u += 1) B.white.quad(...box2(c[0], c[1], A.a, u, u + 0.55, -0.45, -0.1), 0.045);
        const sx = A.x - A.f[0] * 1 + A.r[0] * (A.hw + 1.3), sy = A.y - A.f[1] * 1 + A.r[1] * (A.hw + 1.3);
        if (ctl === "stop") WORLD.signs.push({ id: "p_stop", x: sx, y: sy, face: A.a });
        if (ctl === "none" && FREE) WORLD.signs.push({ id: "p_yield", x: sx, y: sy, face: A.a });
        if (ctl === "light") WORLD.lights.push({ J: n, e, x: sx, y: sy, a: A.a, far: [A.x + A.f[0] * (2 * n.B + 1) - A.r[0] * (A.hw + 1.3), A.y + A.f[1] * (2 * n.B + 1) - A.r[1] * (A.hw + 1.3)] });
      });
    } else if (n.kind === "ring") {
      const { Ro, Ri, ST } = RING, N = 56;
      for (let i = 0; i < N; i++) {
        const t0 = (i / N) * 2 * Math.PI, t1 = ((i + 1) / N) * 2 * Math.PI, P = (t, rad) => n.loc(t, rad);
        B.asphalt.quad(P(t0, Ri), P(t0, Ro), P(t1, Ro), P(t1, Ri), 0.02);
        B.curb.quad(P(t0, Ri - 0.35), P(t0, Ri), P(t1, Ri), P(t1, Ri - 0.35), 0.2);
        B.island.quad(P(t0, 0), P(t0, Ri - 0.35), P(t1, Ri - 0.35), P(t1, 0), 0.18);
      }
      roadPts.push({ x: n.cx, y: n.cy, hw: Ro + 4 });
      n.edges.forEach((e) => {
        const da = edgeEnd(e, n).hIn + Math.PI, f = F(da);   // arm direction, pointing out of the roundabout
        drawRoad(B, { pts: straightPts(n.cx + f[0] * Ro, n.cy + f[1] * Ro, da, ST, n.hw), type: "city", center: "broken" });
        for (let u = 0.3; u < n.hw; u += 1) B.white.quad(...box2(n.cx + f[0] * (Ro + 0.6), n.cy + f[1] * (Ro + 0.6), da, -u - 0.55, -u, -0.2, 0.25), 0.045);
      });
    } else if (n.kind === "end" && n.wall) {
      const e = n.edges[0], E = edgeEnd(e, n), f = F(E.hIn);
      WORLD.solids.push({ x: E.p.x + f[0] * 4, y: E.p.y + f[1] * 4, a: E.hIn, w: 2 * E.p.hw + 10, d: 6, h: 9 });
    }
  });
  // multi-lane roads: solid lane lines and lane arrows in the last 30 m before a junction
  const arrow = (mb, x, y, h, kinds) => {
    const f = F(h), r = RT(h), L = (u, v) => [x + r[0] * u + f[0] * v, y + r[1] * u + f[1] * v], q = (a, b, c, d) => mb.quad(L(...a), L(...b), L(...c), L(...d), 0.045);
    q([-0.15, -2.6], [0.15, -2.6], [0.15, 0.4], [-0.15, 0.4]);
    if (kinds.includes("S")) { q([-0.15, 0.4], [0.15, 0.4], [0.15, 1.2], [-0.15, 1.2]); q([-0.6, 1.2], [0.6, 1.2], [0, 2.4], [0, 2.4]); }
    for (const [k, sd] of [["R", 1], ["L", -1]]) if (kinds.includes(k)) {
      q([0, 0.1], [0, 0.4], [sd * 0.9, 0.4], [sd * 0.9, 0.1]); q([sd * 0.9, -0.35], [sd * 0.9, 0.85], [sd * 1.9, 0.25], [sd * 1.9, 0.25]);
    }
  };
  NET.nodes.forEach((n) => {
    if (n.kind !== "junction") return;
    n.edges.forEach((e) => {
      const E = edgeEnd(e, n), p = E.p; if (!MEDIAN(p.type) || e.len < 45) return;
      if (e.oneway && e.oneway === E.away) return;                    // nobody drives into the junction on this road
      const lanes = lanesOfPt(p), m2 = (p.med || 0) / 2, f = F(E.hIn), r = RT(E.hIn);
      const turns = new Set(n.edges.filter((o) => o !== e && !(o.oneway && o.oneway !== edgeEnd(o, n).away)).map((o) => { const t = wrapA(edgeEnd(o, n).hIn + Math.PI - E.hIn); return t > 0.6 ? "R" : t < -0.6 ? "L" : "S"; }));
      for (let k = 1; k < lanes; k++) { const u = m2 + k * LANE; B.white.quad(...box2(p.x, p.y, E.hIn, u - 0.08, u + 0.08, -30, -0.6), 0.046); }
      for (let k = 0; k < lanes; k++) {
        let kinds = k === 0 ? ["L", lanes === 2 ? "S" : ""] : k === lanes - 1 ? ["R", "S"] : ["S"];
        kinds = kinds.filter((t) => turns.has(t)); if (!kinds.length) kinds = [...turns].filter((t) => t !== "L" || k === 0).slice(0, 1);
        const u = m2 + LANE * (k + 0.5), c = [p.x - f[0] * 14 + r[0] * u, p.y - f[1] * 14 + r[1] * u];
        if (kinds.length) arrow(B.white, c[0], c[1], E.hIn, kinds);
      }
    });
  });
  // one-way roads: No Entry signs where you would enter against the flow
  NET.edges.forEach((e) => {
    if (!e.oneway) return;
    const n = e.oneway > 0 ? e.n1 : e.n0, E = edgeEnd(e, n), f = F(E.hIn), r = RT(E.hIn), b = E.p, k = 1.5;
    for (const sd of [-1, 1]) WORLD.signs.push({ id: "r_noentry", x: b.x - f[0] * k + r[0] * (b.hw + 1.2) * sd, y: b.y - f[1] * k + r[1] * (b.hw + 1.2) * sd, face: E.hIn + Math.PI });
  });
  // free drive: road signs are placed automatically from the map data (limits, zones, roundabouts, lights, extra signs)
  if (FREE) NET.edges.forEach((e) => {
    const put = (id, s, dir, speed) => {
      s = clamp(s, 1, e.len - 1);
      const p = e.pts.reduce((b, q) => (Math.abs(q.s - s) < Math.abs(b.s - s) ? q : b), e.pts[0]);
      const h = p.a + (dir > 0 ? 0 : Math.PI), r = RT(h), o = p.hw + (URBAN(p.type) ? 1.6 : 2.4);
      WORLD.signs.push({ id, speed, x: p.x + r[0] * o, y: p.y + r[1] * o, face: h, fe: { e, dir, s } });
    };
    const limAt = (s) => e.lim[clamp(Math.round(s), 0, e.lim.length - 1)];
    for (const dir of [1, -1]) {
      if (e.oneway && e.oneway !== dir) continue;
      const S = (d) => (dir > 0 ? d : e.len - d);          // metres from this direction's start -> edge position
      if (e.len > 40) put(null, S(12), dir, limAt(S(14)));
      (e.def.zones || []).forEach((z) => {
        const a0 = dir > 0 ? z.at : e.len - z.at - z.len, a1 = a0 + z.len;   // zone start/end in this direction
        if (z.z === "school") put("w_school", S(a0 - 25), dir);
        if (z.limit) { put(null, S(a0), dir, z.limit); put(null, S(a1 + 2), dir, limAt(S(a1 + 6))); }
      });
      (e.def.signs || []).forEach((g) => { if ((g.dir || 1) === dir) put(g.id, S(g.at), dir); });
      const end = dir > 0 ? e.n1 : e.n0;
      if (end.kind === "ring") { if (e.len > 70) put("w_round", S(e.len - 60), dir); put("m_round", S(e.len - 20), dir); put("p_yield", S(e.len - 6), dir); }
      if (end.kind === "junction" && end.ctl[e.id] === "light" && e.len > 120) put("w_lights", S(e.len - 70), dir);
      if (end.kind === "junction" && end.ctl[e.id] === "stop" && e.len > 120) put("w_stopahead", S(e.len - 60), dir);
    }
    // street features: zebra crossings, speed bumps, road works (lane closed with cones)
    const P0 = e.pts[0], hw = P0.hw;
    (e.crossings || []).forEach((c) => {
      const p = ePos(e, c.s, 1, 0);
      for (let u = -hw + 0.3; u < hw - 0.3; u += 1.1) B.white.quad(...box2(p.x, p.y, p.h, u, u + 0.55, -1.5, 1.5), 0.045);
      for (const dir of [1, -1]) { if (e.oneway && e.oneway !== dir) continue; put("i_ped", c.s - dir * 3, dir); if ((dir > 0 ? c.s : e.len - c.s) > 60) put("w_ped", c.s - dir * 45, dir); }
    });
    (e.bumps || []).forEach((b) => {
      const p = ePos(e, b.s, 1, 0);
      B.bump.quad(...box2(p.x, p.y, p.h, -hw, hw, -0.45, 0.45), 0.09);
      for (const dir of [1, -1]) { if (e.oneway && e.oneway !== dir) continue; if ((dir > 0 ? b.s : e.len - b.s) > 45) put("w_bump", b.s - dir * 35, dir); }
    });
    (e.works || []).forEach((w) => {
      const line = hw - edgeOf(e.pts[0]) - LANE;   // between the right lane (closed) and the next one, in the works' direction
      const at = (d) => w.s0 + w.dir * 0 + d;   // edge s for travel distance d from the works start
      const sAt = (d) => (w.dir > 0 ? w.s0 + d : w.s1 - d), len = w.s1 - w.s0;
      for (let d = -24; d <= len; d += 6) { const q = ePos(e, sAt(d), w.dir, d < 0 ? line + (hw - 0.4 - line) * (-d / 24) : line + 0.25); WORLD.cones.push({ x: q.x, y: q.y, hit: false }); }
      put("t_works", sAt(-160), w.dir); put("t_lane", sAt(-90), w.dir);
    });
  });
  // events that leave marks on the road
  RT_.EV.forEach((e) => {
    const P = pointAt(e.s), p = P.p;
    if (e.k === "sign") {
      const side = e.side === "L" ? -1 : 1, d = side > 0 ? p.dmax + (p.type === "city" ? 1.6 : 2.4) : p.dmin - p.hw + p.off - (p.type === "city" ? 1.6 : 2.4);
      const q = pointAt(e.s, d); WORLD.signs.push({ id: e.id, x: q.x, y: q.y, face: P.a, ev: e });
    }
    if (e.k === "limit") { const q = pointAt(e.s, p.dmax + (p.type === "city" ? 1.6 : 2.4)); WORLD.signs.push({ speed: e.v, x: q.x, y: q.y, face: P.a, ev: e }); }
    if (e.k === "bump") {
      const c = pointAt(e.s, -p.off);
      B.bump.quad(...box2(c.x, c.y, P.a, -p.hw, p.hw, -0.45, 0.45), 0.09);
      WORLD.bumps.push({ s: e.s });
    }
    if (e.k === "crossing") {
      const c = pointAt(e.s, -p.off);
      for (let u = -p.hw + 0.3; u < p.hw - 0.3; u += 1.1) B.white.quad(...box2(c.x, c.y, P.a, u, u + 0.55, -1.5, 1.5), 0.045);
      WORLD.crossings.push({ s: e.s, x: c.x, y: c.y, a: P.a, hw: p.hw });
    }
    if (e.k === "cones") {
      for (let s = e.s; s < e.s + e.len; s += 6) { const c = pointAt(s, -0.2 + (s === e.s ? 1.2 : 0)); WORLD.cones.push({ x: c.x, y: c.y, hit: false }); }
      for (let i = 0; i < 4; i++) { const c = pointAt(e.s - 24 + i * 6, 1.5 - i * 0.45); WORLD.cones.push({ x: c.x, y: c.y, hit: false }); }
    }
    if (e.k === "finish") {
      const c = pointAt(e.s, 0);
      if (!JOBK) B.green.quad(...box2(c.x, c.y, P.a, -1.4, 1.4, -3.2, 3.2), 0.05);   // jobs use a moving marker instead
      WORLD.finish = { s: e.s };
    }
  });
  // stop line at roundabout give-way handled above; build meshes
  const add = (mb, mat) => { const m = mb.mesh(mat); scene.add(m); return m; };
  add(B.asphalt, MAT.asphalt); add(B.white, MAT.white); add(B.yellow, MAT.yellow); add(B.walk, MAT.walk);
  add(B.curb, MAT.curb); add(B.island, MAT.island); add(B.green, MAT.green); add(B.bump, MAT.bump);
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(9000, 9000), MAT.sand);
  ground.rotation.x = -Math.PI / 2; ground.position.y = -0.02; scene.add(ground);
  buildScenery();
  buildSigns();
}

// deterministic random
let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const nearRoad = (x, y, rad) => roadPts.some((p) => Math.abs(p.x - x) < 80 && Math.abs(p.y - y) < 80 && Math.hypot(p.x - x, p.y - y) < p.hw + rad);

function buildScenery() {
  let ss = 7; const rnd = () => ((ss = (ss * 16807) % 2147483647) / 2147483647);   // own random stream: scenery changes never shift traffic
  const blds = [], palms = [], lamps = [], dunes = [], mosques = [], stations = [];
  let mosqueGap = 6, stationGap = 12; WORLD.mosques = mosques; WORLD.stations = stations;
  const pal = [0xfbf8f2, 0xf1e7d4, 0xe8dcc4, 0xf6efe2, 0xdcc9a6, 0xeee4d6, 0xe6d2b5, 0xf3ece0];
  NET.edges.forEach((e) => e.segs.forEach((seg) => {
    const pts = seg.pts;
    for (let i = 6; i < pts.length - 6; i++) {
      const p = pts[i];
      if (URBAN(seg.type)) {
        if (seg.type === "avenue" && i % 22 === 0 && i > 10 && i < pts.length - 10) palms.push({ x: p.x, y: p.y, s: 1.1 });
        if (i % 15 === 0) for (const sd of [-1, 1]) {
          const w = 9 + rnd() * 7, dp = 9 + rnd() * 7, h = 5 + rnd() * 14, o = p.hw + walkW(seg.type) + 1.2 + dp / 2;
          const r = RT(p.a), x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!nearRoad(x, y, Math.max(w, dp) * 0.5) && !blds.some((b) => Math.hypot(b.x - x, b.y - y) < (Math.max(b.w, b.d) + Math.max(w, dp)) * 0.5) && !mosques.some((b) => Math.hypot(b.x - x, b.y - y) < (Math.max(b.w, b.d) + Math.max(w, dp)) * 0.5) && !stations.some((b) => Math.hypot(b.x - x, b.y - y) < 16 + Math.max(w, dp) * 0.5))
          {
            const big = seg.type === "avenue" || seg.type === "avenue3", u = rnd();
            if (!big && w > 12 && dp > 12 && mosqueGap-- <= 0) { mosques.push({ x, y, a: p.a + (sd > 0 ? 0 : Math.PI), w: w + 4, d: dp + 4 }); mosqueGap = 26; }
            else if (big && stationGap-- <= 0 && sd > 0) { const o2 = p.hw + walkW(seg.type) + 12; const sx = p.x + r[0] * o2, sy = p.y + r[1] * o2; if (!nearRoad(sx, sy, 11) && !blds.some((b) => Math.hypot(b.x - sx, b.y - sy) < 16 + Math.max(b.w, b.d) * 0.5) && !stations.some((b) => Math.hypot(b.x - sx, b.y - sy) < 600)) { stations.push({ x: sx, y: sy, a: p.a }); stationGap = 90; } }
            else blds.push({ x, y, a: p.a, w, d: dp, h, c: pal[(rnd() * pal.length) | 0], floors: big ? 3 + ((u * 4) | 0) : 1 + ((u * 4) | 0), shop: big ? u < 0.85 : u < 0.45 });
          }
        }
        if (i % 34 === 17) for (const sd of [-1, 1]) {   // street lamps along the kerb
          const r = RT(p.a), o = p.hw + 0.7, x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!NET.nodes.some((n) => n.cx !== undefined && Math.hypot(n.cx - x, n.cy - y) < (n.B || 30) + 6)) lamps.push({ x, y, a: p.a + (sd > 0 ? 0 : Math.PI) });
        }
        if (i % 22 === 11) for (const sd of [-1, 1]) {
          const r = RT(p.a), o = p.hw + 1.9, x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!RT_.juncs.some((J) => Math.hypot(J.cx - x, J.cy - y) < J.B + 5) && !RT_.rings.some((G) => Math.hypot(G.cx - x, G.cy - y) < RING.Ro + 6)) palms.push({ x, y, s: 0.85 + rnd() * 0.4 });
        }
      } else {
        if (seg.type === "highway" && i % 55 === 0) { const r = RT(p.a), o = p.hw + 1.8; lamps.push({ x: p.x + r[0] * o, y: p.y + r[1] * o, a: p.a }); lamps.push({ x: p.x - r[0] * o, y: p.y - r[1] * o, a: p.a + Math.PI }); }
        if (i % 9 === 0) for (const sd of [-1, 1]) {
          const o = p.hw + 25 + rnd() * 140, r = RT(p.a), x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!nearRoad(x, y, 18)) dunes.push({ x, y, sx: 10 + rnd() * 26, sy: 2 + rnd() * 6, sz: 8 + rnd() * 20, a: rnd() * 6 });
        }
      }
    }
  }));

  WORLD.solids.forEach((s) => blds.push({ x: s.x, y: s.y, a: s.a, w: s.w, d: s.d, h: s.h, c: 0xd9c8a8, solid: true }));
  RT_.rings.forEach((G) => { for (let i = 0; i < 5; i++) { const t = (i / 5) * 6.283; palms.push({ x: G.cx + Math.cos(t) * 4.5, y: G.cy + Math.sin(t) * 4.5, s: 1.1 }); } });
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), col = new THREE.Color();
  // ---- buildings (sdz-29): Jeddah-style blocks drawn by floors and bays, shops on the ground floor, roof details ----
  const FLOOR = 3.3, SIGNC = ["#1f8a4c", "#c8342b", "#2c64b0", "#e8822a", "#f2f2f2", "#6a3f9e", "#0f7d86"];
  const facTex = (floors, bays, shop, lit, sd) => {
    let r = sd; const rr = () => ((r = (r * 16807) % 2147483647) / 2147483647);
    return canvasTex(256, floors * 64, (c, w, h) => {
      if (lit) { c.fillStyle = "#000"; c.fillRect(0, 0, w, h); } else noise(c, w, h, "#f7f3ec", 0.07, 600);
      const bw = w / bays;
      for (let f = 0; f < floors; f++) {
        const y0 = h - (f + 1) * 64;
        if (f === 0 && shop) {   // shop front: signboard, glass, shutters
          for (let k = 0; k < bays; k++) {
            const x = k * bw + 3, sc = SIGNC[(rr() * SIGNC.length) | 0];
            if (lit) { c.fillStyle = "#fff1c4"; c.fillRect(x, y0 + 22, bw - 6, 40); c.fillStyle = sc; c.fillRect(x, y0 + 4, bw - 6, 16); continue; }
            c.fillStyle = sc; c.fillRect(x, y0 + 4, bw - 6, 16);
            c.fillStyle = sc === "#f2f2f2" ? "#2a3a4a" : "rgba(255,255,255,.9)";
            for (let t = 0; t < 3; t++) c.fillRect(x + 8 + t * (bw - 22) / 3, y0 + 9 + (t % 2) * 2, (bw - 30) / 3, 5);   // lettering (shapes only)
            c.fillStyle = "#2f4253"; c.fillRect(x, y0 + 22, bw - 6, 40);
            c.fillStyle = "rgba(190,225,245,.35)"; c.fillRect(x + 3, y0 + 25, (bw - 12) / 2, 34);
            c.fillStyle = "#9aa3aa"; c.fillRect(x + (bw - 6) / 2, y0 + 22, 3, 40);
            if (rr() < 0.3) { c.fillStyle = "#b9bfc4"; c.fillRect(x, y0 + 22, bw - 6, 40); c.fillStyle = "#9ea5ab"; for (let l = 0; l < 10; l++) c.fillRect(x, y0 + 24 + l * 4, bw - 6, 1); }
          }
          continue;
        }
        for (let k = 0; k < bays; k++) {
          const x = k * bw + bw * 0.22, ww = bw * 0.56, on = lit && rr() < 0.5;
          if (lit) { if (on) { c.fillStyle = rr() < 0.75 ? "#ffd58a" : "#cfe8ff"; c.fillRect(x, y0 + 14, ww, 34); } continue; }
          const mash = rr() < 0.14;   // Hijazi wooden screen (rawasheen)
          c.fillStyle = "#d9cfbf"; c.fillRect(x - 4, y0 + 10, ww + 8, 42);
          if (mash) { c.fillStyle = "#7b4f2c"; c.fillRect(x - 2, y0 + 8, ww + 4, 46); c.fillStyle = "#5e3a1f"; for (let l = 0; l < 8; l++) c.fillRect(x, y0 + 12 + l * 5, ww, 2); for (let l = 0; l < 5; l++) c.fillRect(x + l * ww / 4, y0 + 10, 2, 42); }
          else { c.fillStyle = "#3b5263"; c.fillRect(x, y0 + 14, ww, 34); c.fillStyle = "rgba(255,255,255,.22)"; c.fillRect(x + 3, y0 + 16, ww * 0.3, 30); c.fillStyle = "#d9cfbf"; c.fillRect(x + ww / 2 - 1, y0 + 14, 2, 34); }
          if (!mash && rr() < 0.35) { c.fillStyle = "#e8e8e8"; c.fillRect(x + ww * 0.15, y0 + 50, ww * 0.7, 10); c.fillStyle = "#9aa"; c.fillRect(x + ww * 0.15, y0 + 54, ww * 0.7, 1); }   // AC unit
        }
        c.fillStyle = "rgba(150,135,110,.35)"; c.fillRect(0, y0 + 62, w, 2);   // floor line
      }
    });
  };
  const roofMat = lam(0xffffff, { map: canvasTex(64, 64, (c, w, h) => noise(c, w, h, "#cfc8bb", 0.12, 400)) });
  const bGeo = new THREE.BoxGeometry(1, 1, 1);
  const groups = {};
  blds.forEach((b) => {
    if (b.solid) { b.floors = Math.max(1, Math.round(b.h / FLOOR)); b.shop = false; }
    b.bays = b.w < 11 ? 3 : 4; b.h = b.floors * FLOOR;
    const k = b.floors + "|" + b.bays + "|" + (b.shop ? 1 : 0); (groups[k] = groups[k] || []).push(b);
  });
  WORLD.bldMats = [];
  let gi = 0;
  for (const k in groups) {
    const [fl, bays, shop] = k.split("|").map(Number), list = groups[k];
    const m = lam(0xffffff, { map: facTex(fl, bays, !!shop, false, 101 + gi * 7), emissiveMap: facTex(fl, bays, !!shop, true, 101 + gi * 7), emissive: 0x000000 });
    WORLD.bldMats.push(m); gi++;
    const im = new THREE.InstancedMesh(bGeo, [m, m, roofMat, roofMat, m, m], list.length);
    im.castShadow = true; im.receiveShadow = true;
    list.forEach((b, i) => { q.setFromAxisAngle(up, -b.a); m4.compose(V3(b.x, b.y, b.h / 2), q, sc.set(b.w, b.h, b.d)); im.setMatrixAt(i, m4); im.setColorAt(i, col.setHex(b.c)); });
    scene.add(im);
  }
  // roof: cornice band + water tanks + AC boxes
  const corn = new THREE.InstancedMesh(bGeo, lam(0xffffff), blds.length);
  const tanks = [], acs = [];
  blds.forEach((b, i) => {
    q.setFromAxisAngle(up, -b.a); m4.compose(V3(b.x, b.y, b.h + 0.3), q, sc.set(b.w + 0.35, 0.6, b.d + 0.35)); corn.setMatrixAt(i, m4); corn.setColorAt(i, col.setHex(b.c).multiplyScalar(0.86));
    if (b.solid) return;
    const r = RT(b.a), f = F(b.a), n = 1 + ((b.w * 7) | 0) % 2;
    for (let t = 0; t < n; t++) { const u = (t - (n - 1) / 2) * b.w * 0.35, v = -b.d * 0.2; tanks.push([b.x + r[0] * u + f[0] * v, b.y + r[1] * u + f[1] * v, b.h, (b.w * 13 + t) % 3]); }
    acs.push([b.x + f[0] * b.d * 0.2, b.y + f[1] * b.d * 0.2, b.h, b.a]);
  });
  scene.add(corn);
  const tk = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.75, 0.75, 1.5, 10), lam(0xffffff), Math.max(1, tanks.length));
  const tCols = [0xf4f4f4, 0x4f86c6, 0xe9d9b0];
  tanks.forEach((t, i) => { m4.compose(V3(t[0], t[1], t[2] + 0.75 + 0.6), q.identity(), sc.set(1, 1, 1)); tk.setMatrixAt(i, m4); tk.setColorAt(i, col.setHex(tCols[t[3]])); });
  tk.castShadow = true; scene.add(tk);
  const ac = new THREE.InstancedMesh(bGeo, lam(0xd7dadd), Math.max(1, acs.length));
  acs.forEach((a, i) => { m4.compose(V3(a[0], a[1], a[2] + 0.6 + 0.45), q.setFromAxisAngle(up, -a[3]), sc.set(1.4, 0.9, 1.0)); ac.setMatrixAt(i, m4); });
  scene.add(ac);
  // mosques: white hall, green or white dome, minaret with a balcony and a crescent tip
  const domeM = new THREE.InstancedMesh(new THREE.SphereGeometry(1, 16, 10, 0, Math.PI * 2, 0, Math.PI / 2), lam(0xffffff), Math.max(1, mosques.length));
  const drumM = new THREE.InstancedMesh(new THREE.CylinderGeometry(1, 1, 1, 16), lam(0xf6f3ec), Math.max(1, mosques.length));
  const minM = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.9, 1.1, 1, 8), lam(0xf6f3ec), Math.max(1, mosques.length));
  const balM = new THREE.InstancedMesh(new THREE.CylinderGeometry(1.5, 1.2, 0.8, 8), lam(0xe2d8c4), Math.max(1, mosques.length));
  const tipM = new THREE.InstancedMesh(new THREE.ConeGeometry(1, 3.2, 8), lam(0x2f8f5b), Math.max(1, mosques.length));
  const hallM = new THREE.InstancedMesh(bGeo, [MAT.mosque = lam(0xffffff, { map: canvasTex(256, 128, (c, w, h) => { noise(c, w, h, "#fbf8f1", 0.05, 300); c.fillStyle = "#3b5263"; for (let k = 0; k < 5; k++) { const x = 18 + k * 48; c.beginPath(); c.moveTo(x, 110); c.lineTo(x, 55); c.arc(x + 12, 55, 12, Math.PI, 0); c.lineTo(x + 24, 110); c.fill(); } c.fillStyle = "#2f8f5b"; c.fillRect(0, 0, w, 10); }) }), MAT.mosque, roofMat, roofMat, MAT.mosque, MAT.mosque], Math.max(1, mosques.length));
  mosques.forEach((mq, i) => {
    q.setFromAxisAngle(up, -mq.a); const r = RT(mq.a), f = F(mq.a), H = 7, R = Math.min(mq.w, mq.d) * 0.32;
    m4.compose(V3(mq.x, mq.y, H / 2), q, sc.set(mq.w, H, mq.d)); hallM.setMatrixAt(i, m4);
    m4.compose(V3(mq.x, mq.y, H + 0.8), q, sc.set(R, 1.6, R)); drumM.setMatrixAt(i, m4);
    m4.compose(V3(mq.x, mq.y, H + 1.6), q, sc.set(R, R * 1.05, R)); domeM.setMatrixAt(i, m4); domeM.setColorAt(i, col.setHex(i % 2 ? 0x2f8f5b : 0xf2f0ea));
    const mx = mq.x + r[0] * mq.w * 0.42 - f[0] * mq.d * 0.42, my = mq.y + r[1] * mq.w * 0.42 - f[1] * mq.d * 0.42;
    m4.compose(V3(mx, my, 12), q.identity(), sc.set(1, 24, 1)); minM.setMatrixAt(i, m4);
    m4.compose(V3(mx, my, 18), q.identity(), sc.set(1, 1, 1)); balM.setMatrixAt(i, m4);
    m4.compose(V3(mx, my, 25.6), q.identity(), sc.set(0.95, 1, 0.95)); tipM.setMatrixAt(i, m4);
  });
  [hallM, drumM, domeM, minM, balM, tipM].forEach((o) => { o.castShadow = true; o.count = mosques.length; scene.add(o); });
  // fuel stations (scenery only): canopy on posts, pump islands, tall price pole
  stations.forEach((st) => {
    const g = new THREE.Group(), white = lam(0xf4f4f4), green = lam(0x1f8a4c);
    const add = (geo, mat, x, y, z) => { const o = new THREE.Mesh(geo, mat); o.position.set(x, y, z); o.castShadow = true; g.add(o); return o; };
    add(new THREE.BoxGeometry(16, 1.0, 10), white, 0, 5.6, 0); add(new THREE.BoxGeometry(16.1, 0.35, 10.1), green, 0, 5.0, 0);
    for (const x of [-5.5, 5.5]) for (const z of [-2.5, 2.5]) add(new THREE.BoxGeometry(0.4, 5, 0.4), white, x, 2.5, z);
    for (const x of [-5.5, 0, 5.5]) { add(new THREE.BoxGeometry(1.2, 0.25, 4.5), lam(0xd0d0d0), x, 0.13, 0); add(new THREE.BoxGeometry(0.7, 1.7, 0.9), green, x, 1.1, -1); add(new THREE.BoxGeometry(0.7, 1.7, 0.9), green, x, 1.1, 1); }
    add(new THREE.BoxGeometry(9, 4, 6), lam(0xefe9df), 0, 2, 9);   // shop
    add(new THREE.BoxGeometry(9.1, 0.8, 6.1), green, 0, 3.8, 9);
    add(new THREE.BoxGeometry(0.4, 9, 0.4), lam(0x9aa0a6), -9.5, 4.5, -4); add(new THREE.BoxGeometry(2.6, 3.4, 0.35), green, -9.5, 8.2, -4);
    const sl = new THREE.Mesh(new THREE.BoxGeometry(2.2, 2.2, 0.37), white); sl.position.set(-9.5, 8.6, -4); g.add(sl);
    const pad = new THREE.Mesh(new THREE.PlaneGeometry(22, 26).rotateX(-Math.PI / 2), MAT.asphalt); pad.position.set(0, 0.04, 3); pad.receiveShadow = true; g.add(pad);
    g.position.copy(V3(st.x, st.y, 0)); g.rotation.y = -st.a + Math.PI; scene.add(g);
  });
  // date palms: segmented trunk + a crown of drooping fronds (one shared geometry, instanced)
  const trunkTex = canvasTex(32, 128, (c, w, h) => { c.fillStyle = "#8d6b47"; c.fillRect(0, 0, w, h); for (let y = 0; y < h; y += 8) { c.fillStyle = "#6f5236"; c.fillRect(0, y, w, 3); c.fillStyle = "#a6825a"; c.fillRect(0, y + 4, w, 1); } });
  const crownGeo = (() => {
    const pos = [], colr = [], idx = []; const cA = new THREE.Color(0x3f8a3a), cB = new THREE.Color(0x77a83f);
    const N = 11, SEG = 6;
    for (let f = 0; f < N; f++) {
      const ang = (f / N) * Math.PI * 2 + (f % 2) * 0.2, up0 = f % 3 === 0 ? 0.9 : f % 3 === 1 ? 0.45 : 0.1, L = 3.4 + (f % 2) * 0.6;
      const dx = Math.cos(ang), dz = Math.sin(ang), px = -dz, pz = dx, base = pos.length / 3;
      for (let k = 0; k <= SEG; k++) {
        const t = k / SEG, d = t * L, y = up0 * d - 0.55 * d * d / L * 1.6 + 0.2, wdt = 0.55 * Math.sin(Math.PI * Math.min(1, t * 1.15)) + 0.05;
        pos.push(dx * d + px * wdt, y, dz * d + pz * wdt, dx * d - px * wdt, y - 0.05, dz * d - pz * wdt);
        const cc = cA.clone().lerp(cB, t); colr.push(cc.r, cc.g, cc.b, cc.r * 0.85, cc.g * 0.85, cc.b * 0.85);
        if (k < SEG) { const a0 = base + k * 2; idx.push(a0, a0 + 1, a0 + 2, a0 + 1, a0 + 3, a0 + 2); }
      }
    }
    const g = new THREE.BufferGeometry(); g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute("color", new THREE.Float32BufferAttribute(colr, 3)); g.setIndex(idx); g.computeVertexNormals(); return g;
  })();
  const tm = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.17, 0.26, 1, 7), lam(0xffffff, { map: trunkTex }), palms.length);
  const cm = new THREE.InstancedMesh(crownGeo, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }), palms.length);
  palms.forEach((p, i) => {
    trunkTex.repeat.set(1, 3);
    m4.compose(V3(p.x, p.y, 2.9 * p.s), q.identity(), sc.set(1, 5.8 * p.s, 1)); tm.setMatrixAt(i, m4);
    m4.compose(V3(p.x, p.y, 5.8 * p.s), q.setFromAxisAngle(up, (i * 2.399) % 6.283), sc.set(p.s, p.s, p.s)); cm.setMatrixAt(i, m4);
  });
  tm.castShadow = true; cm.castShadow = true;
  scene.add(tm, cm);
  // street lamps
  const lp = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.09, 0.12, 9, 5), MAT.pole, lamps.length);
  const lh = new THREE.InstancedMesh(new THREE.BoxGeometry(0.35, 0.18, 1.6), MAT.pole, lamps.length);
  lamps.forEach((l, i) => {
    m4.compose(V3(l.x, l.y, 4.5), q.identity(), sc.set(1, 1, 1)); lp.setMatrixAt(i, m4);
    const r = RT(l.a); m4.compose(V3(l.x - r[0] * 0.8, l.y - r[1] * 0.8, 9), q.setFromAxisAngle(up, -l.a + Math.PI / 2), sc.set(1, 1, 1)); lh.setMatrixAt(i, m4);
  });
  MAT.lampHead = new THREE.MeshBasicMaterial({ color: 0x8f969c });
  lh.material = MAT.lampHead;
  // pools of light under the lamps (only shown at night)
  const pool = canvasTex(64, 64, (c, w, h) => { const gr = c.createRadialGradient(32, 32, 2, 32, 32, 31); gr.addColorStop(0, "rgba(255,214,150,0.55)"); gr.addColorStop(1, "rgba(255,214,150,0)"); c.fillStyle = gr; c.fillRect(0, 0, w, h); });
  const pm = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: pool, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false }), lamps.length);
  lamps.forEach((l, i) => { const r = RT(l.a); m4.compose(V3(l.x - r[0] * 1.6, l.y - r[1] * 1.6, 0.06), q.identity(), sc.set(16, 1, 16)); pm.setMatrixAt(i, m4); });
  pm.visible = false; WORLD.pools = pm;
  scene.add(lp, lh, pm);
  // dunes
  const dm = new THREE.InstancedMesh(new THREE.SphereGeometry(1, 9, 6), MAT.dune, dunes.length);
  dunes.forEach((d, i) => { m4.compose(V3(d.x, d.y, -0.4), q.setFromAxisAngle(up, d.a), sc.set(d.sx, d.sy, d.sz)); dm.setMatrixAt(i, m4); });
  scene.add(dm);
  // cones
  const co = new THREE.InstancedMesh(new THREE.ConeGeometry(0.28, 0.75, 8), MAT.cone, Math.max(1, WORLD.cones.length));
  WORLD.cones.forEach((c, i) => { m4.compose(V3(c.x, c.y, 0.38), q.identity(), sc.set(1, 1, 1)); co.setMatrixAt(i, m4); });
  WORLD.coneMesh = co; scene.add(co);
}

// ---------- signs (SVG drawings -> textures) ----------
const texCache = {};
function svgTex(key, svg) {
  if (texCache[key]) return texCache[key];
  const vb = (svg.match(/viewBox="([^"]+)"/) || [0, "0 0 100 100"])[1].split(/\s+/).map(Number);
  const asp = vb[2] / vb[3], H = 256, W = Math.round(256 * asp);
  const cv = document.createElement("canvas"); cv.width = W; cv.height = H;
  const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4;
  const img = new Image();
  img.onload = () => { cv.getContext("2d").drawImage(img, 0, 0, W, H); tex.needsUpdate = true; };
  img.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
  texCache[key] = { tex, asp };
  return texCache[key];
}
function buildSigns() {
  const poles = [];
  const geo = new THREE.PlaneGeometry(1, 1);
  // signs for different directions placed close together hide each other (you see the grey back of one in front of yours):
  // move a sign towards its own drivers until no differently-facing sign is within 4.5 m
  const placed = [];
  WORLD.signs.forEach((s) => {
    const f = F(s.face);
    for (let k = 0; k < 5; k++) {
      if (!placed.some((o) => Math.cos(o.face - s.face) < 0.7 && Math.hypot(o.x - s.x, o.y - s.y) < 4.5)) break;
      s.x -= f[0] * 2.5; s.y -= f[1] * 2.5;   // face = heading of the drivers who read it, so step back along their way in
    }
    placed.push(s);
  });
  WORLD.signs.forEach((s) => {
    const svg = s.speed ? window.speedSvg(s.speed) : SIGNS[s.id];
    if (!svg) return;
    const { tex, asp } = svgTex(s.speed ? "spd" + s.speed : s.id, svg);
    const wide = asp > 1.3, w = wide ? 2.6 : 1.05, h = w / asp, top = wide ? 3.6 : 2.7;
    const m = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ map: tex, transparent: true, alphaTest: 0.4, side: THREE.FrontSide }));
    m.scale.set(w, h, 1); m.position.copy(V3(s.x, s.y, top - h / 2)); m.rotation.y = -s.face; scene.add(m);
    const back = new THREE.Mesh(geo, MAT.signBack); back.scale.set(w * 0.96, h * 0.96, 1); back.position.copy(m.position); back.rotation.y = -s.face + Math.PI; scene.add(back);
    poles.push({ x: s.x, y: s.y, h: top - h + 0.1 });
    if (wide) { const r = RT(s.face); poles.push({ x: s.x + r[0] * w * 0.4, y: s.y + r[1] * w * 0.4, h: top - h + 0.1 }); s.x2 = 1; }
  });
  const pm = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.05, 0.05, 1, 5), MAT.pole, Math.max(1, poles.length));
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3();
  poles.forEach((p, i) => { m4.compose(V3(p.x, p.y, p.h / 2), q, sc.set(1, p.h, 1)); pm.setMatrixAt(i, m4); });
  scene.add(pm);
  // traffic lights
  WORLD.lights.forEach((L) => {
    const g = new THREE.Group();
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 3.2, 6), MAT.pole); pole.position.y = 1.6; g.add(pole);
    const hous = new THREE.Mesh(new THREE.BoxGeometry(0.42, 1.15, 0.32), MAT.dark); hous.position.y = 3.65; g.add(hous);
    L.lamps = [0xff2a2a, 0xffb400, 0x1ed760].map((c, i) => {
      const mat = new THREE.MeshBasicMaterial({ color: 0x333333 }); mat.userData.on = c;
      const s = new THREE.Mesh(new THREE.CircleGeometry(0.15, 12), mat); s.position.set(0, 4.0 - i * 0.36, 0.17); g.add(s); return mat;
    });
    g.position.copy(V3(L.x, L.y, 0)); g.rotation.y = -L.a; scene.add(g);
    // second head on the far left corner, facing the driver
    const g2 = g.clone(); g2.position.copy(V3(L.far[0], L.far[1], 0)); scene.add(g2);
    L.lamps2 = []; g2.traverse((o) => { if (o.material && o.material.userData && o.material.userData.on) { o.material = o.material.clone(); L.lamps2.push(o.material); } });
  });
}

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
const KM = {};
function loadModels() {
  const names = new Set([...Object.values(window.CARS || {}).map((c) => c.model), ...(window.TRAFFIC_LOOKS || []).map((t) => t.model)].filter(Boolean));
  const L = new GLTFLoader();
  const one = (n) => new Promise((res) => L.load(`models/${n}.glb`, (g) => { try { KM[n] = prepModel(g.scene); } catch (e) { console.warn("model", n, e); } res(); }, undefined, () => res()));
  return Promise.race([Promise.all([...names].map(one)), new Promise((r) => setTimeout(r, 20000))]);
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
function carMesh(color, key = "sedan", look = null) {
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

// =====================================================================
// PLAYER
// =====================================================================
const P = { x: 0, y: 0, a: 0, v: 0, steer: 0, gear: 1, belt: false, ind: 0, indT: 0, beam: 0, haz: false, braking: false, idx: 0, s: 0, d: 0, dot: 1, loc: null };
let PM, DASH, WHEEL, BL = [], INDL = [], REV;
// the player's car (garage choice) — see cars.js
const CARKEY = window.CARS && window.CARS[SET.car] ? SET.car : "sedan", CAR = window.CARS[CARKEY];
const SEAT = new THREE.Vector3(-0.4, CAR.seat, 0.08);   // driver's eye in the car
function buildPlayer() {
  PM = carMesh(window.CAR_COLORS[SET.color ?? 0] ?? 0xf7f7f7, CARKEY);
  PM.rotation.order = "YXZ";   // heading, then pitch, then roll (for body lean)
  const ind = new THREE.MeshBasicMaterial({ color: 0x5a3a10 }), fz = -PM.userData.front + 0.15, bz = -PM.userData.back - 0.15, hx = PM.userData.hx || CAR.width / 2 - 0.04, iy = PM.userData.indY || 0.75;
  for (const [x, z, side] of [[-hx, fz, -1], [hx, fz, 1], [-hx, bz, -1], [hx, bz, 1]]) {
    const m = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.12, 0.12), ind.clone()); m.position.set(x, iy, z); m.userData.side = side; PM.add(m); INDL.push(m);
  }
  BL = [PM.userData.tail];
  REV = new THREE.MeshBasicMaterial({ color: 0x555555 });
  const rv = new THREE.Mesh(GEO.lamp, REV); rv.position.set(0, PM.userData.revY || CAR.wr + 0.3, -PM.userData.back + 0.06); PM.add(rv);
  // driver's-eye cockpit (Saudi cars are left-hand drive): dashboard, windscreen frame, doors, mirrors, big wheel.
  // Car-local coordinates: x right, y up, front = -z. The driver's eye is at SEAT.
  DASH = new THREE.Group();
  const cDash = lam(0x24282d), cTop = lam(0x1b1e22), cTrim = lam(0x3b4148), cDoor = lam(0x30353b);
  const box = (w, h, d, m, x, y, z, rx = 0, ry = 0, rz = 0) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); o.position.set(x, y, z); o.rotation.set(rx, ry, rz); DASH.add(o); return o; };
  const beam = (p, q, t, m) => {   // a bar from point p to point q (car-local)
    const A = new THREE.Vector3(...p), B = new THREE.Vector3(...q), L = A.distanceTo(B);
    const o = new THREE.Mesh(new THREE.BoxGeometry(t, L, t * 1.4), m); o.position.copy(A).add(B).multiplyScalar(0.5);
    o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), B.clone().sub(A).normalize()); DASH.add(o); return o;
  };
  box(1.74, 0.36, 0.6, cDash, 0, 0.72, -1.0);                   // dashboard body
  box(1.74, 0.045, 0.56, cTop, 0, 0.93, -1.03, 0.18);           // dashboard top, lower at the windscreen so a bit of bonnet shows
  box(0.62, 0.025, 0.2, cTop, -0.4, 1.1, -0.93, 0.22);           // visor over the instrument cluster (driver side)
  box(0.3, 0.36, 0.5, cDash, 0, 0.62, -0.62);                   // centre console
  // windscreen frame: thin A-pillars, header, and the roof lining above you
  beam([-0.86, 0.95, -1.22], [-0.71, 1.5, -0.45], 0.045, cTrim); beam([0.86, 0.95, -1.22], [0.71, 1.5, -0.45], 0.045, cTrim);
  box(1.44, 0.06, 0.1, cTrim, 0, 1.5, -0.45);
  box(1.6, 0.04, 1.1, cDoor, 0, 1.56, 0.1);
  box(1.66, 0.02, 1.5, cDash, 0, 0.93, -0.05);                  // cabin floor / seats area (hides the car body below you)
  // doors with window sill, and the door mirrors outside
  for (const sd of [-1, 1]) {
    box(0.06, 0.45, 1.45, cDoor, sd * 0.88, 0.72, -0.12);
    box(0.1, 0.04, 1.45, cTrim, sd * 0.86, 0.95, -0.12);
    box(0.06, 0.14, 0.22, cTop, sd * 1.04, 1.08, -0.98, 0, sd * 0.3);
    box(0.012, 0.11, 0.19, lam(0x9fb4c4), sd * 1.0, 1.08, -0.98, 0, sd * 0.3);
  }
  // steering wheel: rim, hub and three spokes, in a tilted holder so it turns about its own axis
  const holder = new THREE.Group(); holder.position.set(-0.4, 0.94, -0.6); holder.rotation.x = -0.45; DASH.add(holder);
  WHEEL = new THREE.Group(); holder.add(WHEEL);
  WHEEL.add(new THREE.Mesh(new THREE.TorusGeometry(0.19, 0.028, 8, 28), cTop));
  WHEEL.add(new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 0.05, 14).rotateX(Math.PI / 2), cTrim));
  for (const ang of [0, Math.PI, -Math.PI / 2]) { const sp = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.035, 0.03), cTop); sp.position.set(Math.cos(ang) * 0.1, Math.sin(ang) * 0.1, 0); sp.rotation.z = ang; WHEEL.add(sp); }   // left, right, down
  const column = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.045, 0.3, 8).rotateX(Math.PI / 2), cDash); column.position.set(0, 0, -0.16); holder.add(column);
  DASH.position.y = CAR.seat - 1.3;   // taller cars: the cockpit sits higher
  PM.add(DASH);
  scene.add(PM);
}

// =====================================================================
// AGENTS (scripted traffic, people, animals)
// =====================================================================
const AG = [];
function circlesOf(o) {
  if (o.kind === "ped") return [[o.x, o.y, 0.38]];
  const f = F(o.a), k = o.kind === "truck" ? 3.2 : o.kind === "camel" ? 0.7 : 1.05, r = o.kind === "truck" ? 1.25 : o.kind === "camel" ? 0.75 : 0.95;
  return [[o.x + f[0] * k, o.y + f[1] * k, r], [o.x - f[0] * k, o.y - f[1] * k, r]];
}
const CAR_COLS = [0x9aa4ad, 0x2b2f36, 0xb8322f, 0xe9e9e9, 0x3c6ea6, 0xc9b28d, 0x6b6f2a];
function makeAgents() {
  // ring cars (Jeddah: every roundabout of the map, not only those on the route)
  (FREE ? NET.rings : RT_.rings).forEach((G) => {
    for (let i = 0; i < G.cars; i++) {
      const m = carMesh(CAR_COLS[(i + G.id * 2) % CAR_COLS.length], ["sedan", "suv", "hatch", "pickup"][i % 4]); scene.add(m);
      AG.push({ kind: "car", role: "ring", G, th0: 0.4 + i * 0.8, th: 0, w: 0, mesh: m, x: 0, y: 0, a: 0,
        reset() { this.th = this.th0; this.w = 7 / RING.Rl; },
        update(dt) {
          const near = Math.hypot(P.x - G.cx, P.y - G.cy) < 230; this.mesh.visible = near; if (!near) return;
          // slow down if the player is in the ring just ahead
          let tw = 7.5 / RING.Rl;
          const pr = Math.hypot(P.x - G.cx, P.y - G.cy);
          if (pr < RING.Ro + 2 && !(pr > RING.Ro + 0.8 && Math.abs(P.v) < 0.3)) {   // a player waiting at the entry line doesn't hold up the circle
            const pth = Math.atan2((P.x - G.cx) * G.v[0] + (P.y - G.cy) * G.v[1], (P.x - G.cx) * G.u[0] + (P.y - G.cy) * G.u[1]);
            const ahead = wrapA(pth - this.th);
            if (ahead > 0 && ahead < 0.95) tw = ahead < 0.45 ? 0 : tw * 0.3;
          }
          // deadlock breaker: held up for 6 s by other cars -> carry on for 4 s (circulating traffic has priority anyway)
          this.ghost = Math.max(0, (this.ghost || 0) - dt);
          if (!this.ghost) for (const o of AG) if (o !== this && o.role === "ring" && o.G === G) { const ah = wrapA(o.th - this.th); if (ah > 0 && ah < 0.55) tw = Math.min(tw, 0.1); }
          if (!this.ghost) for (const o of TF.cars) if (o.active && o.mode === "node" && o.nx && o.nx.n === G) { const dx = o.x - G.cx, dy = o.y - G.cy; if (Math.hypot(dx, dy) > RING.Ro) continue; const th = Math.atan2(dx * G.v[0] + dy * G.v[1], dx * G.u[0] + dy * G.u[1]), ah = wrapA(th - this.th); if (ah > 0 && ah < 0.6) tw = Math.min(tw, 0.1); }
          this.heldT = tw <= 0.1 ? (this.heldT || 0) + dt : 0; if (this.heldT > 6) { this.heldT = 0; this.ghost = 4; }
          this.w += clamp(tw - this.w, -3 * dt, 1.2 * dt); this.th += this.w * dt;
          const p = G.loc(this.th, RING.Rl); this.x = p[0]; this.y = p[1];
          this.a = Math.atan2(-Math.sin(this.th) * G.u[0] + Math.cos(this.th) * G.v[0], -Math.sin(this.th) * G.u[1] + Math.cos(this.th) * G.v[1]);
          place(this.mesh, this.x, this.y, this.a);
        } });
    }
  });
  // cross traffic at junctions
  RT_.juncs.filter((J) => J.cross).forEach((J) => {
    for (let i = 0; i < 4; i++) {
      const m = carMesh(CAR_COLS[(i * 3 + J.id) % CAR_COLS.length], ["sedan", "hatch", "suv", "sedan"][i % 4]); scene.add(m);
      AG.push({ kind: "car", role: "cross", J, dir: i % 2 ? -1 : 1, mesh: m, p: -999, v: 10, x: 0, y: 0, a: 0, active: false,
        reset() { this.active = false; this.mesh.visible = false; this.p = -999; },
        update(dt) {
          if (!this.active) { this.mesh.visible = false; return; }
          const u = RT(J.a), f = F(J.a), lane = -this.dir * J.off;
          let tv = 10;
          const inBox = NP.node === J;
          if (inBox && this.p < -J.B - 1 && this.p > -J.B - 22) tv = 0;
          this.v += clamp(tv - this.v, -12 * dt, 4 * dt); this.p += this.v * dt;
          const along = this.p * this.dir;
          this.x = J.cx + u[0] * along + f[0] * lane; this.y = J.cy + u[1] * along + f[1] * lane;
          this.a = J.a + (this.dir > 0 ? Math.PI / 2 : -Math.PI / 2);
          this.mesh.visible = true; place(this.mesh, this.x, this.y, this.a);
          const intoRoute = (J.turn === "R" && this.dir > 0) || (J.turn === "L" && this.dir < 0);
          if (this.p > 90 || (intoRoute && this.p > J.B + 10)) { this.active = false; this.mesh.visible = false; }
        } });
    }
    J.spawnT = 2;
  });
  // events
  RT_.EV.forEach((e) => {
    if (e.k === "crossing") {
      const c = WORLD.crossings.find((q) => q.s === e.s), m = pedMesh(0xf4f4f4); scene.add(m);
      AG.push({ kind: "ped", role: "walker", c, mesh: m, lat: 0, st: "wait", x: 0, y: 0, a: 0,
        reset() { this.lat = c.hw + 1.8; this.st = "wait"; this.pos(); },
        pos() { const r = RT(c.a); this.x = c.x + r[0] * this.lat; this.y = c.y + r[1] * this.lat; place(this.mesh, this.x, this.y, c.a - Math.PI / 2); },
        onRoad() { return this.st === "walk" && Math.abs(this.lat) < c.hw + 0.6; },
        update(dt) {
          const ahead = c.s - P.s;
          if (this.st === "wait" && ahead < 48 && ahead > 10) this.st = "walk";
          if (this.st === "walk") { this.lat -= 1.35 * dt; if (this.lat < -c.hw - 1.8) this.st = "done"; }
          this.pos();
        } });
    }
    if (e.k === "kids") {
      for (let i = 0; i < 3; i++) { const q = pointAt(e.s + i * 9, sampleAt(e.s).dmax + 1.2 + (i % 2) * 0.6), m = pedMesh([0x2c62b8, 0xf4f4f4, 0x111111][i]); m.scale.setScalar(0.72); place(m, q.x, q.y, q.a + 2); scene.add(m); }
      const q = pointAt(e.s + 18, sampleAt(e.s).dmax + 1.4), m = pedMesh(0x111111); place(m, q.x, q.y, q.a + 1.5); scene.add(m);
    }
    if (e.k === "camel") {
      const m = camelMesh(); scene.add(m);
      AG.push({ kind: "camel", role: "camel", e, mesh: m, lat: 0, st: "wait", x: 0, y: 0, a: 0,
        reset() { this.st = "wait"; this.lat = sampleAt(e.s).dmin - 9; this.pos(); },
        pos() { const q = pointAt(e.s, this.lat); this.x = q.x; this.y = q.y; this.a = q.a + Math.PI / 2; place(this.mesh, this.x, this.y, this.a); },
        update(dt) {
          const ahead = e.s - P.s;
          if (this.st === "wait" && ahead < 120 && ahead > 20) this.st = "walk";
          if (this.st === "walk") { this.lat += 1.5 * dt; if (this.lat > sampleAt(e.s).dmax + 9) this.st = "done"; }
          this.pos();
        },
        onRoad() { const p = sampleAt(e.s); return this.st === "walk" && this.lat > p.dmin - p.hw + p.off - 1.5 && this.lat < p.dmax + 1.5; } });
    }
    if (e.k === "truck") {
      const m = truckMesh(); scene.add(m); const z = RT_.zones.find((q) => q.z === "noovertake" && q.s0 <= e.s + 1 && q.s1 > e.s);
      AG.push({ kind: "truck", role: "truck", e, mesh: m, ts: 0, v: 0, st: "wait", x: 0, y: 0, a: 0, zEnd: z ? z.s1 : e.s + 250,
        reset() { this.st = "wait"; this.mesh.visible = false; },
        update(dt) {
          if (this.st === "wait") { this.mesh.visible = false; if (P.s > e.s - 80 && P.s < e.s) { this.st = "go"; this.ts = e.s + 30; this.v = e.v / 3.6; } else return; }
          if (this.st === "go") {
            const tv = this.ts > this.zEnd ? 26 : e.v / 3.6; this.v += clamp(tv - this.v, -3 * dt, 1.5 * dt); this.ts += this.v * dt;
            if (this.ts > this.zEnd + 400 || this.ts > RT_.total - 20) { this.st = "gone"; this.mesh.visible = false; return; }
            const q = pointAt(this.ts, 0); this.x = q.x; this.y = q.y; this.a = q.a; this.mesh.visible = true; place(this.mesh, q.x, q.y, q.a);
          }
        } });
    }
  });
  // oncoming traffic pool
  for (let i = 0; i < 4; i++) {
    const m = carMesh(CAR_COLS[(i * 2 + 1) % CAR_COLS.length], ["suv", "sedan", "pickup", "hatch"][i % 4]); scene.add(m); m.visible = false;
    AG.push({ kind: "car", role: "oncoming", mesh: m, ts: 0, v: 0, active: false, x: 0, y: 0, a: 0,
      reset() { this.active = false; this.mesh.visible = false; },
      update(dt) {
        if (!this.active) return;
        this.ts -= this.v * dt;
        const p = sampleAt(this.ts);
        if (this.ts < P.s - 40 || p.kind !== "road") { this.active = false; this.mesh.visible = false; return; }
        const dOpp = -2 * p.off;
        const q = pointAt(this.ts, dOpp); this.x = q.x; this.y = q.y; this.a = q.a + Math.PI; place(this.mesh, q.x, q.y, this.a); this.mesh.visible = true;
      } });
  }
  // Jeddah: people at the zebra crossings (they wait for a safe gap, then cross; you must stop for them)
  if (FREE) NET.edges.forEach((e) => (e.crossings || []).forEach((c, ci) => {
    const p = ePos(e, c.s, 1, 0); Object.assign(c, { x: p.x, y: p.y, h: p.h, hw: e.pts[0].hw });
    const m = pedMesh([0xf4f4f4, 0x111111, 0x2c62b8, 0x7a5230][(e.id + ci) % 4]); scene.add(m);
    const w = { kind: "ped", role: "nwalk", c, mesh: m, lat: 0, st: "wait", t: 0, side: 1, x: 0, y: 0, a: 0,
      reset() { this.st = "wait"; this.t = 3 + rnd() * 15; this.side = rnd() < 0.5 ? 1 : -1; this.lat = this.side * (c.hw + 1.8); this.pos(); },
      pos() { const r = RT(c.h); this.x = c.x + r[0] * this.lat; this.y = c.y + r[1] * this.lat; place(this.mesh, this.x, this.y, c.h + (this.side > 0 ? -Math.PI / 2 : Math.PI / 2)); },
      onRoad() { return this.st === "walk" && Math.abs(this.lat) < c.hw + 0.6; },
      update(dt) {
        const near = Math.abs(P.x - c.x) < 260 && Math.abs(P.y - c.y) < 260; this.mesh.visible = near; if (!near) return;
        if (this.st === "wait") { this.t -= dt; if (this.t <= 0 && crossingClear(c)) this.st = "walk"; }
        else { this.lat -= this.side * 1.3 * dt; if (this.side * this.lat < -(c.hw + 1.8)) { this.st = "wait"; this.side = -this.side; this.t = 8 + rnd() * 22; } }
        this.pos();
      } };
    c.walker = w; AG.push(w);
  }));
  AG.forEach((o) => o.reset());
  tfInit();
}
// =====================================================================
// NETWORK TRAFFIC (stage 4, Jeddah maps): cars drive the whole road network — they pick turns, keep their
// distance, obey lights and STOP signs, give way at give-way lines and roundabouts, and let the player go first
// when the player has priority. A pool of cars is kept around the player (spawn 120–380 m away, removed > 480 m).
// =====================================================================
const TF = { on: false, max: TOUCH ? 17 : 26, spawnT: 0, cars: [] };
const lanesOf = lanesOfPt;
function ePos(e, s, dir, off) {   // point on an edge: s along it, 'off' metres right of the centre in the driving direction
  const n = e.pts.length - 1, f = clamp((s / (e.len || 1)) * n, 0, n), i = Math.min(n - 1, Math.floor(f)), t = f - i;
  const A = e.pts[i], B = e.pts[i + 1], h = A.a + (dir > 0 ? 0 : Math.PI), r = RT(h);
  return { x: A.x + (B.x - A.x) * t + r[0] * off, y: A.y + (B.y - A.y) * t + r[1] * off, h, p: t < 0.5 ? A : B };
}
const polyLen = (pts) => { const c = [0]; for (let i = 1; i < pts.length; i++) c.push(c[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])); return c; };
function polyAt(pl, u) {
  const c = pl.cum, P = pl.pts; let i = 0; while (i < c.length - 2 && c[i + 1] < u) i++;
  const t = c[i + 1] > c[i] ? clamp((u - c[i]) / (c[i + 1] - c[i]), 0, 1) : 0;
  return { x: P[i][0] + (P[i + 1][0] - P[i][0]) * t, y: P[i][1] + (P[i + 1][1] - P[i][1]) * t, h: Math.atan2(P[i + 1][0] - P[i][0], P[i + 1][1] - P[i][1]) };
}
const turnOf = (n, from, to) => { const t = wrapA(edgeEnd(to, n).hIn + Math.PI - edgeEnd(from, n).hIn); return Math.abs(t) > 2.6 ? "U" : t > 0.6 ? "R" : t < -0.6 ? "L" : "S"; };
// plan what a car does at the node it is driving to: exit road, lane, and the path through the node
function tfPlan(c) {
  const n = c.dir > 0 ? c.e.n1 : c.e.n0;
  if (n.kind !== "junction" && n.kind !== "ring") return null;
  const opts = n.edges.filter((o) => (o !== c.e || (n.kind === "ring" && n.edges.length === 1)) && !(o.oneway && o.oneway !== edgeEnd(o, n).away) && !n.bans.some((b) => b.from === c.e && b.to === o));
  if (!opts.length) return null;
  const w = opts.map((o) => (n.kind === "ring" ? 1 : { S: 3, R: 2, L: 1.4 }[turnOf(n, c.e, o)] || 0.5));
  let r = rnd() * w.reduce((a, b) => a + b, 0), to = opts[0];
  for (let i = 0; i < opts.length; i++) { r -= w[i]; if (r <= 0) { to = opts[i]; break; } }
  const tk = turnOf(n, c.e, to), pOut = edgeEnd(to, n).p, lo = lanesOf(pOut);
  let kOut = n.kind === "ring" || tk === "R" ? 0 : tk === "L" ? lo - 1 : Math.min(c.k, lo - 1);
  if (lo >= 2 && (to.works || []).some((w) => w.dir === edgeEnd(to, n).away)) kOut = Math.max(kOut, 1);   // right lane closed by road works
  const offIn = edgeEnd(c.e, n).p.off - LANE * c.k, offOut = pOut.off - LANE * kOut;
  const pts = n.kind === "ring" ? ringPath(n, c.e, to, offIn, offOut) : junctionPath(n, c.e, to, offIn, offOut);
  return { n, to, k: kOut, turn: tk, pts, cum: polyLen(pts), away: edgeEnd(to, n).away };
}
// every vehicle the traffic has to respect: network cars, roundabout circulators, the player
function tfVehicles() {
  const L = [];
  TF.cars.forEach((c) => { if (c.active) L.push(c); });
  AG.forEach((o) => { if (o.role === "ring" && o.mesh.visible) L.push(o); });
  if (state === "play") L.push({ isPlayer: true, x: P.x, y: P.y, a: P.a, v: Math.abs(P.v) });
  return L;
}
// gap to the nearest vehicle in front (in a narrow cone ahead), or 99
function tfGap(me, V, x, y, h) {
  const f = F(h), r = RT(h); let g = 99, lv = 0, lead = null;
  for (const o of V) {
    if (o === me) continue;
    const dx = o.x - x, dy = o.y - y; if (Math.abs(dx) > 45 || Math.abs(dy) > 45) continue;
    if (o.a !== undefined && Math.cos(o.a - h) < -0.3 && (o.v || 0) < 1) continue;   // a car facing us and waiting (its own lane, e.g. at a STOP line) is not in our way
    const al = dx * f[0] + dy * f[1], lat = dx * r[0] + dy * r[1];
    if (al > 0.5 && al < 45 && Math.abs(lat) < 1.9 && al - 4.6 < g) { g = al - 4.6; lv = o.v || 0; lead = o; }
  }
  return { g, lv, lead };
}
// is there a vehicle with priority over someone entering node n from road e? (cautious: used by traffic and autopilot)
function tfPrioConflict(n, e, me, V) {
  for (const o of V) {
    if (o === me) continue;
    if (n.kind === "ring") {   // anything on the ring coming towards our entry point
      const dx = o.x - n.cx, dy = o.y - n.cy; if (Math.hypot(dx, dy) > n.Ro + 0.5) continue;
      const fe = F(edgeEnd(e, n).hIn + Math.PI), thE = Math.atan2(fe[1], fe[0]), th = Math.atan2(dy, dx), dl = wrapA(thE - th);
      if (dl > -0.35 && dl < 1.3) return o;
      continue;
    }
    const inBox = o.isPlayer ? NP.node === n : o.mode === "node" && o.nx && o.nx.n === n;
    if (inBox) { if ((o.v || 0) > 1) return o; continue; }
    let oe, dn;
    if (o.isPlayer) { const ap = approachOf(); if (!ap || ap.n !== n) continue; oe = ap.e; dn = ap.dn; }
    else { if (o.mode !== "edge" || (o.dir > 0 ? o.e.n1 : o.e.n0) !== n) continue; oe = o.e; dn = o.dir > 0 ? o.e.len - o.s : o.s; }
    if (oe === e) continue;
    const ctl = n.ctl[oe.id] || "prio";
    if (ctl !== "prio" && !(ctl === "light" && cycleSt(n, oe) === "green")) continue;   // they must give way / stop too
    if ((o.v || 0) > 2 && dn < Math.max(32, (o.v || 0) * 5.5) && dn / (o.v || 1) < 5.5) return o;   // ~5 s: time to get across
  }
  return null;
}
// someone from another road is still crossing the junction box (late amber, slow turn): don't drive into it
function boxBusy(n, e, me, V) {
  for (const o of V) {
    if (o === me) continue;
    const inBox = o.isPlayer ? NP.node === n && NP.from !== e : o.mode === "node" && o.nx && o.nx.n === n && o.e !== e;
    if (inBox && (o.v || 0) > 0.5) return o;
  }
  return null;
}
// turning left across oncoming traffic (also on green): wait for vehicles coming straight from the opposite road
function tfOncoming(n, e, me, V) {
  for (const o of V) {
    if (o === me) continue;
    let oe, dn;
    if (o.isPlayer) { const ap = approachOf(); if (!ap || ap.n !== n) continue; oe = ap.e; dn = ap.dn; }
    else if (o.mode === "node" && o.nx && o.nx.n === n) { if (o.e !== e && turnOf(n, e, o.e) === "S" && (o.v || 0) > 1) return o; continue; }
    else { if (o.mode !== "edge" || (o.dir > 0 ? o.e.n1 : o.e.n0) !== n) continue; oe = o.e; dn = o.dir > 0 ? o.e.len - o.s : o.s; }
    if (oe === e || turnOf(n, e, oe) !== "S") continue;
    if ((o.v || 0) > 2 && dn < 35 && dn / (o.v || 1) < 4) return o;
  }
  return null;
}
// a pedestrian only steps out when no vehicle is too close to stop in time
function crossingClear(c) {
  const close = (e, s, dir, v) => { if (e !== c.e) return false; const d = (c.s - s) * dir; return d > -2 && d < 4 + (v * v) / 6 + v * 0.8; };
  if (NP.e && !NP.node && close(NP.e, NP.s, NP.dir, Math.abs(P.v))) return false;
  return !TF.cars.some((o) => o.active && o.mode === "edge" && close(o.e, o.s, o.dir, o.v));
}
function tfMakeCar(i) {
  const LK = window.TRAFFIC_LOOKS || [], look = i % 4 === 3 && LK.length ? LK[(i >> 2) % LK.length] : null;
  const m = carMesh(CAR_COLS[(i * 5 + 3) % CAR_COLS.length], look ? look.key : ["sedan", "sedan", "hatch", "suv", "sedan", "pickup", "suv", "hatch"][i % 8], look); m.visible = false; scene.add(m);
  const ind = [];   // turn signals: front + back, left (-1) and right (+1)
  const U = m.userData, hx = U.hx || U.C.width / 2 - 0.04;
  for (const [x, z, side] of [[-hx, -U.front + 0.15, -1], [hx, -U.front + 0.15, 1], [-hx, -U.back - 0.15, -1], [hx, -U.back - 0.15, 1]]) { const b = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.12, 0.12), new THREE.MeshBasicMaterial({ color: 0x5a3a10 })); b.position.set(x, U.indY || U.C.wr + 0.42, z); b.userData.side = side; m.add(b); ind.push(b); }
  const c = { kind: "car", role: "net", mesh: m, active: false, x: 0, y: 0, a: 0, v: 0, e: null, dir: 1, s: 0, k: 0, mode: "edge", u: 0, nx: null, stopT: 0, stopped: false, v0: 0.85,
    reset() { this.active = false; this.mesh.visible = false; },
    update(dt) {
      if (!this.active) return;
      // gridlock breaker: a car stuck inside a junction box for 20 s quietly leaves (the pool respawns it elsewhere)
      this.boxT = this.mode === "node" && this.v < 0.3 ? (this.boxT || 0) + dt : 0;
      if (this.boxT > 20) { this.boxT = 0; this.reset(); return; }
      const V = TF.V;
      let pos, lim, dStop = 99;
      if (this.mode === "edge") {
        const e = this.e, dn = this.dir > 0 ? e.len - this.s : this.s, n = this.dir > 0 ? e.n1 : e.n0;
        pos = ePos(e, this.s, this.dir, edgeEnd(e, n).p.off - LANE * this.k);
        lim = e.lim[pos.p.i] / 3.6;
        if (!this.nx && dn < 70) { this.nx = tfPlan(this); if (!this.nx) { if (dn < 4) { this.reset(); return; } dStop = dn; } }
        for (const c of e.crossings || []) { const d = (c.s - this.s) * this.dir; if (d > 0 && d < 35 && c.walker && c.walker.onRoad()) dStop = Math.min(dStop, d - 2.5); }
        for (const b of e.bumps || []) { const d = (b.s - this.s) * this.dir; if (d > -1 && d < 30) lim = Math.min(lim, (18 + d * 0.8) / 3.6); }
        if (this.nx) {
          if (this.nx.turn !== "S") lim = Math.min(lim, 25 / 3.6 + dn * 0.25);
          const ctl = n.kind === "ring" ? "ring" : n.ctl[e.id] || "prio";
          let hold = false;
          if (ctl === "light") { const st = cycleSt(n, e); hold = st === "red" || (st === "amber" && dn > (this.v * this.v) / 8 + 2); if (!hold && this.nx.turn === "L" && dn < 6 && tfOncoming(n, e, this, V)) hold = true; if (!hold && dn < 8 && boxBusy(n, e, this, V)) hold = true; }
          else if (ctl === "prio" && this.nx.turn === "L" && dn < 6 && tfOncoming(n, e, this, V)) hold = true;
          else if (ctl === "stop") {
            if (!this.stopped) { hold = true; if (dn < 4.5 && this.v < 0.3) { this.stopT += dt; if (this.stopT > 1) this.stopped = true; } }
            else if (dn < 6 && tfPrioConflict(n, e, this, V)) hold = true;
          } else if ((ctl === "none" || ctl === "ring") && dn < 16 && tfPrioConflict(n, e, this, V)) hold = true;
          if (hold) dStop = dn + 0.2;   // the follow model keeps ~2 m, so the car stops ~2 m before the box
        }
      } else {
        pos = polyAt(this.nx, this.u);
        lim = this.nx.turn === "S" ? 50 / 3.6 : 25 / 3.6;
      }
      // follow: keep distance to the vehicle ahead and to a stop line
      const { g, lv, lead } = tfGap(this, V, pos.x, pos.y, pos.h);
      // you are in its way although it could go (e.g. you wait at a green light): it honks
      this.blockT = lead && lead.isPlayer && g < 9 && dStop > 60 && this.v < 0.5 && Math.abs(P.v) < 0.5 ? (this.blockT || 0) + dt : 0;
      if (this.blockT > 3) { this.blockT = -6; honkAt(this.x, this.y); }
      // turn signals: ~40 m before a turn and through the junction
      const sig = this.nx && (this.mode === "node" || (this.dir > 0 ? this.e.len - this.s : this.s) < 40) ? (this.nx.turn === "R" ? 1 : this.nx.turn === "L" ? -1 : 0) : 0;
      const blink = sig && Math.floor(performance.now() / 380) % 2 === 0;
      if (this.sigShown !== (blink ? sig : 0)) { this.sigShown = blink ? sig : 0; ind.forEach((b) => b.material.color.setHex(b.userData.side === this.sigShown ? 0xffa000 : 0x5a3a10)); }
      const gap = Math.min(g, dStop), v0 = lim * this.v0;
      const sStar = 2 + this.v * 1.1 + (this.v * (this.v - (gap === g ? lv : 0))) / 6;
      let acc = 2.2 * (1 - Math.pow(this.v / Math.max(v0, 0.1), 4) - Math.pow(Math.max(sStar, 0) / Math.max(gap, 0.1), 2));
      acc = clamp(acc, -8, 2.2); if (gap < 0.3) this.v = Math.min(this.v, 0.2);
      this.v = Math.max(0, this.v + acc * dt);
      const step = this.v * dt;
      if (this.mode === "edge") {
        const e = this.e, dn = this.dir > 0 ? e.len - this.s : this.s;
        if (step >= dn && this.nx) { this.mode = "node"; this.u = step - dn; this.stopped = false; this.stopT = 0; }
        else this.s = clamp(this.s + this.dir * step, 0, e.len);
      } else {
        this.u += step;
        if (this.u >= this.nx.cum[this.nx.cum.length - 1]) {
          const nx = this.nx; this.e = nx.to; this.dir = nx.away; this.k = nx.k; this.s = nx.away > 0 ? 0.5 : nx.to.len - 0.5; this.mode = "edge"; this.nx = null;
        }
      }
      const q = this.mode === "edge" ? pos : polyAt(this.nx, this.u);
      this.x = q.x; this.y = q.y; this.a = q.h; place(this.mesh, q.x, q.y, q.h);
      if (Math.hypot(P.x - this.x, P.y - this.y) > 480) this.reset();
    } };
  return c;
}
function tfSpawn(near) {
  const c = TF.cars.find((q) => !q.active); if (!c) return;
  for (let tries = 0; tries < 12; tries++) {
    const e = NET.edges[(rnd() * NET.edges.length) | 0]; if (e.len < 30) continue;
    const s = 8 + rnd() * (e.len - 16);
    let dir = rnd() < 0.5 ? 1 : -1; if (e.oneway) dir = e.oneway;
    const n = dir > 0 ? e.n1 : e.n0, lanes = lanesOf(e.pts[0]), k = lanes >= 2 && (e.works || []).some((w) => w.dir === dir) ? 1 : (rnd() * lanes) | 0, p = ePos(e, s, dir, edgeEnd(e, n).p.off - LANE * k);
    const d = Math.hypot(p.x - P.x, p.y - P.y);
    if (d < (near ? 40 : 120) || d > 380) continue;
    if (TF.cars.some((o) => o.active && Math.hypot(o.x - p.x, o.y - p.y) < 14) || Math.hypot(p.x - P.x, p.y - P.y) < 30) continue;
    Object.assign(c, { active: true, e, s, dir, k, mode: "edge", u: 0, nx: null, stopped: false, stopT: 0, v: e.lim[p.p.i] / 3.6 * 0.6, v0: 0.78 + rnd() * 0.17, x: p.x, y: p.y, a: p.h });
    c.mesh.visible = true; place(c.mesh, p.x, p.y, p.h);
    return;
  }
}
// test hook: put a traffic car on road e at s metres, driving direction dir, lane k (0 = right lane)
function tfPut(eid, s, dir, k = 0) {
  const c = TF.cars.find((q) => !q.active) || TF.cars[TF.cars.length - 1], e = NET.edges[eid];
  const n = dir > 0 ? e.n1 : e.n0, p = ePos(e, s, dir, edgeEnd(e, n).p.off - LANE * k);
  Object.assign(c, { active: true, e, s, dir, k, mode: "edge", u: 0, nx: null, stopped: false, stopT: 0, v: 8, v0: 0.85, x: p.x, y: p.y, a: p.h });
  c.mesh.visible = true; place(c.mesh, p.x, p.y, p.h); return c;
}
function tfInit() {
  TF.on = FREE; if (!TF.on) return;
  for (let i = 0; i < TF.max; i++) { const c = tfMakeCar(i); TF.cars.push(c); AG.push(c); }
}
function tfReset() { if (!TF.on) return; TF.cars.forEach((c) => c.reset()); for (let i = 0; i < TF.max; i++) tfSpawn(true); }
function tfUpdate(dt) {
  if (!TF.on) return;
  TF.V = tfVehicles();
  TF.spawnT -= dt;
  if (TF.spawnT <= 0) { TF.spawnT = 0.6; if (TF.cars.filter((c) => c.active).length < TF.max) tfSpawn(false); }
}

let oncT = 3;
function updateAgents(dt) {
  tfUpdate(dt);
  // spawn cross traffic
  RT_.juncs.filter((J) => J.cross).forEach((J) => {
    const near = P.s > J.s0 - 170 && P.s < J.s1 + 10;
    if (!near) return;
    let allow = true;
    if (J.control === "light") allow = J.light && J.light.st === "red" && J.light.t > 1;
    J.spawnT -= dt;
    if (J.spawnT <= 0 && allow) {
      const c = AG.find((o) => o.role === "cross" && o.J === J && !o.active);
      if (c) { c.active = true; c.p = -75; c.v = 10; c.dir = rnd() < 0.5 ? 1 : -1; }
      J.spawnT = J.control === "light" ? 2.6 : 4.5 + rnd() * 4;
    }
  });
  // spawn oncoming
  oncT -= dt;
  if (oncT <= 0) {
    oncT = 6 + rnd() * 7;
    const s = P.s + 200, p = sampleAt(s);
    let ok = s < RT_.total - 50 && p.kind === "road";
    for (let k = P.s; ok && k < s; k += 10) if (sampleAt(k).kind !== "road") ok = false;
    const c = ok && AG.find((o) => o.role === "oncoming" && !o.active);
    if (c) { c.active = true; c.ts = s; c.v = Math.max(8, (p.limit - 8) / 3.6); }
  }
  AG.forEach((o) => o.update(dt));
}

// =====================================================================
// LIGHTS (traffic signals)
// =====================================================================
// free drive: every light junction runs a fixed cycle; north-south and east-west roads take turns
// 34 s cycle: green 12, amber 3, then 2 s all-red before the other road gets green
function cyclePhase(n, e) { const ns = Math.abs(Math.sin(edgeEnd(e, n).hIn)) < 0.7; return (RUN.t + n.nid * 7 + (ns ? 0 : 17)) % 34; }
function cycleSt(n, e) { const t = cyclePhase(n, e); return t < 12 ? "green" : t < 15 ? "amber" : "red"; }
// seconds since the light turned amber (for judging whether you could have stopped)
function amberAge(n, e) { return n.cycle ? cyclePhase(n, e) - 12 : n.light && n.light.st === "amber" ? n.light.t : 0; }
function updateLights(dt) {
  WORLD.lights.forEach((L) => {
    const J = L.J;
    if (J.cycle) { const on = { green: 2, amber: 1, red: 0 }[cycleSt(J, L.e)]; [L.lamps, L.lamps2].forEach((arr) => arr && arr.forEach((m, i) => m.color.setHex(i === on ? m.userData.on : 0x333333))); return; }
    if (!J.light) J.light = { st: "green", t: 0, armed: false };
    const S = J.light;
    if (!S.armed && P.s > J.s0 - 110 && P.s < J.s0 - 20) { S.armed = true; S.t = 0; }
    if (S.armed) {
      S.t += dt;
      if (S.st === "green" && S.t > 1.5) { S.st = "amber"; S.t = 0; }
      else if (S.st === "amber" && S.t > 3) { S.st = "red"; S.t = 0; }
      else if (S.st === "red" && S.t > 10) { S.st = "green"; S.t = 0; S.armed = "done"; }
    }
    const on = { green: 2, amber: 1, red: 0 }[S.st];
    [L.lamps, L.lamps2].forEach((arr) => arr && arr.forEach((m, i) => m.color.setHex(i === on ? m.userData.on : 0x333333)));
  });
}

// =====================================================================
// RULES ENGINE  — fines (SAR) and mistakes (no fine)
// =====================================================================
const RUN = { spd: {}, fines: [], mistakes: [], done: new Set(), doneT: {}, t: 0, over: false, cp: 0, god: false, finished: false };
const T = { over: 0, shoulder: 0, cross: 0, left: 0, wrong: 0, nostop: 0, min: 0, accident: 0 };
const pieceName = (s) => { if (FREE) return (NP.node && NP.node.name) || (NP.p && NP.p.name) || ""; const p = sampleAt(s); return LV.pieces[p.pi]?.name || ""; };
// each fine counts once per place; in free drive the same place can fine you again after 45 s
const seen = (once) => RUN.done.has(once) && !(FREE && RUN.t - (RUN.doneT[once] ?? 0) > 45);
function fine(key, extra = {}) {
  const once = extra.once || key;
  if (seen(once) || RUN.over) return;
  RUN.done.add(once); RUN.doneT[once] = RUN.t;
  const fz = FINES[key]; if (!fz) return;
  const rec = { key, en: extra.en || fz.en, ar: fz.ar, min: extra.min ?? fz.min, max: extra.max ?? fz.max, sign: extra.sign || fz.sign, where: pieceName(P.s) };
  if (RUN.god) return;
  RUN.fines.push(rec); HUD.fine(rec); vibrate([90, 50, 160]);
}
function mistake(key, extra = {}) {
  const once = extra.once || key;
  if (seen(once) || RUN.over) return;
  RUN.done.add(once); RUN.doneT[once] = RUN.t;
  const m = MIST[key]; if (!m || RUN.god) return;
  RUN.mistakes.push({ key, en: m.en, where: pieceName(P.s) }); HUD.mistake(m); vibrate(60);
}
function accident(what) {
  if (RUN.over || T.accident > 0) return;
  T.accident = 1.6;
  RUN.mistakes.push({ key: "accident", en: "Accident — " + what, where: pieceName(P.s) });
  HUD.mistake({ en: "Accident!", tip: what + (FREE ? ". Your car is put back on the road." : ". Back to the last checkpoint.") }, true);
  vibrate([200, 80, 200]); shake = 0.6; playOnce("impact", 0.6); P.v = 0;
}
function speedTier(lim, over) {
  const tab = lim >= 140 ? window.SPEED_TABLE.B : window.SPEED_TABLE.A;
  let t = null; tab.forEach((r) => { if (over >= r.over) t = r; });
  return t;
}
// ---------------------------------------------------------------------
// Where the car is on the ROAD NETWORK (any road, either direction) — the road rules use only this.
// NP.e/i/s = road + point, NP.dl = metres right of the road centre in YOUR direction of travel,
// NP.node = junction/roundabout you are inside, NP.from = road you came in on.
// ---------------------------------------------------------------------
const NP = { sigT: { 1: -99, "-1": -99 }, li: null, lanes: 1, e: null, i: 0, s: 0, d: 0, dl: 0, dir: 1, dist: 0, p: null, node: null, from: null, pend: null, ap: null, lim: 50, lz: "z0", zone: 0, flip: false, cancel: 0, ringT: 0, ringSig: -1e9, r: 99 };
const touches = (e, n) => e && (e.n0 === n || e.n1 === n);
function netReset() {
  Object.assign(NP, { e: null, node: null, from: null, pend: null, ap: null, flip: false, cancel: 0, r: 99, li: null, liE: null, side: 0, sideE: null, settleT: -99, sigT: { 1: -99, "-1": -99 } });
  netTrack();
}
function netTrack() {
  const prev = NP.node, n = nodeAt(NET, P.x, P.y);
  NP.node = n; NP.flip = false;
  if (!n) {
    const L = nearestEdge(NET, P.x, P.y);
    if (L) {
      const c = Math.cos(P.a - L.p.a);
      let dir = NP.e === L.e ? NP.dir : c >= 0 ? 1 : -1;
      if (c > 0.3) dir = 1; else if (c < -0.3) dir = -1;          // hysteresis: no flicker when sideways
      NP.flip = NP.e === L.e && dir !== NP.dir;
      Object.assign(NP, { e: L.e, i: L.i, s: L.s, d: L.d, dist: L.dist, p: L.p, dir, dl: L.d * dir, lim: L.e.lim[L.p.i], lz: L.e.lz[L.p.i], zone: L.e.zone[L.p.i] });
    } else { NP.dist = 1e9; }
  }
  return prev;
}
// distance to the junction/roundabout you are driving towards on this road (null if driving away from it)
function approachOf() {
  if (!NP.e || NP.node) return null;
  const e = NP.e, n = NP.dir > 0 ? e.n1 : e.n0;
  if (n.kind !== "junction" && n.kind !== "ring") return null;
  return { n, e, dn: NP.dir > 0 ? e.len - NP.s : NP.s };
}
// rounded junction corners: how far the car's centre is up on the corner pavement (inside the kerb circle), 0 if not
function cornerDepth(x, y) {
  let d = 0, W = 3.5;
  for (const c of WORLD.corners) { if (!c.c || Math.abs(c.c[0] - x) > 25 || Math.abs(c.c[1] - y) > 25) continue; const k = c.R - Math.hypot(x - c.c[0], y - c.c[1]); if (k > d) { d = k; W = c.W; } }
  return { d, W };
}
function cornerKerb(dt) {
  const { d, W } = cornerDepth(P.x, P.y);
  T.shoulder = d > 0.55 ? T.shoulder + dt : 0;
  if (T.shoulder > 0.7) fine("shoulder", { once: "shc" + Math.round(P.x / 20) + "_" + Math.round(P.y / 20) });
  if (d > W + 1.2) accident("You hit the kerb and a wall");
}
function lineCheck(n, e) {   // crossing the stop line of this approach
  const ctl = n.ctl[e.id];
  if (ctl === "stop" && (n.minV ?? 99) > 1.5) fine("stop", { once: "stop" + n.nid });
  const st = ctl === "light" ? (n.cycle ? cycleSt(n, e) : n.light && n.light.st) : null;
  if (st === "red") fine("redlight", { once: "rl" + n.nid });
  else if (st === "amber") {
    // only a mistake if you could have stopped when it turned amber (reaction 0.8 s + braking at 5 m/s²)
    const v = Math.abs(P.v), dWhenAmber = 1.2 + v * amberAge(n, e), need = v * 0.8 + (v * v) / 10;
    if (dWhenAmber > need) mistake("amber", { once: "am" + n.nid });
  }
}
function onEnterNode(n) {
  NP.side = 0; NP.sideE = null;   // coming back on the same road after a turnaround is not crossing its median
  NP.liIn = NP.li; NP.lanesIn = NP.lanes;
  if (NP.pend !== n) NP.from = touches(NP.e, n) ? NP.e : null;
  NP.pend = null;
  if (NP.ap && NP.ap.n === n && !NP.ap.line) { NP.ap.line = true; lineCheck(n, NP.ap.e); }
  if (n.kind === "junction" && n.cross && NP.from && n.ctl[NP.from.id] !== "light") {
    // which way are you going? the route's turn at mission junctions, otherwise your indicator
    const turn = n.turn && NP.from === n.inE ? n.turn : P.ind === 1 ? "R" : P.ind === -1 ? "L" : "S";
    const o = giveWayConflict(n, turn);
    if (o) fine("giveway", { once: "gw" + n.nid, en: `Did not give way to the car from the ${o.dir > 0 ? "left" : "right"}` });
  }
  if (TF.on && n.kind === "junction" && NP.from && ["stop", "none"].includes(n.ctl[NP.from.id])) {
    const W = RT_.juncs.find((q) => q.n === n && q.inE === NP.from);
    const turn = W ? W.turn : P.ind === 1 ? "R" : P.ind === -1 ? "L" : "S";
    const to = n.edges.find((o) => o !== NP.from && turnOf(n, NP.from, o) === turn && !(o.oneway && o.oneway !== edgeEnd(o, n).away));
    if (to) {
      const mine = junctionPath(n, NP.from, to);
      const meet = (pts) => pts.some((a) => mine.some((b) => Math.abs(a[0] - b[0]) < 2.2 && Math.abs(a[1] - b[1]) < 2.2));
      const o = TF.cars.find((c) => {
        if (!c.active || !c.nx || c.nx.n !== n) return false;
        if (c.mode === "node") { if (c.v < 1) return false; }
        else { const ctl = n.ctl[c.e.id] || "prio", dn = c.dir > 0 ? c.e.len - c.s : c.s; if (!(ctl === "prio" || (ctl === "light" && cycleSt(n, c.e) === "green")) || c.v < 2 || dn > 22 || dn / c.v > 2) return false; }
        return meet(c.nx.pts);
      });
      if (o) fine("giveway", { once: "gw" + n.nid, en: "Did not give way to a car with priority" });
    }
  }
  if (n.kind === "ring") { NP.ringT = 0; NP.ringSig = -1e9; }
}
// A cross car you must give way to: one that has not yet reached the spot where your path meets its lane,
// is less than ~2 s away from it and is really coming (moving, or already in the box).
// Cars from the RIGHT drive in the far lane, so they do not meet you when you turn right.
// dir +1 = from your left (near lane), -1 = from your right (far lane); o.p = metres along its way, 0 = junction centre.
function giveWayConflict(J, turn) {
  const pcOf = (o) => (turn === "R" ? (o.dir > 0 ? J.B : null) : turn === "L" ? (o.dir > 0 ? 0 : J.B) : o.dir > 0 ? J.off : -J.off);
  return AG.find((o) => {
    if (o.role !== "cross" || o.J !== J || !o.active) return false;
    const pc = pcOf(o); if (pc == null) return false;
    const gap = pc - o.p;
    return gap > 1 && gap < 22 && (o.v > 1 || o.p > -J.B - 1);
  }) || null;
}
function onExitNode(n, E) {
  NP.pend = null;
  NP.settleT = RUN.t;
  const from = NP.from, away = edgeEnd(E, n).away;
  if (n.kind === "junction" && from) {
    const turn = wrapA(edgeEnd(E, n).hIn + Math.PI - edgeEnd(from, n).hIn);
    const tk = Math.abs(turn) > 2.6 ? "U" : turn > 0.6 ? "R" : turn < -0.6 ? "L" : "S";
    if ((tk === "R" && !n.sigR) || (tk === "L" && !n.sigL)) fine("signal", { once: "sg" + n.nid, en: `No ${tk === "R" ? "right" : "left"} signal before turning` });
    if (NP.lanesIn >= 2 && NP.liIn != null && ((tk === "L" && NP.liIn !== 0) || (tk === "R" && NP.liIn !== NP.lanesIn - 1))) mistake("wronglane", { once: "wl" + n.nid + ":" + RUN.t.toFixed(0) });
    if (tk !== "S") NP.cancel = 6;
  }
  if (n.kind === "ring") {
    if (from && NP.ringT - NP.ringSig > 16) fine("signal", { once: "rs" + n.nid, en: "No right signal when leaving the roundabout" });
    NP.cancel = 2;
  }
  // road rules of the road you turned into
  if (E.oneway && E.oneway !== away) { fine("noentry", { once: "ne" + E.id }); respawnSoon("No entry! Back to the checkpoint."); return; }
  if (from && n.bans.some((b) => b.from === from && b.to === E)) { fine("noturn", { once: "nt" + n.nid }); respawnSoon("That turn is banned. Back to the checkpoint."); return; }
  // mission: did you leave the route?
  if (n.out && E !== n.out) {
    mistake("wrongturn", { once: "wt" + n.nid + ":" + RUN.t.toFixed(0) });
    respawnSoon(n.kind === "ring" ? `Wrong exit — the GPS said exit ${n.k}.` : "Wrong turn. Back to the checkpoint.");
  }
}
function networkRules(dt, kmh) {
  const pe = NP.e, ps = NP.s, pn = NP.node;
  const prevNode = netTrack();
  if (NP.e && NP.e === pe && !NP.node && !pn && ps !== NP.s) {   // passing a zebra crossing or a speed bump on this road
    for (const c of NP.e.crossings || []) if ((ps - c.s) * (NP.s - c.s) <= 0 && c.walker && c.walker.onRoad()) fine("pedestrian", { once: "pd" + NP.e.id + ":" + Math.round(c.s) });
    for (const b of NP.e.bumps || []) if ((ps - b.s) * (NP.s - b.s) <= 0) { bump = 0.35; bumpAmp = clamp((kmh - 6) / 30, 0, 1.4); if (kmh > 30) mistake("bump", { once: "bp" + NP.e.id + ":" + Math.round(b.s) }); }
  }
  if (NP.node && NP.node !== prevNode) onEnterNode(NP.node);
  if (!NP.node && prevNode) NP.pend = prevNode;
  // exit of a junction/roundabout is decided once you are clearly on a road leaving it
  if (NP.pend && NP.e) {
    const n = NP.pend;
    if (touches(NP.e, n) && NP.dist < NP.p.hw + 1.5 && edgeEnd(NP.e, n).away === NP.dir) onExitNode(n, NP.e);
    else if (Math.hypot(P.x - (n.cx ?? n.x), P.y - (n.cy ?? n.y)) > 60) NP.pend = null;
  }
  // approaching a junction/roundabout: stop line, speed before it, indicators
  const ap = approachOf();
  if (ap && ap.dn < 60) {
    const n = ap.n;
    if (!NP.ap || NP.ap.n !== n || NP.ap.e !== ap.e) { NP.ap = { n, e: ap.e, line: false, dn: ap.dn }; n.minV = 99; n.sigL = n.sigR = false; }
    if (ap.dn >= 0.7 && ap.dn < 13.2) n.minV = Math.min(n.minV ?? 99, kmh);
    if (NP.ap.dn > 1.2 && ap.dn <= 1.2 && !NP.ap.line) { NP.ap.line = true; lineCheck(n, ap.e); }
    NP.ap.dn = ap.dn;
  }
  const sigNode = NP.node || (ap && ap.dn < 50 ? ap.n : null);
  if (sigNode) { if (P.ind === 1) sigNode.sigR = true; if (P.ind === -1) sigNode.sigL = true; }
  if (NP.cancel > 0 && !NP.node) { NP.cancel -= Math.abs(P.v) * dt; if (NP.cancel <= 0) P.ind = 0; }
  const fwd = P.gear > 0 && Math.abs(P.v) > 0.3;
  // ---- inside a roundabout
  if (NP.node && NP.node.kind === "ring") {
    const G = NP.node, dx = P.x - G.cx, dy = P.y - G.cy, r = Math.hypot(dx, dy);
    if (NP.r > G.Ro + 0.8 && r <= G.Ro + 0.8 && NP.from) {   // entering the circle: give way to cars already on it
      const fa = edgeEnd(NP.from, G).hIn + Math.PI, fv = F(fa), thE = Math.atan2(fv[0] * G.v[0] + fv[1] * G.v[1], fv[0] * G.u[0] + fv[1] * G.u[1]);
      const thOf = (o) => { const ox = o.x - G.cx, oy = o.y - G.cy; return Math.hypot(ox, oy) < G.Ro ? Math.atan2(ox * G.v[0] + oy * G.v[1], ox * G.u[0] + oy * G.u[1]) : null; };
      const conflict = AG.some((o) => {
        const th = o.role === "ring" && o.G === G ? o.th : o.role === "net" && o.active && o.mode === "node" && o.nx && o.nx.n === G ? thOf(o) : null;
        if (th == null) return false; const dl = wrapA(thE - th); return dl > -0.2 && dl < 0.9;
      });
      if (conflict) fine("ringway", { once: "rg" + G.nid });
    }
    NP.r = r;
    if (r < G.Ro + 0.5) { NP.ringT += Math.abs(P.v) * dt; if (P.ind === 1) NP.ringSig = NP.ringT; }
    const corridor = G.edges.some((e) => { const f = F(edgeEnd(e, G).hIn + Math.PI), rr = RT(edgeEnd(e, G).hIn); return dx * f[0] + dy * f[1] > G.Ro - 1 && Math.abs(dx * rr[0] + dy * rr[1]) < G.hw + 1; });
    if (r < G.Ri + 0.95) accident("You hit the roundabout island");
    T.shoulder = !corridor && r > G.Ro + 0.55 ? T.shoulder + dt : 0;
    if (T.shoulder > 0.7) fine("shoulder", { once: "sh" + G.pi });
    if (!corridor && r > G.Ro + 4) accident("You hit the kerb and a wall");
    const ht = Math.atan2(dx, dy) - Math.PI / 2;   // anticlockwise travel direction here
    T.wrong = r < G.Ro + 0.5 && fwd && Math.abs(P.v) > 1.5 && Math.cos(P.a - ht) < -0.3 ? T.wrong + dt : 0;
    if (T.wrong > 1.4) fine("wrongway", { once: "ww" + G.pi });
    return;
  }
  NP.r = 99;
  if (respawnT > 0) { T.shoulder = T.cross = T.left = T.wrong = T.opp = 0; return; }   // already going back to a checkpoint
  if (NP.node || !NP.e || NP.dist > 1e8) {
    T.cross = T.left = T.wrong = 0; if (!NP.node && NP.dist > 1e8) accident("You drove off the road");
    cornerKerb(dt); return;
  }
  // ---- on a road (route or not, either direction)
  const p = NP.p, e = NP.e, dl = NP.dl, hw = p.hw, pid = p.pi;
  // only the very end of a road (where the junction box starts) is unclear; beside the road the pavement is the pavement
  const nearCorner = NP.dist > hw && (NP.s < 1.5 || NP.s > e.len - 1.5) && NET.nodes.some((n) => (n.kind === "junction" && Math.hypot(P.x - n.cx, P.y - n.cy) < n.B * 1.45 + 6) || (n.kind === "ring" && Math.hypot(P.x - n.cx, P.y - n.cy) < n.Ro + n.ST + 6));
  if (nearCorner) cornerKerb(dt);
  if (!nearCorner) {
    T.shoulder = dl > hw + 0.55 ? T.shoulder + dt : 0;
    if (T.shoulder > 0.7) fine("shoulder", { once: "sh" + pid });
    if (dl > (URBAN(p.type) ? hw + walkW(p.type) + 1.2 : hw + 22)) accident(URBAN(p.type) ? "You hit the kerb and a wall" : "You drove off the road");
    if (URBAN(p.type) && dl < -hw - 4.5) accident("You hit the kerb on the other side");
  }
  // one-way road against the flow
  T.wrong = e.oneway && e.oneway !== NP.dir && fwd ? T.wrong + dt : 0;
  // left of the centre line
  const overLine = fwd && dl < -0.15, deep = dl < -1.0;
  const uo = NP.zone & ZB.uopen;   // U-turn opening in the median: crossing here is allowed
  const banned = !uo && ((NP.zone & ZB.noovertake) || p.center === "solid" || p.center === "double" || p.type === "highway");
  T.cross = overLine && banned ? T.cross + dt : 0;
  if (T.cross > 0.5) fine("overtake", { once: "ov" + pid });
  T.left = overLine && !banned && !uo ? T.left + dt : 0;
  if (T.left > 3) mistake("keepright", { once: "kr" + pid });
  // crossing a solid/double centre line or a median from one side to the other (whatever the time it takes)
  const side = NP.d > 0.4 ? 1 : NP.d < -0.4 ? -1 : 0;
  if (side && NP.sideE === e && NP.side && side !== NP.side && fwd && Math.abs(P.v) > 0.5 && !uo && (p.center === "solid" || p.center === "double" || (NP.zone & ZB.noovertake)))
    MEDIAN(p.type) ? fine("uturn", { once: "md" + pid, en: "Crossed the median (U-turn only at openings)", sign: "r_nou" }) : fine("overtake", { once: "ov" + pid });
  if (side) { NP.side = side; NP.sideE = e; }
  T.opp = overLine && deep && !uo ? (T.opp || 0) + dt : 0;
  if (T.wrong > 1 || T.opp > (p.type === "highway" || MEDIAN(p.type) ? 1.4 : 6)) fine("wrongway", { once: "ww" + pid });
  // lane discipline on roads with 2+ lanes each way: signal before changing lanes; no lane change on the solid lines
  // in the last 30 m before a junction. Lane 0 = next to the centre/median, last lane = the right lane.
  const lanes = lanesOfPt(p), m2 = (p.med || 0) / 2;
  if (P.ind) NP.sigT[P.ind] = RUN.t;
  if (lanes >= 2 && Math.abs(hw - m2 - edgeOf(p) - lanes * LANE) > 0.2) NP.li = null;   // road still widening/narrowing: no lane judging
  else if (lanes >= 2 && (Math.abs(Math.cos(P.a - p.a)) < 0.96 || RUN.t - (NP.settleT ?? -99) < 4)) NP.li = null;   // turning across / just turned in: settling into a lane   // turning across the road (e.g. a U-turn): not a lane change
  else if (lanes >= 2 && dl > 0 && dl < hw && fwd && !uo) {
    let li = clamp(Math.floor((dl - m2) / LANE), 0, lanes - 1);
    if (NP.liE === e && NP.liDir === NP.dir && NP.li != null && li !== NP.li) {
      const edge = m2 + (li > NP.li ? (NP.li + 1) * LANE : NP.li * LANE);                         // the lane line between them
      if (Math.abs(dl - edge) < 0.5) li = NP.li;                                         // not clearly over yet
      else {
        const side = li > NP.li ? 1 : -1;
        if (RUN.t - NP.sigT[side] > 3) fine("signal", { once: "lc" + e.id + ":" + Math.round(NP.s / 80), en: "No signal when changing lanes" });
        const ap = approachOf(); if (ap && ap.dn < 30 && ap.n.kind === "junction") mistake("solidlane", { once: "sl" + ap.n.nid + ":" + RUN.t.toFixed(0) });
      }
    }
    NP.li = li; NP.liE = e; NP.liDir = NP.dir; NP.lanes = lanes;
  } else if (lanes < 2) { NP.li = null; NP.lanes = 1; }
  // U-turn: your direction on the same road flipped
  if (NP.flip && fwd && Math.abs(P.v) > 1 && (NP.zone & ZB.nouturn)) fine("uturn", { once: "ut" + pid });
  if (NP.flip) NP.settleT = RUN.t;
}

function checkRules(dt, prevS) {
  const L = P.loc, s = P.s, kmh = Math.abs(P.v) * 3.6, d = P.d;
  const crossed = (x) => prevS < x && s >= x;
  // seat belt
  if (!P.belt && kmh > 5) fine("seatbelt");
  // headlights at night
  T.dark = SET.night && !P.lights && kmh > 10 ? (T.dark || 0) + dt : 0;
  // high beam (not a quick flash) while a car comes towards you at night: you dazzle the other driver
  if (SET.night && P.beam === 2 && !IN.flash) {
    const f = F(P.a), r = RT(P.a), V = TF.on && TF.V ? TF.V : AG.filter((o) => o.kind === "car" && o.mesh && o.mesh.visible);
    const dazzle = V.some((o) => { if (o.isPlayer) return false; const dx = o.x - P.x, dy = o.y - P.y, al = dx * f[0] + dy * f[1], la = Math.abs(dx * r[0] + dy * r[1]); return al > 5 && al < 150 && la < 14 && Math.cos(o.a - P.a) < -0.7; });
    T.hb = dazzle ? (T.hb || 0) + dt : 0;
    if (T.hb > 3) { mistake("highbeam", { once: "hb" + Math.floor(RUN.t / 30) }); T.hb = 0; }
  } else T.hb = 0;
  if (T.dark > 4) mistake("lightsoff", { once: "lo" + Math.floor(RUN.t / 60) });
  // road rules from the network: lanes, wrong way, junctions, roundabouts, signals, no entry, banned turns
  networkRules(dt, kmh);
  // speed (limit of the road you are on)
  const lim = NP.lim, zk = NP.lz;
  const over = kmh - lim;
  T.over = over > 2 ? T.over + dt : 0;
  if (T.over > 1.2) {
    const tier = speedTier(lim, over);
    if (tier) {
      const old = RUN.spd[zk];
      if (!old) { fine("speed", { once: "spd" + zk, en: `Speeding: ${Math.round(kmh)} in a ${lim} zone`, min: tier.min, max: tier.max, sign: "speed:" + lim }); RUN.spd[zk] = RUN.fines[RUN.fines.length - 1]; }
      else if (old.key === "speed" && tier.min > old.min) { old.min = tier.min; old.max = tier.max; old.en = `Speeding: ${Math.round(kmh)} in a ${lim} zone`; HUD.fine(old); vibrate([90, 50, 160]); }
    }
    else if (over > 5 && !RUN.spd[zk]) mistake("overlimit", { once: "ovl" + zk });
  }
  // crossings, bumps
  WORLD.crossings.forEach((c) => {
    if (crossed(c.s - 1.5)) { const w = AG.find((o) => o.role === "walker" && o.c === c); if (w && w.onRoad()) fine("pedestrian", { once: "pd" + c.s }); }
  });
  WORLD.bumps.forEach((b) => { if (crossed(b.s)) { bump = 0.35; bumpAmp = clamp((kmh - 6) / 30, 0, 1.4); if (kmh > 30) mistake("bump", { once: "bp" + b.s }); } });
  // horn
  hornAudio(IN.horn && state === "play");
  if (IN.horn && (NP.zone & ZB.nohorn)) fine("horn", { once: "hn" + (NP.p ? NP.p.pi : 0) });
  // no stopping
  T.nostop = (NP.zone & ZB.nostop) && !NP.node && kmh < 1 ? T.nostop + dt : 0;
  if (T.nostop > 2.5) fine("nostop", { once: "ns" + (NP.e ? NP.e.id : 0) + ":" + Math.round(NP.s / 50) });
  // minimum speed
  T.min = (NP.zone & ZB.minspeed) && kmh < 60 && kmh > 0 ? T.min + dt : 0;
  if (T.min > 6) mistake("minspeed", { once: "ms" });
  // collisions
  const me = circlesOf({ kind: "car", x: P.x, y: P.y, a: P.a });
  for (const o of AG) {
    if (!o.mesh.visible) continue;
    if (Math.abs(o.x - P.x) > 12 || Math.abs(o.y - P.y) > 12) continue;
    const cs = circlesOf(o);
    if (me.some((a) => cs.some((b) => Math.hypot(a[0] - b[0], a[1] - b[1]) < a[2] + b[2]))) {
      accident(o.kind === "ped" ? "You hit a pedestrian" : o.kind === "camel" ? "You hit a camel" : "You crashed into a " + (o.kind === "truck" ? "truck" : "car"));
      break;
    }
  }
  WORLD.cones.forEach((c, i) => {
    if (c.hit || Math.abs(c.x - P.x) > 4 || Math.abs(c.y - P.y) > 4) return;
    if (me.some((a) => Math.hypot(a[0] - c.x, a[1] - c.y) < a[2] + 0.3)) {
      c.hit = true; mistake("cone", { once: "cone" });
      const m4 = new THREE.Matrix4().makeTranslation(0, -5, 0); WORLD.coneMesh.setMatrixAt(i, m4); WORLD.coneMesh.instanceMatrix.needsUpdate = true;
    }
  });
  // finish
  if (WORLD.finish && Math.abs(s - WORLD.finish.s) < 3.5 && Math.abs(d) < 1.6 && kmh < 1 && !RUN.finished) (JOBK ? jobArrive() : finishRun());
  if (JOBK) jobComfort(dt);
  // checkpoints
  RT_.cps.forEach((c, i) => { if (s >= c + 2 && i > RUN.cp && !T.accident) RUN.cp = i; });
  // indicator: cancelled by the network tracker after a turn; safety cut-off
  if (P.ind) { P.indT += dt; if (P.indT > 30) P.ind = 0; }
}
let respawnT = 0, respawnMsg = "";
function respawnSoon(msg) { if (FREE) { HUD.banner(msg.replace(/ ?Back to the checkpoint\.?/, ""), 2.2); return; } if (respawnT > 0) return; respawnT = 1.3; respawnMsg = msg; HUD.banner(msg, 2.2); P.v *= 0.3; }

// Jeddah missions: (re)build the GPS route from a place on the network to the mission target
function setRoute(from) {
  let items = findRoute(NET, from, TARGET);
  if (!items) items = findRoute(NET, { e: from.e, dir: -from.dir, s: from.s }, TARGET);   // dead end ahead: turn around
  if (!items) return false;
  const nr = buildNetRoute(NET, items, items[0].dir === from.dir ? from : { e: from.e, dir: -from.dir, s: from.s }, TARGET);
  nr.rings.forEach((G) => { const f = F(edgeEnd(G.inE, G.n).hIn + Math.PI); G.thN = Math.atan2(f[0] * G.n.v[0] + f[1] * G.n.v[1], f[0] * G.n.u[0] + f[1] * G.n.u[1]); });
  R.length = 0; nr.R.forEach((p) => R.push(p));
  Object.assign(RT_, { juncs: nr.juncs, rings: nr.rings, mans: nr.mans, total: nr.total });
  if (WORLD.finish) WORLD.finish.s = nr.finishS;
  P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s;
  return true;
}
// Out of bounds: drive too far away from the map and you are put back without a word —
// Training route: last checkpoint; Jeddah: the last place you were driving properly on a road.
const BOUNDS = (() => {
  const xs = [], ys = [];
  if (FREE) NET.nodes.forEach((n) => { xs.push(n.x ?? n.cx); ys.push(n.y ?? n.cy); }); else R.forEach((p) => { xs.push(p.x); ys.push(p.y); });
  const m = FREE ? 220 : 260;
  return { x0: Math.min(...xs) - m, x1: Math.max(...xs) + m, y0: Math.min(...ys) - m, y1: Math.max(...ys) + m };
})();
const CRUMB = { t: 0, at: null };
function checkBounds(dt) {
  CRUMB.t -= dt;
  if (CRUMB.t <= 0 && NP.e && !NP.node && NP.dist < NP.p.hw && Math.abs(P.v) > 1 && P.dot !== undefined) { CRUMB.t = 2; CRUMB.at = { e: NP.e, s: NP.s, dir: NP.e.oneway || NP.dir }; }
  const out = P.x < BOUNDS.x0 || P.x > BOUNDS.x1 || P.y < BOUNDS.y0 || P.y > BOUNDS.y1 || (FREE && !nodeAt(NET, P.x, P.y) && !nearestEdge(NET, P.x, P.y));
  if (!out) return false;
  if (!FREE) { respawn(); return true; }
  const c = CRUMB.at || { e: NET.spawn.e, s: NET.spawn.s, dir: NET.spawn.dir };
  placeCar(c.e, c.s, edgeEnd(c.e, c.dir > 0 ? c.e.n1 : c.e.n0).p.off, c.dir);
  return true;
}
let offT = 0, rerouteCD = 0;
function checkReroute(dt) {   // left the GPS route? find a new one (no checkpoint, no fine)
  rerouteCD -= dt;
  const off = !NP.node && NP.e && P.loc.dist > 8 && T.accident <= 0;
  offT = off ? offT + dt : 0;
  if (offT > 0.6 && rerouteCD <= 0) { offT = 0; rerouteCD = 2; if (setRoute({ e: NP.e, dir: NP.dir, s: NP.s })) HUD.banner("Rerouting…", 1.6); }
}
// put the car on a road of the network: edge, metres along it, metres right of the centre, direction
function placeCar(e, s, dl, dir) {
  const p = e.pts.reduce((b, q) => (Math.abs(q.s - s) < Math.abs(b.s - s) ? q : b), e.pts[0]);
  const h = p.a + (dir > 0 ? 0 : Math.PI), r = RT(h);
  Object.assign(P, { x: p.x + r[0] * dl, y: p.y + r[1] * dl, a: h, v: 0, steer: 0, gear: 1, ind: 0 });
  P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s;
  netReset(); T.accident = 0; respawnT = 0;
}
// free drive after an accident: back into the right lane of the road you were on, a few metres back
function recover() {
  const L = nearestEdge(NET, P.x, P.y), e = (L && L.e) || NP.e || NET.spawn.e;
  let s = L ? L.s : NET.spawn.s, dir = L ? (Math.cos(P.a - L.p.a) >= 0 ? 1 : -1) : 1;
  if (e.oneway) dir = e.oneway;
  s = clamp(s - 6 * dir, 2, e.len - 2);
  placeCar(e, s, e.pts[0].off, dir);
}
function respawn(cpIndex = RUN.cp) {
  if (FREE) { const sp = NET.spawn; placeCar(sp.e, sp.s, sp.e.pts[0].off, sp.dir); if (JM) setRoute(sp); AG.forEach((o) => { if (o.role !== "ring") o.reset(); }); return; }
  const s = RT_.cps[cpIndex] ?? 0, q = pointAt(s, 0);
  Object.assign(P, { x: q.x, y: q.y, a: q.a, v: 0, steer: 0, gear: 1, ind: 0 });
  P.idx = q.p.i; P.loc = locate(P.x, P.y, P.idx); P.s = P.loc.s;
  RT_.juncs.forEach((J) => { if (J.s0 > s) { J.minV = 99; J.sigL = J.sigR = false; if (J.light) J.light = null; } });
  netReset();
  AG.forEach((o) => { if (o.role !== "ring") o.reset(); });
  T.accident = 0; respawnT = 0;
}

// =====================================================================
// HUD
// =====================================================================
const HUD = {
  fineBox: $("#fineTotal"), fineList: [], cardT: 0,
  update() {
    const mn = RUN.fines.reduce((a, f) => a + f.min, 0), mx = RUN.fines.reduce((a, f) => a + f.max, 0);
    $("#fineSum").textContent = mn === 0 ? "SAR 0" : `SAR ${fmt(mn)}${mx > mn ? "–" + fmt(mx) : ""}`;
    $("#mistakeN").textContent = RUN.mistakes.length ? `${RUN.mistakes.length} mistake${RUN.mistakes.length > 1 ? "s" : ""}` : "No mistakes";
    $("#fineTotal").classList.toggle("bad", RUN.fines.length > 0);
  },
  toast(html, cls, ms) {
    const box = $("#toasts"), el = document.createElement("div");
    el.className = "toast " + cls; el.innerHTML = html; box.prepend(el);
    while (box.children.length > 2) box.lastChild.remove();
    setTimeout(() => { el.classList.add("out"); setTimeout(() => el.remove(), 300); }, ms);
  },
  fine(f) {
    const svg = f.sign && f.sign.startsWith("speed:") ? window.speedSvg(+f.sign.split(":")[1]) : f.sign ? SIGNS[f.sign] : "";
    const esc = (t) => String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    this.toast(`${svg ? `<span class="ti">${svg}</span>` : ""}<span class="tt"><b>${esc(f.en)}</b><small dir="rtl" lang="ar">${esc(f.ar)}</small></span><span class="tm">SAR ${fmt(f.min)}${f.max > f.min ? "–" + fmt(f.max) : ""}</span>`, "fine", 2600);
    document.body.classList.remove("flash"); void document.body.offsetWidth; document.body.classList.add("flash");
    this.update();
  },
  mistake(m, big) {
    const esc = (t) => String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    this.toast(`<span class="tt"><b>${esc(m.en)}</b><small>${esc(m.tip || "")}</small></span>`, big ? "acc" : "mis", big ? 2200 : 1800);
    this.update();
  },
  banner(t, dur = 4) {
    const b = $("#banner"); b.textContent = t; b.classList.add("show");
    clearTimeout(this.bt); this.bt = setTimeout(() => b.classList.remove("show"), dur * 1000);
  },
  signCard(id, speed) {
    if (!SET.cards) return;
    const n = speed ? { en: `Speed limit ${speed} km/h`, ar: "الحد الأقصى للسرعة", tr: "al-hadd al-aqsa lis-sur'a" } : SNAMES[id];
    if (!n) return;
    const c = $("#signCard");
    c.innerHTML = `<div class="si">${speed ? window.speedSvg(speed) : SIGNS[id]}</div><div><b></b><div class="ar" dir="rtl" lang="ar"></div><i></i></div>`;
    c.querySelector("b").textContent = n.en; c.querySelector(".ar").textContent = n.ar; c.querySelector("i").textContent = n.tr;
    c.classList.add("show"); clearTimeout(this.st); this.st = setTimeout(() => c.classList.remove("show"), 3400);
  },
  frame() {
    const kmh = Math.abs(P.v) * 3.6, p = { limit: NP.lim };
    $("#spd").textContent = Math.round(kmh);
    $("#gear").textContent = P.gear > 0 ? "D" : "R";
    $("#gearBtn").textContent = P.gear > 0 ? "D" : "R";
    $("#gearBtn").classList.toggle("rev", P.gear < 0);
    if (this.lim !== p.limit) { this.lim = p.limit; $("#limit").innerHTML = window.speedSvg(p.limit); }
    $("#spdBox").classList.toggle("over", kmh > p.limit + 2);
    const blink = Math.floor(performance.now() / 380) % 2 === 0;
    $("#indL").classList.toggle("on", P.ind === -1 && blink); $("#indR").classList.toggle("on", P.ind === 1 && blink);
    $("#bL").classList.toggle("on", P.ind === -1); $("#bR").classList.toggle("on", P.ind === 1);
    $("#beltBtn").classList.toggle("need", !P.belt);
    $("#tWheel svg").style.transform = `rotate(${(WHL.v * 110).toFixed(1)}deg)`;
    // GPS
    const m = RT_.mans.find((q) => q.s > P.s - 4);
    let t = "Follow the road", ic = "↑", dist = "";
    if (FREE && !JM) { t = pieceName() || "Free drive"; ic = "🧭"; dist = "Free drive"; }
    else if (P.dot < -0.3 && P.gear > 0) { t = "Turn around"; ic = "↺"; }
    else if (m) {
      const dd = m.s - P.s; dist = dd > 5 ? `${Math.max(10, Math.round(dd / 10) * 10)} m` : "now";
      if (m.kind === "turn") { t = m.dir === "R" ? "Turn right" : m.dir === "L" ? "Turn left" : "Go straight across"; ic = m.dir === "R" ? "↱" : m.dir === "L" ? "↰" : "↑"; }
      if (m.kind === "ring") { t = `Roundabout: take exit ${m.exit}`; ic = "⟲"; }
      if (m.kind === "finish") { t = "Stop in the green box"; ic = "P"; }
      if (dd > 400) { t = "Follow the road"; ic = "↑"; dist = ""; }
    }
    if (t !== this.gt || dist !== this.gd) { this.gt = t; this.gd = dist; $("#gpsT").textContent = t; $("#gpsI").textContent = ic; $("#gpsD").textContent = dist; }
    // sign learning cards
    const ns = WORLD.signs.find((g) => g.ev && !g.shown && g.ev.s - P.s < 30 && g.ev.s - P.s > 0);
    if (ns) { ns.shown = true; HUD.signCard(ns.id, ns.speed); }
    WORLD.signs.forEach((g) => { if (g.ev && g.shown && g.ev.s - P.s > 60) g.shown = false; });
    if (FREE) WORLD.signs.forEach((g) => {   // free drive: card for a sign ~30 m ahead on your road, in your direction
      if (!g.fe) return;
      const dd = NP.e === g.fe.e && NP.dir === g.fe.dir && !NP.node ? (g.fe.s - NP.s) * NP.dir : 999;
      if (!g.shown && dd > 0 && dd < 30) { g.shown = true; HUD.signCard(g.id, g.speed); }
      else if (g.shown && (dd < -5 || dd > 60)) g.shown = false;
    });
    // messages
    RT_.EV.forEach((e) => { if (e.k === "msg" && !e.shown && P.s > e.s) { e.shown = true; HUD.banner(e.text, 5); } });
    drawMinimap();
    // progress
    if (!FREE || JM) $("#prog").style.width = (clamp(P.s / (WORLD.finish ? WORLD.finish.s : RT_.total), 0, 1) * 100).toFixed(1) + "%";
  },
};
const mm = $("#mini"), mctx = mm.getContext("2d");
function drawMinimap() {
  const W = mm.width, H = mm.height, sc = W / 220;
  mctx.clearRect(0, 0, W, H);
  mctx.save(); mctx.beginPath(); mctx.arc(W / 2, H / 2, W / 2 - 2, 0, 7); mctx.clip();
  mctx.fillStyle = "rgba(20,26,22,.78)"; mctx.fillRect(0, 0, W, H);
  mctx.translate(W / 2, H / 2 + W * 0.18); mctx.rotate(-P.a); mctx.scale(sc, sc);
  const tr = (x, y) => [x - P.x, -(y - P.y)];
  mctx.lineCap = "round"; mctx.lineJoin = "round";
  mctx.strokeStyle = "#8d949a"; mctx.lineWidth = 9;
  const drawPts = (pts) => { mctx.beginPath(); let st = false; for (let i = 0; i < pts.length; i += 3) { const p = pts[i]; if (Math.abs(p.x - P.x) > 150 || Math.abs(p.y - P.y) > 150) { st = false; continue; } const [a, b] = tr(p.x, p.y); if (!st) { mctx.moveTo(a, b); st = true; } else mctx.lineTo(a, b); } mctx.stroke(); };
  NET.edges.forEach((e) => drawPts(e.pts.length % 3 === 1 ? e.pts : e.pts.concat([e.pts[e.pts.length - 1], e.pts[e.pts.length - 1]])));
  NET.nodes.forEach((n) => {
    if (n.kind === "junction") n.edges.forEach((e) => { const p = edgeEnd(e, n).p; drawPts([{ x: n.cx, y: n.cy }, 0, 0, p].map((q) => q || p)); });
    if (n.kind === "ring") { const [a, b] = tr(n.cx, n.cy); mctx.beginPath(); mctx.arc(a, b, RING.Rl, 0, 7); mctx.stroke(); n.edges.forEach((e) => { const p = edgeEnd(e, n).p, q = { x: n.cx + (p.x - n.cx) * 0.6, y: n.cy + (p.y - n.cy) * 0.6 }; drawPts([q, 0, 0, p].map((z) => z || p)); }); }
  });
  mctx.strokeStyle = "#3fa9f5"; mctx.lineWidth = 3.5; mctx.beginPath();
  let started = false;
  for (let i = Math.max(0, P.loc.i); i < R.length; i += 2) { const p = R[i]; if (p.s > P.s + 180) break; const [a, b] = tr(p.x, p.y); if (!started) { mctx.moveTo(a, b); started = true; } else mctx.lineTo(a, b); }
  mctx.stroke();
  mctx.restore();
  mctx.fillStyle = "#fff"; mctx.beginPath(); const cx = W / 2, cy = H / 2 + W * 0.18; mctx.moveTo(cx, cy - 8); mctx.lineTo(cx + 6, cy + 6); mctx.lineTo(cx - 6, cy + 6); mctx.closePath(); mctx.fill();
}
// simple two-tone car horn made with Web Audio (no sound files needed)
let AC = null, HN = null;
function hornAudio(on) {
  if (on && !HN) {
    try {
      AC = AC || new (window.AudioContext || window.webkitAudioContext)();
      const g = AC.createGain(); g.gain.value = 0.0001; g.connect(AC.destination);
      const o1 = AC.createOscillator(), o2 = AC.createOscillator(); o1.type = o2.type = "square"; o1.frequency.value = 415; o2.frequency.value = 523;
      const f = AC.createBiquadFilter(); f.type = "lowpass"; f.frequency.value = 1800; o1.connect(f); o2.connect(f); f.connect(g);
      o1.start(); o2.start(); g.gain.exponentialRampToValueAtTime(0.18, AC.currentTime + 0.03);
      HN = { g, o1, o2 };
    } catch (e) {}
  } else if (!on && HN) {
    const h = HN; HN = null;
    try { h.g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.06); setTimeout(() => { h.o1.stop(); h.o2.stop(); }, 120); } catch (e) {}
  }
}
// ---- feel state + engine sound (made in code: no sound files) ----
const FEEL = { lat: 0, lon: 0, gas: 0, vibT: 0, fov0: 62 };
let ENG = null;
// recorded sounds (CC0, Kenney "Starter Kit Racing"): engine loop, tyre skid, impact — see docs/CREDITS.md
const SND = {};
function loadSounds() {
  if (SND.loading || !AC) return; SND.loading = true;
  for (const k of ["engine", "skid", "impact"]) fetch("audio/" + k + ".mp3").then((r) => r.arrayBuffer()).then((b) => AC.decodeAudioData(b)).then((buf) => (SND[k] = buf)).catch(() => {});
}
function playOnce(k, vol = 0.5, rate = 1) { if (!SND[k] || SET.snd === false) return; try { const s = AC.createBufferSource(), g = AC.createGain(); s.buffer = SND[k]; s.playbackRate.value = rate; g.gain.value = vol; s.connect(g); g.connect(AC.destination); s.start(); } catch (e) {} }
function engineAudio(dt) {
  const on = SET.snd !== false && state === "play" && !document.hidden;
  if (!on) { if (ENG) { const t = AC.currentTime; ENG.g.gain.setTargetAtTime(0, t, 0.05); ENG.sq.gain.setTargetAtTime(0, t, 0.05); if (ENG.smp) ENG.smp.sg.gain.setTargetAtTime(0, t, 0.05); if (ENG.skid) ENG.skid.sg.gain.setTargetAtTime(0, t, 0.05); } return; }
  try {
    AC = AC || new (window.AudioContext || window.webkitAudioContext)();
    if (AC.state === "suspended") AC.resume();
    loadSounds();
    if (ENG && !ENG.smp && SND.engine) {   // the recorded engine arrived: loop it, pitch follows rpm
      const s = AC.createBufferSource(), sg = AC.createGain(); s.buffer = SND.engine; s.loop = true; s.loopStart = 0.06; s.loopEnd = SND.engine.duration - 0.06;
      sg.gain.value = 0; s.connect(sg); sg.connect(AC.destination); s.start(); ENG.smp = { s, sg };
    }
    if (ENG && !ENG.skid && SND.skid) {
      const s = AC.createBufferSource(), sg = AC.createGain(); s.buffer = SND.skid; s.loop = true; sg.gain.value = 0; s.connect(sg); sg.connect(AC.destination); s.start(); ENG.skid = { s, sg };
    }
    if (!ENG) {
      const g = AC.createGain(); g.gain.value = 0;
      const lp = AC.createBiquadFilter(); lp.type = "lowpass"; lp.frequency.value = 700; lp.Q.value = 2;
      const o1 = AC.createOscillator(), o2 = AC.createOscillator(); o1.type = "sawtooth"; o2.type = "square";
      const g2 = AC.createGain(); g2.gain.value = 0.35;
      o1.connect(lp); o2.connect(g2); g2.connect(lp); lp.connect(g); g.connect(AC.destination); o1.start(); o2.start();
      // tyre squeal: filtered noise, only heard when you turn too hard for the speed
      const nb = AC.createBuffer(1, AC.sampleRate, AC.sampleRate), d = nb.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
      const ns = AC.createBufferSource(); ns.buffer = nb; ns.loop = true;
      const bp = AC.createBiquadFilter(); bp.type = "bandpass"; bp.frequency.value = 2300; bp.Q.value = 6;
      const sq = AC.createGain(); sq.gain.value = 0; ns.connect(bp); bp.connect(sq); sq.connect(AC.destination); ns.start();
      ENG = { g, o1, o2, lp, sq, g2 };
    }
    // a simple automatic gearbox: rpm climbs inside each gear, drops at the shift
    const SD = CAR.sound, kmh = Math.abs(P.v) * 3.6, tops = SD.gears;
    let gi = 1; while (kmh > tops[gi] && gi < tops.length - 1) gi++;
    const frac = clamp((kmh - tops[gi - 1]) / (tops[gi] - tops[gi - 1]), 0, 1), span = SD.redline - 850;
    const rpm = 850 + frac * span * (gi === 1 ? 0.75 : 0.6) + (gi > 1 ? span * 0.22 : 0) * (1 - frac * 0.3) + FEEL.gas * 450, f0 = (rpm / 60) * 2 * SD.base;
    if (ENG.rough !== SD.rough) { ENG.rough = SD.rough; ENG.g2.gain.value = 0.2 + SD.rough * 0.6; }
    const t = AC.currentTime;
    ENG.o1.frequency.setTargetAtTime(f0, t, 0.05); ENG.o2.frequency.setTargetAtTime(f0 * 0.5, t, 0.05);
    ENG.lp.frequency.setTargetAtTime(400 + FEEL.gas * 900 + rpm * 0.12, t, 0.08);
    const loud = 0.035 + FEEL.gas * 0.05 + Math.min(kmh, 120) * 0.0002;
    if (ENG.smp) {   // recorded engine carries the sound; the made-up one adds this car's character underneath
      const rate = clamp((0.42 + ((rpm - 850) / (SD.redline - 850)) * 1.25) * Math.sqrt(SD.base), 0.35, 2.1);
      ENG.smp.s.playbackRate.setTargetAtTime(rate, t, 0.06); ENG.smp.sg.gain.setTargetAtTime(loud * 3.2, t, 0.08);
      ENG.g.gain.setTargetAtTime(loud * 0.35 * (0.4 + SD.rough), t, 0.08);
    } else ENG.g.gain.setTargetAtTime(loud, t, 0.08);
    const slip = clamp((Math.abs(FEEL.lat) - 5.5) / 4, 0, 1) * (kmh > 15 ? 1 : 0);
    if (ENG.skid) { ENG.skid.sg.gain.setTargetAtTime(slip * 0.45, t, 0.05); ENG.sq.gain.setTargetAtTime(0, t, 0.05); }
    else ENG.sq.gain.setTargetAtTime(slip * 0.07, t, 0.05);
  } catch (e) {}
}
// a traffic car honks: short two-tone beep, quieter when further away; a hint the first time
let honkHintT = -99;
function honkAt(x, y) {
  const d = Math.hypot(x - P.x, y - P.y); if (d > 60) return;
  TF.honks = (TF.honks || 0) + 1;
  if (RUN.t - honkHintT > 60) { honkHintT = RUN.t; HUD.banner("📯 The car behind you is honking: go when it is safe.", 2.5); }
  if (SET.snd === false || !AC) return;
  try {
    const g = AC.createGain(), t = AC.currentTime, vol = 0.12 * clamp(1 - d / 60, 0.15, 1);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.02); g.gain.setValueAtTime(vol, t + 0.28); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.36);
    g.connect(AC.destination);
    for (const fq of [370, 465]) { const o = AC.createOscillator(); o.type = "square"; o.frequency.value = fq; o.connect(g); o.start(t); o.stop(t + 0.4); }
  } catch (e) {}
}
function vibrate(p) { if (SET.vib && navigator.vibrate) try { navigator.vibrate(p); } catch (e) {} }

// =====================================================================
// INPUT
// =====================================================================
const IN = { gas: 0, brake: 0, left: 0, right: 0, horn: 0, flash: 0 };   // gas/brake: 0..1 (progressive)
const KB = { gas: 0, brake: 0, g: 0, b: 0 };                  // keyboard pedals: press builds up over about half a second
const WHL = { id: null, v: 0, la: 0, lx: 0 };
const WHEEL_LOCK = 110 * Math.PI / 180;   // wheel turn for full lock (smaller = quicker sharp turns)   // on-screen steering wheel (Dr. Driving style)
let AUTO = false;
const KEYS = { KeyH: "horn", KeyF: "flash", ArrowUp: "gas", KeyW: "gas", ArrowDown: "brake", KeyS: "brake", ArrowLeft: "left", KeyA: "left", ArrowRight: "right", KeyD: "right" };
addEventListener("keydown", (e) => {
  if (e.repeat) return;
  if (KEYS[e.code]) { const k = KEYS[e.code]; if (k === "gas" || k === "brake") KB[k] = 1; else IN[k] = 1; e.preventDefault(); }
  if (e.code === "KeyR") toggleGear();
  if (e.code === "KeyG") toggleHaz();
  if (e.code === "KeyQ" || e.code === "KeyZ") toggleInd(-1);
  if (e.code === "KeyE" || e.code === "KeyX") toggleInd(1);
  if (e.code === "KeyB") toggleBelt();
  if (e.code === "KeyL") toggleLights();
  if (e.code === "KeyC") toggleCam();
  if (e.code === "KeyK" && state === "play") respawn();
  if (e.code === "Escape" || e.code === "KeyP") togglePause();
  if (e.code === "Backquote") TEST.toggle();
});
addEventListener("keyup", (e) => { if (KEYS[e.code]) { const k = KEYS[e.code]; if (k === "gas" || k === "brake") KB[k] = 0; else IN[k] = 0; } });
addEventListener("blur", () => { for (const k in IN) IN[k] = 0; KB.gas = KB.brake = 0; if (typeof ptrs !== "undefined") ptrs.clear(); });
// Touch controls: one invisible layer catches every finger and picks the nearest control,
// with a generous margin, so fingers don't have to land exactly on a button and can slide between buttons.
const CTL = [
  { id: "#tWheel", k: "wheel" }, { id: "#hornBtn", k: "horn" }, { id: "#tLeft", k: "left" }, { id: "#tRight", k: "right" }, { id: "#tGas", k: "gas" }, { id: "#tBrake", k: "brake" },
  { id: "#gearBtn", tap: () => toggleGear() }, { id: "#bL", tap: () => toggleInd(-1) }, { id: "#bR", tap: () => toggleInd(1) },
  { id: "#hazBtn", tap: () => toggleHaz() }, { id: "#flashBtn", k: "flash" },
];
CTL.forEach((c) => (c.node = $(c.id)));
const layer = $("#touchLayer"), ptrs = new Map();
function hitCtl(x, y, holdOnly) {
  let best = null, bd = 1e9;
  for (const c of CTL) {
    if (holdOnly && (c.tap || c.k === "wheel" || c.k === "horn")) continue;
    const r = c.node.getBoundingClientRect(); if (!r.width || !r.height) continue;   // hidden controls have no size
    const d = Math.hypot(Math.max(r.left - x, 0, x - r.right), Math.max(r.top - y, 0, y - r.bottom));
    const pad = c.tap ? 6 : Math.max(34, Math.min(r.width, r.height) * 0.55);   // taps need a real touch; holds are forgiving
    const score = c.tap ? d - 1000 * (d === 0) : d;                                 // a direct hit on a tap button still wins
    if (d < pad && score < bd) { bd = score; best = c; }
  }
  return best;
}
// Progressive pedals: how hard you press = how high your finger is on the pedal
// (bottom edge = gentle 5 %, top part = full). Slide up/down to press harder/softer.
const PY = new Map();
function pedalAmt(c, y) {
  const r = c.node.getBoundingClientRect(); if (!r.height) return 1;
  const t = clamp((r.bottom - y - r.height * 0.06) / (r.height * 0.84), 0, 1);
  return 0.05 + 0.95 * t;   // bottom edge = 5 %, rises evenly, full in the top 10 %
}
function refreshHeld() {
  IN.gas = IN.brake = IN.left = IN.right = IN.horn = 0;
  for (const [id, c] of ptrs) { if (c.k === "wheel") continue; IN[c.k] = c.k === "gas" || c.k === "brake" ? Math.max(IN[c.k], pedalAmt(c, PY.get(id))) : 1; }
  for (const k of ["gas", "brake"]) { const n = k === "gas" ? $("#tGas") : $("#tBrake"); n.style.setProperty("--p", IN[k].toFixed(2)); }
  CTL.forEach((c) => { if (!c.tap && c.k !== "wheel") c.node.classList.toggle("on", !!IN[c.k]); });
}
const EDIT = { drag: null };
// Look around: swipe on any empty part of the screen to turn your head left/right; let go and the view returns.
const LOOK = { id: null, x0: 0, yaw: 0, target: 0 };
const lookStart = (e) => { LOOK.id = e.pointerId; LOOK.x0 = e.clientX; LOOK.base = LOOK.target; };
const lookMove = (e) => { if (LOOK.id !== e.pointerId) return false; LOOK.target = clamp(LOOK.base + ((e.clientX - LOOK.x0) / innerWidth) * 3.4, -1.75, 1.75); return true; };
const lookEnd = (e) => { if (LOOK.id !== e.pointerId) return false; LOOK.id = null; LOOK.target = 0; return true; };
layer.addEventListener("pointerdown", (e) => {
  e.preventDefault();
  if (state === "edit") { const c = hitCtl(e.clientX, e.clientY); if (c) { EDIT.drag = { c, id: e.pointerId }; try { layer.setPointerCapture(e.pointerId); } catch (x) {} } return; }
  const c = hitCtl(e.clientX, e.clientY);
  if (!c) { lookStart(e); try { layer.setPointerCapture(e.pointerId); } catch (x) {} return; }
  if (c.k === "wheel") { const r = c.node.getBoundingClientRect(); WHL.id = e.pointerId; WHL.cx = r.left + r.width / 2; WHL.cy = r.top + r.height / 2; WHL.r = r.width / 2; WHL.lx = e.clientX; WHL.la = Math.atan2(e.clientY - WHL.cy, e.clientX - WHL.cx); try { layer.setPointerCapture(e.pointerId); } catch (x) {} vibrate(6); return; }
  if (c.tap) { c.tap(); vibrate(10); c.node.classList.add("on"); setTimeout(() => c.node.classList.remove("on"), 150); return; }
  ptrs.set(e.pointerId, c); PY.set(e.pointerId, e.clientY); try { layer.setPointerCapture(e.pointerId); } catch (x) {}
  vibrate(8); refreshHeld();
});
layer.addEventListener("pointermove", (e) => {
  if (state === "edit") { if (EDIT.drag && EDIT.drag.id === e.pointerId) placeCtl(EDIT.drag.c, e.clientX / innerWidth, e.clientY / innerHeight); return; }
  if (lookMove(e)) return;
  if (WHL.id === e.pointerId) {
    // turn the wheel: angle around its centre (or sideways drag near the centre), full lock = 135°
    // turned step by step (each move adds its own small angle), so you can keep turning round for a sharp turn,
    // go past full lock, and the wheel answers at once when you turn back. Near the centre a sideways drag also works.
    const dx = e.clientX - WHL.cx, dy = e.clientY - WHL.cy, a = Math.atan2(dy, dx);
    const step = Math.hypot(dx, dy) < WHL.r * 0.3 ? (e.clientX - WHL.lx) / (WHL.r * 1.1) : wrapA(a - WHL.la) / WHEEL_LOCK;
    WHL.la = a; WHL.lx = e.clientX;
    WHL.v = clamp(WHL.v + step, -1, 1);
    return;
  }
  if (!ptrs.has(e.pointerId)) return;
  const c = hitCtl(e.clientX, e.clientY, true);
  PY.set(e.pointerId, e.clientY);
  if (c && c !== ptrs.get(e.pointerId)) { ptrs.set(e.pointerId, c); vibrate(5); refreshHeld(); }
  else if (c && (c.k === "gas" || c.k === "brake")) refreshHeld();
});
const lift = (e) => {
  if (EDIT.drag && EDIT.drag.id === e.pointerId) { const c = EDIT.drag.c; EDIT.drag = null; saveLayout(); return; }
  if (lookEnd(e)) return;
  if (WHL.id === e.pointerId) { WHL.id = null; return; }
  PY.delete(e.pointerId);
  if (ptrs.delete(e.pointerId)) refreshHeld();
};
// mouse on PC: drag on the road to look around
canvas.addEventListener("pointerdown", (e) => { if (e.pointerType === "mouse" && state === "play") { lookStart(e); try { canvas.setPointerCapture(e.pointerId); } catch (x) {} } });
canvas.addEventListener("pointermove", (e) => lookMove(e));
canvas.addEventListener("pointerup", (e) => lookEnd(e)); canvas.addEventListener("pointercancel", (e) => lookEnd(e));
layer.addEventListener("pointerup", lift); layer.addEventListener("pointercancel", lift); layer.addEventListener("lostpointercapture", lift);
layer.addEventListener("contextmenu", (e) => e.preventDefault());

// ---- control layout: position, size, transparency (saved on this device)
function placeCtl(c, fx, fy) {
  c.node.classList.add("free");
  c.node.style.left = (clamp(fx, 0.03, 0.97) * 100).toFixed(2) + "vw";
  c.node.style.top = (clamp(fy, 0.05, 0.97) * 100).toFixed(2) + "vh";
}
function freeAll() {   // only visible controls: hidden ones (e.g. ◀ ▶ in wheel mode) keep their default place
  const pos = CTL.map((c) => { const r = c.node.getBoundingClientRect(); return r.width ? [(r.left + r.width / 2) / innerWidth, (r.top + r.height / 2) / innerHeight] : null; });
  CTL.forEach((c, i) => pos[i] && placeCtl(c, pos[i][0], pos[i][1]));
}
function saveLayout() {
  SET.layout = {};
  CTL.forEach((c) => { if (c.node.classList.contains("free")) SET.layout[c.id] = [parseFloat(c.node.style.left) / 100, parseFloat(c.node.style.top) / 100]; });
  saveSet();
}
function applyCtlMode() { document.body.classList.toggle("wheelmode", (SET.ctl || "wheel") === "wheel"); }
function applyLayout() {
  applyCtlMode();
  document.documentElement.style.setProperty("--tbs", SET.btnSize ?? 1);
  document.documentElement.style.setProperty("--tbo", SET.btnAlpha ?? 0.9);
  CTL.forEach((c) => { const p = SET.layout && SET.layout[c.id]; if (p) placeCtl(c, p[0], p[1]); else { c.node.classList.remove("free"); c.node.style.left = c.node.style.top = ""; } });
  $("#szR").value = SET.btnSize ?? 1; $("#opR").value = SET.btnAlpha ?? 0.9;
}
$("#editCtl").onclick = () => { state = "edit"; document.body.dataset.state = "edit"; for (const k in IN) IN[k] = 0; ptrs.clear(); refreshHeld(); freeAll(); };
$("#editDone").onclick = () => { saveLayout(); state = "pause"; document.body.dataset.state = "pause"; };
$("#editReset").onclick = () => { SET.layout = {}; SET.btnSize = 1; SET.btnAlpha = 0.9; saveSet(); applyLayout(); requestAnimationFrame(freeAll); };
$("#szR").oninput = (e) => { SET.btnSize = +e.target.value; document.documentElement.style.setProperty("--tbs", SET.btnSize); saveSet(); };
$("#opR").oninput = (e) => { SET.btnAlpha = +e.target.value; document.documentElement.style.setProperty("--tbo", SET.btnAlpha); saveSet(); };
applyLayout();
const tap = (id, fn) => $(id).addEventListener("pointerdown", (e) => { e.preventDefault(); e.stopPropagation(); fn(); vibrate(8); });
tap("#beltBtn", () => toggleBelt()); tap("#lightBtn", () => toggleLights()); tap("#camBtn", () => toggleCam()); tap("#pauseBtn", () => togglePause());
function toggleGear() {
  if (Math.abs(P.v) > 0.6) { HUD.banner("Stop first, then change gear", 1.6); return; }
  P.gear = -P.gear;
}
function toggleInd(d) { P.ind = P.ind === d ? 0 : d; P.indT = 0; }
function toggleBelt() { P.belt = !P.belt; HUD.banner(P.belt ? "Seat belt on ✓" : "Seat belt off", 1.4); }
const CAMS = ["chase", "driver", "bonnet"];
function toggleCam() { SET.cam = CAMS[(CAMS.indexOf(SET.cam) + 1) % CAMS.length]; saveSet(); applyCam(); }

// =====================================================================
// PHYSICS
// =====================================================================
let shake = 0, bump = 0, bumpAmp = 1; const STB = { t: 0, d: 0 };
// how fast the car turns at a given speed (m/s): strong at low speed, calmer on the highway
// tightest turn: radius ~4.6 m for the sedan (nimble cars less, big SUV / pickup more) — a little tighter than real, for playability
const KMAX = (CAR.steer || 1) / 4.6;
// where the car will go with the wheel as it is now: curvature (1/m), same maths as the physics, also when standing still
const previewK = () => { const av = Math.max(Math.abs(P.v), 1.5); return clamp((P.steer * STEER_GAIN(av) * CAR.steer) / av, -KMAX, KMAX); };
const STEER_GAIN = (av) => 2.3 * clamp(av / 1.5, 0, 1) / (1 + av * 0.065);
function physics(dt) {
  if (WHL.id === null && WHL.v !== 0) { WHL.v *= Math.exp(-9 * dt); if (Math.abs(WHL.v) < 0.01) WHL.v = 0; }   // wheel springs back
  const digital = (IN.right - IN.left) * SET.steer;
  const ramp = (on, v) => (on ? Math.min(1, Math.max(0.05, v + 1.2 * dt)) : 0);
  KB.g = ramp(KB.gas, KB.g); KB.b = ramp(KB.brake, KB.b);
  // wheel: small dead zone in the middle and a soft centre (fine corrections), full lock still at the end of the turn
  const shape = (x) => { const a = Math.max(0, Math.abs(x) - 0.04) / 0.96; return Math.sign(x) * (0.55 * a + 0.45 * a * a); };
  // buttons: steer builds up the longer you hold (a tap = a small correction), faster when slow (parking)
  STB.t = digital ? (Math.sign(digital) === STB.d ? STB.t + dt : 0) : 0; STB.d = Math.sign(digital);
  const dGain = digital ? Math.min(1, 0.35 + STB.t * (Math.abs(P.v) < 6 ? 3.2 : 1.6)) : 0;
  const ctl = AUTO ? autopilot(dt) : { gas: Math.max(IN.gas, KB.g), brake: Math.max(IN.brake, KB.b), steer: digital ? digital * dGain : shape(WHL.v) * SET.steer };
  const target = clamp(ctl.steer, -1, 1);
  P.steer += (target - P.steer) * (1 - Math.exp(-(target === 0 ? 10 + Math.abs(P.v) * 0.4 : 11) * dt));   // lets go: wheel returns to centre, quicker at speed
  let v = P.v;
  const g = clamp(+ctl.gas || 0, 0, 1), br = clamp(+ctl.brake || 0, 0, 1);
  // car physics: engine pull fades with speed, air drag grows with speed², rolling resistance and engine braking;
  // sand off the road holds the car back hard. Top speed comes out of these forces (no hidden limiter).
  const Vt = CAR.top / 3.6, av0 = Math.abs(v);
  const sand = FREE ? !NP.node && NP.dist > (NP.p ? NP.p.hw + 5 : 99) : P.loc && P.loc.dist > 14;
  const resist = 0.16 + 0.00034 * av0 * av0 + (sand ? 2.2 + 0.006 * av0 * av0 : 0);
  if (br) { const b = (CAR.brake * br + resist) * dt; v = Math.abs(v) <= b ? 0 : v - Math.sign(v) * b; }
  else if (g) {
    if (P.gear > 0) {
      if (v < 0) v = Math.min(0, v + 7 * g * dt);
      else { const pull = CAR.accel * g * Math.max(0, 1 - Math.pow(v / (Vt * 1.12), 2.2)); v += (pull - resist - (1 - g) * 0.7) * dt; v = Math.max(0, v); }
    } else { if (v > 0) v = Math.max(0, v - 7 * g * dt); else v = Math.max(-5, v - 2.2 * g * dt); }
  } else {
    const drag = (resist + 0.75) * dt; v = Math.abs(v) <= drag ? 0 : v - Math.sign(v) * drag;   // coasting: engine braking + rolling + air
  }
  // feel: smoothed sideways and forward acceleration (for lean, camera sway, tyre squeal, vibration)
  const lonA = (v - P.v) / dt;
  FEEL.lon += (lonA - FEEL.lon) * (1 - Math.exp(-6 * dt));
  if (lonA < -11 && Math.abs(v) > 6 && FEEL.vibT <= 0) { vibrate(35); FEEL.vibT = 1.2; }
  FEEL.vibT -= dt; FEEL.gas = ctl.gas ? +ctl.gas : 0;
  P.v = v; P.braking = !!ctl.brake;
  const av = Math.abs(v);
  let yawRate = P.steer * STEER_GAIN(av) * CAR.steer * Math.sign(v || 1);
  yawRate = clamp(yawRate, -av * KMAX, av * KMAX);   // a real turning circle (no spinning on the spot at walking pace)
  if (av > 3) yawRate = clamp(yawRate, -8.5 / av, 8.5 / av);   // tyres can only hold ~0.85 g sideways
  P.a = wrapA(P.a + yawRate * dt);
  FEEL.lat += (v * yawRate - FEEL.lat) * (1 - Math.exp(-8 * dt));
  const f = F(P.a); P.x += f[0] * v * dt; P.y += f[1] * v * dt;
  P.loc = locate(P.x, P.y, P.idx); P.idx = P.loc.i;
  const prevS = P.s; P.s = P.loc.s; P.d = P.loc.d;
  P.dot = Math.cos(P.a - R[P.loc.i].ta);
  return prevS;
}


// =====================================================================
// YOUR CAR: glossy paint with sky reflections, a proper bonnet and a live instrument cluster (driver / bonnet views)
// =====================================================================
const MYCAR = { env: null, paint: null, bonnet: null, cluster: null, cv: null, cx: null, tex: null, t: 0 };
function makeEnv() {   // a tiny sky + ground scene turned into a reflection map
  const es = new THREE.Scene(), g = new THREE.SphereGeometry(10, 24, 12), cols = [];
  const top = new THREE.Color(0x3f8fd8), hor = new THREE.Color(0xeaf4fb), gnd = new THREE.Color(0xb89a70);
  for (let i = 0; i < g.attributes.position.count; i++) { const y = g.attributes.position.getY(i) / 10; const c = y > 0 ? hor.clone().lerp(top, Math.min(1, y * 2)) : gnd.clone().lerp(hor, Math.max(0, 1 + y * 4)); cols.push(c.r, c.g, c.b); }
  g.setAttribute("color", new THREE.Float32BufferAttribute(cols, 3));
  es.add(new THREE.Mesh(g, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide })));
  const pm = new THREE.PMREMGenerator(renderer); const rt = pm.fromScene(es, 0.02); pm.dispose(); return rt.texture;
}
function buildMyCar() {
  MYCAR.env = makeEnv();
  const col = new THREE.Color(window.CAR_COLORS[SET.color ?? 0] ?? 0xf7f7f7);
  // 1) glossy paint on the outside model (keeps the model's own texture: glass, lights, trim)
  const inner = PM.userData.body;
  if (PM.userData.kenney && inner) {
    const mats = new Map();
    inner.traverse((o) => { if (!o.isMesh) return; const m0 = o.material; if (!mats.has(m0)) mats.set(m0, new THREE.MeshStandardMaterial({ map: m0.map, roughness: 0.34, metalness: 0.08, envMap: MYCAR.env, envMapIntensity: 0.7 })); o.material = mats.get(m0); });
    MYCAR.paint = [...mats.values()];
  }
  // 2) the bonnet you see from the driver's seat / bonnet camera: a smooth crowned panel with a crease, cowl and wipers
  const W = CAR.width - 0.16, z0 = -1.22, z1 = -(CAR.len / 2) + 0.12, seg = 18, base = CAR.seat - 0.33, drop = 0.1;
  const g = new THREE.PlaneGeometry(W, z0 - z1, seg, seg).rotateX(-Math.PI / 2);
  const pos = g.attributes.position;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), zz = pos.getZ(i), t = (zz + (z0 - z1) / 2) / (z0 - z1);   // t: 0 at the windscreen, 1 at the nose
    const u = x / (W / 2), crown = 0.05 * (1 - u * u) - 0.035 * Math.pow(Math.abs(u), 6), crease = 0.012 * Math.exp(-Math.pow((Math.abs(u) - 0.45) / 0.05, 2));
    const nose = -drop * t * t - (t > 0.9 ? Math.pow((t - 0.9) / 0.1, 2) * 0.12 : 0);
    pos.setXYZ(i, x * (1 - 0.05 * t), base + crown + crease + nose, z0 - t * (z0 - z1));
  }
  g.computeVertexNormals();
  const bm = new THREE.MeshStandardMaterial({ color: col, roughness: 0.3, metalness: 0.08, envMap: MYCAR.env, envMapIntensity: 0.55 });
  const B = new THREE.Group(); B.add(new THREE.Mesh(g, bm));
  const blk = lam(0x111316);
  const cowl = new THREE.Mesh(new THREE.BoxGeometry(W + 0.04, 0.05, 0.16), blk); cowl.position.set(0, base + 0.03, z0 + 0.05); B.add(cowl);
  for (const [x, r] of [[-0.42, 0.12], [0.2, 0.06]]) { const w = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.018, 0.025), blk); w.position.set(x, base + 0.07, z0 + 0.02); w.rotation.y = r; B.add(w); }
  for (const sd of [-1, 1]) { const f = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.07, z0 - z1), bm); f.position.set(sd * (W / 2 + 0.04), base - 0.02, (z0 + z1) / 2); B.add(f); }   // wing tops
  B.visible = false; PM.add(B); MYCAR.bonnet = B;
  // 3) instrument cluster: speedometer + rev counter + warning lamps, drawn into a small texture
  MYCAR.cv = document.createElement("canvas"); MYCAR.cv.width = 512; MYCAR.cv.height = 192; MYCAR.cx = MYCAR.cv.getContext("2d");
  MYCAR.tex = new THREE.CanvasTexture(MYCAR.cv); MYCAR.tex.colorSpace = THREE.SRGBColorSpace; MYCAR.tex.anisotropy = 4;
  const cl = new THREE.Mesh(new THREE.PlaneGeometry(0.58, 0.2175), new THREE.MeshBasicMaterial({ map: MYCAR.tex, fog: false }));
  cl.position.set(-0.4, 0.99, -0.87); cl.rotation.x = -0.3; DASH.add(cl); MYCAR.cluster = cl;
  drawCluster();
}
function engineRpm() {
  const SD = CAR.sound, kmh = Math.abs(P.v) * 3.6, tops = SD.gears;
  let gi = 1; while (kmh > tops[gi] && gi < tops.length - 1) gi++;
  const frac = clamp((kmh - tops[gi - 1]) / (tops[gi] - tops[gi - 1]), 0, 1), span = SD.redline - 850;
  return 850 + frac * span * (gi === 1 ? 0.75 : 0.6) + (gi > 1 ? span * 0.22 : 0) * (1 - frac * 0.3) + (FEEL.gas || 0) * 450;
}
function drawCluster() {
  const c = MYCAR.cx, W = 512, H = 192, night = SET.night === true;
  c.fillStyle = "#07090c"; c.fillRect(0, 0, W, H);
  const gauge = (cx, cy, R, val, max, step, label, red) => {
    c.save(); c.translate(cx, cy);
    const a0 = Math.PI * 0.75, a1 = Math.PI * 2.25, ang = (v) => a0 + (a1 - a0) * clamp(v / max, 0, 1);
    c.lineWidth = 3; c.strokeStyle = "#2a3038"; c.beginPath(); c.arc(0, 0, R, a0, a1); c.stroke();
    if (red) { c.strokeStyle = "#d33"; c.lineWidth = 5; c.beginPath(); c.arc(0, 0, R - 3, ang(red), a1); c.stroke(); }
    c.fillStyle = night ? "#9fd0ff" : "#e8eef4"; c.font = "bold 15px sans-serif"; c.textAlign = "center"; c.textBaseline = "middle";
    for (let v = 0; v <= max + 0.01; v += step) { const a = ang(v); c.strokeStyle = "#cfd6dd"; c.lineWidth = 2; c.beginPath(); c.moveTo(Math.cos(a) * (R - 4), Math.sin(a) * (R - 4)); c.lineTo(Math.cos(a) * (R - 13), Math.sin(a) * (R - 13)); c.stroke(); c.fillText(String(Math.round(v)), Math.cos(a) * (R - 26), Math.sin(a) * (R - 26)); }
    const a = ang(val); c.strokeStyle = "#ff3b1f"; c.lineWidth = 4; c.beginPath(); c.moveTo(-Math.cos(a) * 8, -Math.sin(a) * 8); c.lineTo(Math.cos(a) * (R - 8), Math.sin(a) * (R - 8)); c.stroke();
    c.fillStyle = "#1b1f25"; c.beginPath(); c.arc(0, 0, 9, 0, 7); c.fill();
    c.fillStyle = "#8a96a3"; c.font = "11px sans-serif"; c.fillText(label, 0, R * 0.45);
    c.restore();
  };
  const kmh = Math.abs(P.v) * 3.6;
  gauge(96, 100, 86, kmh, 200, 20, "km/h");
  gauge(W - 96, 100, 86, engineRpm() / 1000, 8, 1, "×1000 rpm", CAR.sound.redline / 1000);
  // centre: digital speed, gear, warning lamps
  c.textAlign = "center"; c.textBaseline = "middle";
  c.fillStyle = "#fff"; c.font = "bold 34px sans-serif"; c.fillText(String(Math.round(kmh)), W / 2, 70);
  c.fillStyle = "#8a96a3"; c.font = "12px sans-serif"; c.fillText("km/h", W / 2, 94);
  c.fillStyle = P.gear < 0 ? "#ffcc00" : "#7fe08a"; c.font = "bold 22px sans-serif"; c.fillText(P.gear < 0 ? "R" : "D", W / 2, 124);
  const blink = Math.floor(performance.now() / 380) % 2 === 0;
  const lamp = (x, y, on, color, draw) => { c.save(); c.translate(x, y); c.globalAlpha = on ? 1 : 0.13; c.fillStyle = c.strokeStyle = color; draw(); c.restore(); };
  const arrow = (d) => () => { c.beginPath(); c.moveTo(14 * d, 0); c.lineTo(0, -10); c.lineTo(0, -4); c.lineTo(-12 * d, -4); c.lineTo(-12 * d, 4); c.lineTo(0, 4); c.lineTo(0, 10); c.closePath(); c.fill(); };
  lamp(W / 2 - 58, 30, blink && (P.ind === -1 || P.haz), "#3ddc56", arrow(-1));
  lamp(W / 2 + 58, 30, blink && (P.ind === 1 || P.haz), "#3ddc56", arrow(1));
  lamp(W / 2 - 20, 30, P.beam === 1 || (P.beam === 0 && false), "#3ddc56", () => { c.lineWidth = 2.5; c.beginPath(); c.arc(4, 0, 8, -1.6, 1.6); c.stroke(); for (let k = -1; k <= 1; k++) { c.beginPath(); c.moveTo(-3, k * 5); c.lineTo(-12, k * 5 + 3); c.stroke(); } });
  lamp(W / 2 + 20, 30, P.beam === 2 || IN.flash > 0, "#2f7bff", () => { c.lineWidth = 2.5; c.beginPath(); c.arc(4, 0, 8, -1.6, 1.6); c.stroke(); for (let k = -1; k <= 1; k++) { c.beginPath(); c.moveTo(-3, k * 5); c.lineTo(-12, k * 5); c.stroke(); } });
  lamp(W / 2, 160, P.haz && blink, "#ff3b30", () => { c.lineWidth = 3; c.beginPath(); c.moveTo(0, -11); c.lineTo(12, 9); c.lineTo(-12, 9); c.closePath(); c.stroke(); });
  lamp(W / 2 - 40, 160, !P.belt, "#ff3b30", () => { c.beginPath(); c.arc(0, -8, 4, 0, 7); c.fill(); c.lineWidth = 3; c.beginPath(); c.moveTo(-6, 10); c.lineTo(-3, -2); c.lineTo(3, -2); c.lineTo(6, 10); c.stroke(); c.beginPath(); c.moveTo(-7, -3); c.lineTo(7, 9); c.stroke(); });
  lamp(W / 2 + 40, 160, !!AIDS.near && AIDS.near < 0.8, "#ffb020", () => { c.font = "bold 16px sans-serif"; c.fillText("P", 0, 0); c.lineWidth = 2; c.beginPath(); c.arc(0, 0, 11, 0, 7); c.stroke(); });
  MYCAR.tex.needsUpdate = true;
}
function updateMyCar(dt) {
  const drv = SET.cam === "driver", bon = SET.cam === "bonnet";
  if (MYCAR.bonnet) MYCAR.bonnet.visible = drv || bon;
  if (PM.userData.kenney && PM.userData.body) PM.userData.body.visible = !(drv || bon);   // from inside you see the bonnet + cockpit, not the low-poly shell
  if (MYCAR.paint) { const k = SET.night ? 0.1 : 0.7; MYCAR.paint.forEach((m) => (m.envMapIntensity = k)); if (MYCAR.bonnet) MYCAR.bonnet.children[0].material.envMapIntensity = SET.night ? 0.1 : 0.55; }
  // headlamp boxes and their glow sit just past the nose: not shown from inside (the light beam still is)
  PM.traverse((o) => { if (o.isMesh && o.material === PM.userData.headMat) o.visible = !(drv || bon); });
  if (HGLOW && (drv || bon)) HGLOW.forEach((g) => (g.visible = false));
  INDL.forEach((m) => (m.visible = !(drv || bon)));
  MYCAR.t -= dt;
  if (drv && MYCAR.t <= 0) { MYCAR.t = 1 / 15; drawCluster(); }
}

// =====================================================================
// DRIVING AIDS: where your wheels will go (two lines on the road) + a parking-style sensor for kerbs and cars
// (beeps faster and the screen edge turns red as a corner of your car gets close). Setting: SET.aids (on by default).
// =====================================================================
const AIDS = { mesh: null, near: 99, beepT: 0, el: null, N: 22 };
function initAids() {
  const N = AIDS.N, pos = new Float32Array(2 * (N + 1) * 2 * 3), idx = [];
  for (let l = 0; l < 2; l++) for (let i = 0; i < N; i++) { const b = (l * (N + 1) + i) * 2; idx.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); }
  const g = new THREE.BufferGeometry(); g.setAttribute("position", new THREE.BufferAttribute(pos, 3)); g.setIndex(idx);
  AIDS.mat = new THREE.MeshBasicMaterial({ color: 0x3ee07a, transparent: true, opacity: 0.85, depthWrite: false, depthTest: false, side: THREE.DoubleSide, fog: false });   // drawn over the car (like a parking camera overlay)
  AIDS.mesh = new THREE.Mesh(g, AIDS.mat); AIDS.mesh.frustumCulled = false; AIDS.mesh.renderOrder = 3; AIDS.mesh.visible = false; scene.add(AIDS.mesh);
  AIDS.el = document.createElement("div"); AIDS.el.id = "prox"; document.body.appendChild(AIDS.el);
}
const segDist = (px, py, a, b) => { const vx = b.x - a.x, vy = b.y - a.y, L = vx * vx + vy * vy || 1, t = clamp(((px - a.x) * vx + (py - a.y) * vy) / L, 0, 1); return Math.hypot(px - a.x - vx * t, py - a.y - vy * t); };
function kerbDist(x, y) {   // distance from a point to the nearest kerb (roads, rounded corners, roundabout island)
  let d = 99;
  const p = NP.p;
  if (p && NP.e && !NP.node && URBAN(p.type)) {
    const r = RT(p.a), lat = Math.abs((x - p.x) * r[0] + (y - p.y) * r[1]);
    d = Math.min(d, p.hw - lat); if (p.med) d = Math.min(d, lat - p.med / 2);
  }
  for (const c of WORLD.corners) { const m = c[c.length >> 1]; if (Math.abs(m.x - x) > 30 || Math.abs(m.y - y) > 30) continue; for (let i = 0; i < c.length - 1; i++) d = Math.min(d, segDist(x, y, c[i], c[i + 1])); }
  if (NP.node && NP.node.kind === "ring") d = Math.min(d, Math.hypot(x - NP.node.cx, y - NP.node.cy) - RING.Ri);
  return d;
}
function carDist(x, y) {   // distance from a point to the nearest other vehicle's body
  let d = 99;
  const vs = TF.on && TF.V ? TF.V : AG.filter((o) => o.kind === "car" && o.mesh && o.mesh.visible);
  for (const o of vs) {
    if (o.isPlayer || Math.abs(o.x - x) > 9 || Math.abs(o.y - y) > 9) continue;
    const f = F(o.a), r = RT(o.a), dx = x - o.x, dy = y - o.y, C = (o.mesh && o.mesh.userData.C) || { len: 4.6, width: 1.85 };
    const al = Math.abs(dx * f[0] + dy * f[1]) - C.len / 2, la = Math.abs(dx * r[0] + dy * r[1]) - C.width / 2;
    d = Math.min(d, Math.hypot(Math.max(al, 0), Math.max(la, 0)));
  }
  return d;
}
function updateAids(dt) {
  const on = SET.aids !== false && state === "play" && !respawnT;
  const slow = Math.abs(P.v) < 8.5;   // below ~30 km/h: parking, junctions, queues
  if (!AIDS.mesh) return;
  AIDS.mesh.visible = on && slow;
  AIDS.near = 99;
  if (!on) { AIDS.el.style.opacity = 0; return; }
  // the four corners of your car
  const f = F(P.a), r = RT(P.a), hl = CAR.len / 2, hw = CAR.width / 2;
  if (slow) for (const [a, b] of [[1, 1], [1, -1], [-1, 1], [-1, -1]]) {
    const x = P.x + f[0] * hl * a + r[0] * hw * b, y = P.y + f[1] * hl * a + r[1] * hw * b;
    AIDS.near = Math.min(AIDS.near, kerbDist(x, y), carDist(x, y));
  }
  // wheel-path lines: from the bumper you're driving towards, following the current steering
  if (AIDS.mesh.visible) {
    const k = previewK(), back = P.gear < 0, sg = back ? -1 : 1, L = Math.min(14, 7 + Math.abs(P.v) * 1.2), N = AIDS.N, pos = AIDS.mesh.geometry.attributes.position.array;
    let x = P.x + f[0] * hl * sg, y = P.y + f[1] * hl * sg, h = P.a + k * hl * sg * 0.5; const ds = L / N;
    const pts = [];
    for (let i = 0; i <= N; i++) { pts.push([x, y, h]); const ff = F(h); x += ff[0] * ds * sg; y += ff[1] * ds * sg; h += k * ds * sg; }
    for (let l = 0; l < 2; l++) {
      const off = (l ? 1 : -1) * (hw - 0.12);
      pts.forEach(([px, py, ph], i) => {
        const rr = RT(ph), w = 0.09, j = ((l * (N + 1) + i) * 2) * 3;
        for (const [q, o] of [[0, off - w], [1, off + w]]) { const X = px + rr[0] * o, Y = py + rr[1] * o; pos[j + q * 3] = X; pos[j + q * 3 + 1] = 0.07; pos[j + q * 3 + 2] = -Y; }
      });
    }
    AIDS.mesh.geometry.attributes.position.needsUpdate = true;
    AIDS.mat.color.setHex(AIDS.near < 0.35 ? 0xff3b30 : AIDS.near < 0.8 ? 0xffb020 : 0x3ee07a);
  }
  // red screen edge + beeps
  const w = AIDS.near < 0.8 ? clamp((0.8 - AIDS.near) / 0.6, 0.15, 1) : 0;
  AIDS.el.style.opacity = w.toFixed(2);
  AIDS.beepT -= dt;
  if (AIDS.near < 0.8 && AIDS.beepT <= 0 && SET.snd !== false && Math.abs(P.v) > 0.05) { AIDS.beepT = AIDS.near < 0.3 ? 0.13 : AIDS.near < 0.55 ? 0.28 : 0.5; beep(); }
}
function tick(on) {   // indicator relay click
  if (SET.snd === false || !AC) return;
  try { const o = AC.createOscillator(), g = AC.createGain(); o.type = "square"; o.frequency.value = on ? 2100 : 1500; g.gain.setValueAtTime(0.05, AC.currentTime); g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.025); o.connect(g); g.connect(AC.destination); o.start(); o.stop(AC.currentTime + 0.03); } catch (e) {}
}
function beep() {
  try {
    AC = AC || new (window.AudioContext || window.webkitAudioContext)();
    const o = AC.createOscillator(), g = AC.createGain(); o.frequency.value = 1350; o.type = "sine";
    g.gain.setValueAtTime(0.0001, AC.currentTime); g.gain.exponentialRampToValueAtTime(0.18, AC.currentTime + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.07);
    o.connect(g); g.connect(AC.destination); o.start(); o.stop(AC.currentTime + 0.08);
  } catch (e) {}
}
// =====================================================================
// CAMERA
// =====================================================================
const camPos = new THREE.Vector3(), camLook = new THREE.Vector3();
// the view angle is set across the screen (horizontal), so wide phones don't get a fish-eye that makes roads look narrow
const vFov = (h) => clamp((2 * Math.atan(Math.tan((h * D2R) / 2) / (innerWidth / innerHeight))) / D2R, 40, 80);
function applyCam() {
  const drv = SET.cam === "driver", bon = SET.cam === "bonnet";
  if (!PM) return;
  PM.userData.cab.visible = !(drv || bon); PM.userData.roof.visible = !(drv || bon); DASH.visible = drv;
  FEEL.hfov = drv ? 92 : bon ? 86 : 78; FEEL.fov0 = vFov(FEEL.hfov); camera.fov = FEEL.fov0; camera.near = drv || bon ? 0.05 : 0.3; camera.updateProjectionMatrix();
  $("#camBtn").textContent = drv ? "👁 Driver" : bon ? "🔺 Bonnet" : "🚗 Chase";
  camPos.set(0, 0, 0);
}
function updateCamera(dt) {
  place(PM, P.x, P.y, P.a);
  if (SKY) SKY.position.set(P.x, 0, -P.y);
  sun.position.set(P.x + 60, 140, -P.y + 45); sun.target.position.set(P.x, 0, -P.y);   // shadows follow you
  const blinkOn = Math.floor(performance.now() / 380) % 2 === 0;
  INDL.forEach((m) => m.material.color.setHex(((P.ind && m.userData.side === P.ind) || P.haz) && blinkOn ? 0xffa000 : 0x5a3a10));
  if ((P.ind || P.haz) && state === "play" && blinkOn !== AIDS.blink) tick(blinkOn);
  AIDS.blink = blinkOn;
  if (AIDS.lightKey !== (P.lights || IN.flash > 0 ? 1 : 0) + (P.beam === 2 || IN.flash > 0 ? 2 : 0)) applyLights();
  BL[0].color.setHex(P.braking ? 0xff2020 : 0x7a0f14); REV.color.setHex(P.gear < 0 ? 0xffffff : 0x555555); REV.visible = P.gear < 0;
  if (WHEEL) WHEEL.rotation.z = -P.steer * 1.6;
  if (PM.userData.wheels) { const U = PM.userData; U.spin = ((U.spin || 0) + (P.v * dt) / U.wr) % (Math.PI * 2); for (const w of U.wheels) { w.o.rotation.x = U.spin * w.sg; if (w.front) w.o.rotation.y = w.y0 + P.steer * 0.45; } }
  LOOK.yaw += (LOOK.target - LOOK.yaw) * (1 - Math.exp(-(LOOK.id === null ? 5 : 14) * dt));
  const f = F(P.a), fl = F(P.a + LOOK.yaw);
  let sh = 0;
  if (shake > 0) { shake -= dt; sh = shake * 0.4; }
  if (bump > 0) bump -= dt;
  const bob = bump > 0 ? Math.sin(bump * 30) * 0.07 * bumpAmp : 0;
  // feel: the body leans out of turns and dips its nose under braking; the camera sways a little and widens with speed
  PM.rotation.z = clamp(FEEL.lat * 0.009 * CAR.roll, -0.09, 0.09); PM.rotation.x = clamp(FEEL.lon * 0.006 * CAR.roll, -0.06, 0.05);
  FEEL.fov0 = vFov(FEEL.hfov || 78); const fovW = FEEL.fov0 + clamp(Math.abs(P.v) * 0.15, 0, 6);
  if (Math.abs(camera.fov - fovW) > 0.05) { camera.fov += (fovW - camera.fov) * (1 - Math.exp(-3 * dt)); camera.updateProjectionMatrix(); }
  if (SET.cam === "bonnet") {
    const r = RT(P.a);
    PM.updateMatrixWorld(true);   // on the car's centre line just behind the bonnet, moving with the car
    camera.position.copy(PM.localToWorld(new THREE.Vector3(0, CAR.seat, -0.75))); camera.position.y += bob;
    camera.lookAt(PM.localToWorld(new THREE.Vector3(Math.sin(LOOK.yaw) * 20, 0.2, -0.75 - Math.cos(LOOK.yaw) * 20)));
  } else if (SET.cam === "driver") {
    // the eye sits in the car (moves with its lean), looks over the bonnet; swipe turns the head
    PM.updateMatrixWorld(true);
    camera.position.copy(PM.localToWorld(SEAT.clone())); camera.position.y += bob;
    camera.lookAt(PM.localToWorld(new THREE.Vector3(SEAT.x + Math.sin(LOOK.yaw) * 20, 0.85, SEAT.z - Math.cos(LOOK.yaw) * 20)));
  } else {
    const back = P.gear < 0 ? -1 : 1;
    const fb = Math.abs(LOOK.yaw) > 0.02 ? fl : f;
    const want = V3(P.x - fb[0] * (5.4 + CAR.len * 0.45) * back, P.y - fb[1] * (5.4 + CAR.len * 0.45) * back, 3.0 + CAR.seat * 0.4);
    if (camPos.lengthSq() === 0) camPos.copy(want);
    camPos.lerp(want, 1 - Math.exp(-11 * dt));
    camera.position.copy(camPos);
    camLook.copy(V3(P.x + fb[0] * 7 * back, P.y + fb[1] * 7 * back, 0.2 + bob));   // look a bit ahead: the car sits low in the middle, the road ahead is open
    camera.lookAt(camLook);
  }
  if (sh) { camera.position.x += (Math.random() - 0.5) * sh; camera.position.y += (Math.random() - 0.5) * sh; }
  camera.rotateZ(clamp(FEEL.lat * (SET.cam === "chase" ? 0.004 : 0.0025), -0.04, 0.04));
  engineAudio(dt);
}

// =====================================================================
// DAY / NIGHT — night: dark sky, lit windows and street lamps, headlights (switch yours on!)
// =====================================================================
let HEAD = null;
function applyTime() {
  const n = SET.night === true;
  document.body.classList.toggle("night", n);
  const bg = new THREE.Color(n ? 0x0c1526 : 0xd9ecf7);
  scene.background = bg; scene.fog.color.copy(bg);
  HEMI.intensity = n ? 0.32 : 1.05; HEMI.color.setHex(n ? 0x8fa6d6 : 0xffffff); HEMI.groundColor.setHex(n ? 0x2a2418 : 0xc9a877);
  sun.intensity = n ? 0.12 : 1.65; sun.color.setHex(n ? 0x9fb6ff : 0xfff4e0);
  if (SKY) { const top = new THREE.Color(n ? 0x050a18 : 0x3f8fd8), hor = new THREE.Color(n ? 0x1c2a48 : 0xd9ecf7), pos = SKY.geometry.attributes.position, col = SKY.geometry.attributes.color;
    for (let i = 0; i < pos.count; i++) { const c = hor.clone().lerp(top, clamp((pos.getY(i) / 250) * 2.2, 0, 1)); col.setXYZ(i, c.r, c.g, c.b); } col.needsUpdate = true; }
  (WORLD.bldMats || []).forEach((m) => { m.emissive.setHex(n ? 0xffffff : 0x000000); m.emissiveIntensity = n ? 0.85 : 0; });
  if (WORLD.pools) WORLD.pools.visible = n;
  if (MAT.lampHead) MAT.lampHead.color.setHex(n ? 0xfff2c8 : 0x8f969c);
  if (HEAD) applyLights();
  $("#sTime").textContent = `Time: ${n ? "night" : "day"}`; $("#mTime").textContent = n ? "🌙 Night drive" : "☀️ Day drive";
}
function applyLights() {   // your headlights
  // beam: 0 off, 1 low (dipped), 2 high (main). Holding Flash = high beam for as long as you hold it.
  P.lights = P.beam > 0;
  const hi = P.beam === 2 || IN.flash > 0, on = P.lights || IN.flash > 0;
  HEAD.visible = on; HEAD.intensity = (SET.night ? 60 : 8) * (hi ? 1.7 : 1); HEAD.distance = hi ? 170 : 75; HEAD.angle = hi ? 0.42 : 0.55;
  HEAD.target.position.set(0, hi ? 0.4 : 0, hi ? -70 : -22);
  PM.userData.headMat.color.setHex(on ? 0xffffff : 0xe8e2c8);
  if (HGLOW) { HGLOW.forEach((g) => { g.visible = on && SET.cam === "chase"; g.scale.setScalar(hi ? 2.6 : 1.5); g.material.opacity = SET.night ? (hi ? 0.95 : 0.7) : 0.35; }); }
  AIDS.lightKey = (on ? 1 : 0) + (hi ? 2 : 0);
  const b = $("#lightBtn"); b.classList.toggle("on", P.beam === 1); b.classList.toggle("hi", P.beam === 2);
  b.textContent = P.beam === 2 ? "🔆 High" : P.beam === 1 ? "💡 Low" : "💡 Off";
}
function toggleLights() { P.beam = (P.beam + 1) % 3; applyLights(); HUD.banner(P.beam === 2 ? "High beam" : P.beam === 1 ? "Headlights on (low beam)" : "Headlights off", 1.2); }
function toggleHaz() { P.haz = !P.haz; $("#hazBtn").classList.toggle("on", P.haz); HUD.banner(P.haz ? "Hazard lights on" : "Hazard lights off", 1.2); }
let HGLOW = null;

// =====================================================================
// GAME STATES, LOOP, AUTO-QUALITY
// =====================================================================
let state = "menu", last = 0, ACC = 0;
const STEP = 1 / 90;   // physics runs at a fixed 90 steps per second, whatever the screen speed
// ---- rear-view mirror (driver and bonnet cameras): the scene seen backwards into a small texture, shown mirrored ----
const MIR = { n: 0, rect: null };
function initMirror() {
  MIR.rt = new THREE.WebGLRenderTarget(384, 96);
  MIR.cam = new THREE.PerspectiveCamera(42, 4, 0.3, 170);
  MIR.sc = new THREE.Scene(); MIR.oc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 2);
  const tex = MIR.rt.texture; tex.repeat.set(-1, 1); tex.offset.set(1, 0);   // flip left-right like a real mirror
  const q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({ map: tex, depthTest: false, depthWrite: false })); q.position.z = -1; MIR.sc.add(q);
  addEventListener("resize", () => (MIR.rect = null));
}
function renderMirror() {
  const on = SET.mirror !== false && (state === "play" || state === "pause") && SET.cam !== "chase";
  if (document.body.classList.contains("mirror") !== on) { document.body.classList.toggle("mirror", on); MIR.rect = null; }
  if (!on || !MIR.rt) return;
  if (!MIR.rect) { const r = $("#mirror").getBoundingClientRect(); if (!r.width) return; MIR.rect = r; MIR.cam.aspect = r.width / r.height; MIR.cam.updateProjectionMatrix(); }
  if (!(TOUCH && ++MIR.n % 2)) {   // phones: refresh the mirror every second frame
    const f = F(P.a);
    MIR.cam.position.copy(V3(P.x + f[0] * 0.2, P.y + f[1] * 0.2, 1.3)); MIR.cam.lookAt(V3(P.x - f[0] * 30, P.y - f[1] * 30, 1.0));
    PM.visible = false; renderer.setRenderTarget(MIR.rt); renderer.render(scene, MIR.cam); renderer.setRenderTarget(null); PM.visible = true;
  }
  const r = MIR.rect;
  renderer.autoClear = false;
  renderer.setViewport(r.left, innerHeight - r.bottom, r.width, r.height); renderer.setScissor(r.left, innerHeight - r.bottom, r.width, r.height); renderer.setScissorTest(true);
  renderer.render(MIR.sc, MIR.oc);
  renderer.setScissorTest(false); renderer.setViewport(0, 0, innerWidth, innerHeight); renderer.autoClear = true;
}
function setQuality(l) {
  qLevel = clamp(l, 0, 3); const q = QL[qLevel];
  renderer.setPixelRatio(Math.min(devicePixelRatio || 1, q.pr));
  renderer.setSize(innerWidth, innerHeight, false);
  scene.fog.near = q.fog * 0.45; scene.fog.far = q.fog; camera.far = q.fog + 30; camera.updateProjectionMatrix();
  renderer.shadowMap.enabled = !!q.sh; if (sun) sun.castShadow = !!q.sh;
}
const FPS = { t: 0, n: 0, warm: 3, slow: 0, fast: 0, fps: 0 };
function autoQuality(dt) {
  if (SET.quality !== "auto" || state !== "play") return;
  if (FPS.warm > 0) { FPS.warm -= dt; return; }
  FPS.t += dt; FPS.n++;
  if (FPS.t < 2.5) return;
  const fps = (FPS.fps = FPS.n / FPS.t); FPS.t = FPS.n = 0;
  if ((fps < 40 && qLevel < 2) || (fps < 26 && qLevel < 3)) { if (++FPS.slow >= 2) { setQuality(qLevel + 1); FPS.slow = 0; FPS.warm = 2; } } else FPS.slow = 0;
  if (fps > 57 && qLevel > 0) { FPS.fast += 2.5; if (FPS.fast >= 20) { setQuality(qLevel - 1); FPS.fast = 0; FPS.warm = 2; } } else FPS.fast = 0;
}
function step(dt) {
  RUN.t += dt;
  if (T.accident > 0) { T.accident -= dt; if (T.accident <= 0) (FREE ? recover() : respawn()); updateAgents(dt); updateLights(dt); return; }
  if (respawnT > 0) { respawnT -= dt; if (respawnT <= 0) respawn(); }
  const prevS = physics(dt);
  updateLights(dt);
  updateAgents(dt);
  if (checkBounds(dt)) return;
  checkRules(dt, prevS);
  if (JM) checkReroute(dt);
}
function loop(t) {
  requestAnimationFrame(loop);
  const dt = Math.min(0.1, (t - last) / 1000 || 0.016); last = t;
  if (state === "play") {
    ACC += dt * (TEST.fast ? 4 : 1);
    let n = 0;
    while (ACC >= STEP && n < 24) { step(STEP); ACC -= STEP; n++; }
    if (n >= 24) ACC = 0;
    HUD.frame(); TEST.frame();
  }
  autoQuality(dt);
  if (PM) { updateCamera(dt); updateAids(dt); updateMyCar(dt); }
  renderer.render(scene, camera);
  renderMirror();
}
function startRun() {
  RUN.fines = []; RUN.mistakes = []; RUN.spd = {}; RUN.done = new Set(); RUN.doneT = {}; RUN.t = 0; RUN.over = false; RUN.cp = 0; RUN.finished = false;
  WORLD.signs.forEach((g) => (g.shown = false)); RT_.EV.forEach((e) => (e.shown = false));
  RT_.juncs.forEach((J) => { const N = J.n || J; N.light = null; N.sigL = N.sigR = false; N.minV = 99; });
  WORLD.cones.forEach((c) => (c.hit = false));
  const m4 = new THREE.Matrix4();
  WORLD.cones.forEach((c, i) => { m4.makeTranslation(c.x, 0.38, -c.y); WORLD.coneMesh.setMatrixAt(i, m4); }); WORLD.coneMesh.instanceMatrix.needsUpdate = true;
  P.belt = false; respawn(0); AG.forEach((o) => o.reset()); tfReset();
  HUD.update(); state = "play";
  if (JOBK) { jobSeed = navigator.webdriver ? 12345 : (Date.now() % 2147483646) + 1; /* automated tests repeat the same jobs */ Object.assign(JOB, { stage: "pickup", done: 0, comfort: 100, roughT: 0 }); TARGET = randomSpot(P.x, P.y); setRoute({ e: NET.spawn.e, dir: NET.spawn.dir, s: NET.spawn.s }); jobMarker(); }
  if (JM) HUD.banner(JM.name + ": " + JM.brief + " Fasten your seat belt.", 6);
  else if (FREE) HUD.banner("Free drive in Jeddah: go anywhere. Fasten your seat belt. Fines still count!", 5);
  document.body.dataset.state = "play";
  FPS.warm = 3;
}
// ---- taxi / delivery jobs: arrive in the green box, the next target appears; passenger comfort is scored
const JOB = { stage: "pickup", done: 0, total: 0, comfort: 100, roughT: 0, marker: null, ped: null };
function jobMarker() {
  if (!JOB.marker) {
    JOB.marker = new THREE.Group();
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(2.4, 2.4, 2.2, 24, 1, true), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.35, side: THREE.DoubleSide, depthWrite: false }));
    ring.position.y = 1.1; JOB.marker.add(ring);
    const pad = new THREE.Mesh(new THREE.CircleGeometry(2.4, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.45, depthWrite: false })); pad.position.y = 0.06; JOB.marker.add(pad);
    scene.add(JOB.marker);
    JOB.ped = pedMesh(0x2c62b8); scene.add(JOB.ped);
  }
  const p = pointAt(WORLD.finish.s, 0); JOB.marker.position.copy(V3(p.x, p.y, 0));
  const r = RT(p.a), side = p.p.hw - p.p.off + 2.6;
  place(JOB.ped, p.x + r[0] * side, p.y + r[1] * side, p.a - Math.PI / 2);
  JOB.ped.visible = JOBK === "taxi" && JOB.stage === "pickup";
}
function jobNew() {
  TARGET = randomSpot(P.x, P.y);
  setRoute({ e: NP.e || NET.spawn.e, dir: NP.dir || 1, s: NP.e ? NP.s : NET.spawn.s });
  jobMarker();
}
function jobArrive() {
  if (JOBK === "taxi") {
    if (JOB.stage === "pickup") { JOB.stage = "drop"; HUD.banner("Passenger in 🙂 Drive smoothly to the green marker.", 3); vibrate(30); jobNew(); return; }
    JOB.done++; JOB.stage = "pickup";
    if (JOB.done >= 3) { finishRun(); return; }
    HUD.banner(`Passenger dropped off (${JOB.done}/3). Next pickup on the map.`, 3); jobNew();
  } else {
    JOB.done++;
    if (JOB.done >= 5) { finishRun(); return; }
    HUD.banner(JOB.done === 4 ? "Last parcel delivered. Back to the depot." : `Parcel delivered (${JOB.done}/4). Next address on the GPS.`, 3); jobNew();
  }
}
function jobComfort(dt) {   // passenger / fragile parcel aboard: hard braking, hard acceleration or sharp turns cost comfort
  const aboard = JOBK === "delivery" || JOB.stage === "drop";
  JOB.roughT -= dt;
  if (!aboard || JOB.roughT > 0) return;
  const rough = FEEL.lon < -4.0 ? "hard braking" : FEEL.lon > 2.9 ? "hard acceleration" : Math.abs(FEEL.lat) > 4.2 ? "a sharp turn" : null;
  if (rough) { JOB.comfort = Math.max(0, JOB.comfort - 8); JOB.roughT = 1.5; HUD.mistake({ en: JOBK === "taxi" ? "Passenger: that was rough!" : "Careful, fragile parcels!", tip: "Too much " + rough + ". Comfort " + JOB.comfort + "%" }); }
}
function finishRun() {
  RUN.finished = true; RUN.over = true; state = "result"; document.body.dataset.state = "result";
  const mn = RUN.fines.reduce((a, f) => a + f.min, 0), mx = RUN.fines.reduce((a, f) => a + f.max, 0);
  const perfect = !RUN.fines.length && !RUN.mistakes.length;
  let stars = perfect ? 3 : !RUN.fines.length ? 2 : 1;   // 3 = no fines, no mistakes; 2 = no fines; 1 = finished
  if (JOBK) stars = RUN.fines.length ? 1 : JOB.comfort >= 90 ? 3 : JOB.comfort >= 70 ? 2 : 1;
  $("#resStars").textContent = "★".repeat(stars) + "☆".repeat(3 - stars);
  $("#resHead").textContent = perfect ? "Perfect drive!" : RUN.fines.length ? (FREE ? "Drive finished — with fines" : "Mission complete — with fines") : "Zero fines!";
  $("#resSum").textContent = mn ? `SAR ${fmt(mn)}${mx > mn ? " – " + fmt(mx) : ""}` : "SAR 0";
  $("#resSum").classList.toggle("bad", mn > 0);
  const m = Math.floor(RUN.t / 60), s = Math.round(RUN.t % 60);
  $("#resTime").textContent = `Time ${m}:${String(s).padStart(2, "0")} · ${RUN.fines.length} fine${RUN.fines.length === 1 ? "" : "s"} · ${RUN.mistakes.length} mistake${RUN.mistakes.length === 1 ? "" : "s"}`;
  const ul = $("#resList"); ul.innerHTML = "";
  RUN.fines.forEach((f) => { const li = document.createElement("li"); li.className = "f"; li.textContent = `${f.en} — SAR ${fmt(f.min)}${f.max > f.min ? "–" + fmt(f.max) : ""}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  RUN.mistakes.forEach((f) => { const li = document.createElement("li"); li.textContent = `${f.en}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  if (perfect) { const li = document.createElement("li"); li.textContent = "Not a single mistake. That's the habit you want."; ul.appendChild(li); }
  if (JOBK) { const li = document.createElement("li"); li.textContent = `${JOBK === "taxi" ? "Passenger" : "Parcel"} comfort: ${JOB.comfort}%`; ul.prepend(li); $("#resHead").textContent = JOBK === "taxi" ? "Shift complete" : "All parcels delivered"; }
}
function togglePause() {
  if (state === "play") { hornAudio(false); state = "pause"; document.body.dataset.state = "pause"; for (const k in IN) IN[k] = 0; KB.gas = KB.brake = 0; }
  else if (state === "pause") { state = "play"; document.body.dataset.state = "play"; }
}
document.addEventListener("visibilitychange", () => { if (document.hidden && state === "play") togglePause(); });

// =====================================================================
// TEST MODE & AUTOPILOT  (hidden: press ` or open the page with #test)
// =====================================================================
const TEST = {
  on: false, fast: false,
  toggle() { this.on = !this.on; $("#test").hidden = !this.on; if (this.on) this.fill(); },
  fill() {
    const sel = $("#tJump"); sel.innerHTML = "";
    RT_.cps.forEach((c, i) => { const o = document.createElement("option"); o.value = i; o.textContent = `${i}: ${Math.round(c)} m ${pieceName(c + 3)}`; sel.appendChild(o); });
  },
  frame() {
    if (!this.on) return;
    const p = R[P.loc.i];
    $("#tInfo").textContent = `s ${P.s.toFixed(1)} / ${RT_.total.toFixed(0)}  d ${P.d.toFixed(2)} [${p.dmin.toFixed(1)}, ${p.dmax.toFixed(1)}]  ${p.kind}  dist ${P.loc.dist.toFixed(1)}\n` +
      `net ${NP.node ? NP.node.kind + NP.node.nid : "road" + (NP.e ? NP.e.id : "-") + (NP.dir > 0 ? "+" : "-")} dl ${NP.dl.toFixed(2)}  v ${(P.v * 3.6).toFixed(0)} lim ${NP.lim}  dot ${P.dot.toFixed(2)}  cp ${RUN.cp}  q ${qLevel} fps ${FPS.fps.toFixed(0)}  auto ${AUTO} god ${RUN.god}`;
  },
};
$("#tAuto").onclick = () => { AUTO = !AUTO; if (AUTO) P.belt = true; };
$("#tGod").onclick = () => { RUN.god = !RUN.god; };
$("#tFast").onclick = () => { TEST.fast = !TEST.fast; };
$("#tGo").onclick = () => { RUN.cp = +$("#tJump").value; respawn(RUN.cp); };
$("#tQ").onclick = () => { SET.quality = String((qLevel + 1) % 4); setQuality(+SET.quality); };

// autopilot: drives the route by the rules — used to test the mission
const AP = { waitStop: 0, skip: new Set() };
function autopilot(dt) {
  const L = P.loc, p = R[L.i], kmh = P.v * 3.6;
  let target = p.limit - 6 + (AP.skip.has("speed") ? 32 : 0);
  // look ahead for curvature
  for (let k = 5; k < 60; k += 5) {
    const q = sampleAt(P.s + k), dA = Math.abs(wrapA(q.ta - p.ta));
    if (dA > 0.05) target = Math.min(target, Math.max(16, 3.6 * Math.sqrt((2.6 * k) / (dA + 0.01)) ));
    const lim = q.limit - 6 + (AP.skip.has("speed") ? 32 : 0); if (lim < target && k < 45) target = Math.min(target, lim + k * 0.6);
  }
  const stopAt = (x, why) => { const dd = x - P.s; if (dd > -0.5 && dd < 60) target = Math.min(target, dd < 1.2 ? 0 : Math.max(0, Math.sqrt(2 * 3.2 * Math.max(0, dd - 1.2)) * 3.6)); };
  RT_.juncs.forEach((J) => {
    const N = J.n || J;   // Jeddah routes wrap the junction node
    if (!AP.skip.has("stop") && J.control === "stop" && (N.minV ?? 99) > 1 && P.s < J.stopS) stopAt(J.stopS, "stop");
    if (!AP.skip.has("light") && J.control === "light" && P.s < J.stopS) {
      if (N.cycle) { const st = cycleSt(N, J.inE), dd = J.stopS - P.s; if (st === "red" || (st === "amber" && dd > (P.v * P.v) / 12 + 2)) stopAt(J.stopS, "light"); }
      else if (N.light && N.light.st !== "green") stopAt(J.stopS, "light");
    }
    if (J.cross && J.control !== "light" && P.s < J.s0 && P.s > J.s0 - 15) {
      const conflict = AG.some((o) => o.role === "cross" && o.J === J && o.active && o.p > -30 && o.p < J.B + 2.5 && (o.v > 1 || o.p > -J.B - 1));   // a car already waiting for us is no conflict
      if (conflict && !AP.skip.has("gw")) stopAt(J.s0 - 0.5, "gw");
    }
    if (!AP.skip.has("sig") && J.turn !== "S" && P.s > J.s0 - 45 && P.s < J.s0) P.ind = J.turn === "R" ? 1 : -1;
  });
  RT_.rings.forEach((G) => {
    if (P.s < G.sIn && P.s > G.sIn - 25) {
      const thE = G.thN ?? -Math.PI / 2, GN = G.n || G;
      const conflict = AG.some((o) => o.role === "ring" && o.G === GN && (() => { const dl = wrapA(thE - o.th); return dl > -0.45 && dl < 1.25; })());
      if (conflict && !AP.skip.has("ring")) stopAt(G.sIn - 2, "ring");
    }
    if (!AP.skip.has("sig") && P.s > G.sSig + 1 && P.s < G.sOut) P.ind = 1;
  });
  WORLD.crossings.forEach((c) => { const w = AG.find((o) => o.role === "walker" && o.c === c); if (!AP.skip.has("ped") && w && (w.st === "walk") && P.s < c.s - 1.5) stopAt(c.s - 4, "ped"); });
  WORLD.bumps.forEach((b) => { if (P.s < b.s && b.s - P.s < 40) target = Math.min(target, 18 + (b.s - P.s) * 0.8); });
  AG.forEach((o) => {
    if (o.role === "camel" && o.st === "walk" && o.e.s > P.s) stopAt(o.e.s - 14, "camel");
    if (o.role === "truck" && o.st === "go") { const gap = o.ts - P.s - 8; if (gap > -2 && gap < 70) target = Math.min(target, Math.max(0, (o.v * 3.6) - 2 + (gap - 18) * 1.5)); }
  });
  if (WORLD.finish && P.s > WORLD.finish.s - 70) stopAt(WORLD.finish.s, "fin");
  if (FREE && NP.e && !NP.node) {   // zebra crossings and speed bumps on the road ahead
    for (const c of NP.e.crossings || []) { const d = (c.s - NP.s) * NP.dir; if (d > 0 && d < 45 && c.walker && c.walker.onRoad() && !AP.skip.has("ped")) stopAt(P.s + d - 3.5, "ped"); }
    for (const b of NP.e.bumps || []) { const d = (b.s - NP.s) * NP.dir; if (d > -1 && d < 40) target = Math.min(target, 18 + d * 0.8); }
  }
  if (TF.on && TF.V) {   // network traffic: keep distance, give way, wait for oncoming before turning left
    const me = TF.V.find((o) => o.isPlayer);
    const { g } = tfGap(me, TF.V, P.x, P.y, P.a);
    if (g < 45) target = Math.min(target, Math.max(0, (g - 3) * 2.4));
    const ap = approachOf();
    if (ap && ap.dn < 18) {
      const n = ap.n, ctl = n.kind === "ring" ? "ring" : n.ctl[ap.e.id] || "prio";
      const W = RT_.juncs.find((q) => q.n === n && q.inE === ap.e);
      const minorGo = ctl === "none" || ctl === "ring" || (ctl === "stop" && (n.minV ?? 99) <= 1);
      if (minorGo && tfPrioConflict(n, ap.e, me, TF.V)) stopAt(P.s + ap.dn - 1.6, "tf");
      if (W && W.turn === "L" && (ctl === "light" || ctl === "prio") && ap.dn < 8 && tfOncoming(n, ap.e, me, TF.V)) stopAt(P.s + ap.dn - 1.6, "tf");
      if ((ctl === "light" || ctl === "prio") && ap.dn < 14 && boxBusy(n, ap.e, me, TF.V)) stopAt(P.s + ap.dn - 1.6, "tf");
      if (ctl === "stop" && (n.minV ?? 99) > 1 && ap.dn > 0.9 && !AP.skip.has("stop")) stopAt(P.s + ap.dn - 1.6, "stop");
      if (ctl === "light" && n.cycle && ap.dn > 0.6 && !AP.skip.has("light")) { const st = cycleSt(n, ap.e), rem = 15 - cyclePhase(n, ap.e);
        // on amber only go if you can't stop AND you'll be over the line before it turns red (slow creeping in a queue must stop)
        if (st === "red" || (st === "amber" && (ap.dn > (P.v * P.v) / 12 + 2 || ap.dn / Math.max(Math.abs(P.v), 0.5) > rem - 0.4))) stopAt(Math.max(P.s + 0.2, P.s + ap.dn - 1.6), "light"); }
    }
    // already in the roundabout's entry stub, not yet on the circle: keep checking the ring
    if (NP.node && NP.node.kind === "ring" && NP.from && Math.hypot(P.x - NP.node.cx, P.y - NP.node.cy) > NP.node.Ro + 0.8) {
      const G = RT_.rings.find((q) => q.n === NP.node && q.inE === NP.from);
      if (G && tfPrioConflict(NP.node, NP.from, me, TF.V)) stopAt(G.sIn - 2, "tf");
    }
  }
  // works lane
  let wantD = 0;
  if (zoneAt(P.s + 25, "works")) wantD = -LANE;
  // changing lanes: if a car is alongside in the lane you want, keep your lane and let it pass first
  AP.blocked = 0;
  if (TF.on && TF.V) {
    const q = pointAt(P.s + 22, 0), r = RT(P.a), lat = (q.x - P.x) * r[0] + (q.y - P.y) * r[1];
    if (Math.abs(lat) > 0.9 && p.kind === "road" && !NP.node && Math.abs(wrapA(q.a - pointAt(P.s, 0).a)) < 0.08) {   // lane changes on straight road only (not while turning)
      const f = F(P.a), side = Math.sign(lat);
      const beside = TF.V.find((o) => { if (o.isPlayer) return false; const dx = o.x - P.x, dy = o.y - P.y, al = dx * f[0] + dy * f[1], la = (dx * r[0] + dy * r[1]) * side; return la > 1.2 && la < 5.5 && al > -9 && al < 7; });
      if (beside) {
        const r0 = pointAt(P.s, 0), look = 6 + Math.abs(P.v) * 0.55, r1 = pointAt(P.s + look, 0), rr = RT(r0.a);
        wantD = P.d - ((r1.x - r0.x) * rr[0] + (r1.y - r0.y) * rr[1]);   // hold the current lane for now
        target = Math.min(target, Math.max(10, (beside.v || 0) * 3.6 - 12)); AP.blocked = side;
      }
    }
  }
  // signal before a lane change (route lanes or road works), cancel when done; straight road only
  {
    const q = pointAt(P.s + 25, wantD), q0 = pointAt(P.s, wantD), r = RT(P.a);
    const lat = (q.x - P.x) * r[0] + (q.y - P.y) * r[1], straight = Math.abs(wrapA(q.a - q0.a)) < 0.06 && p.kind === "road";
    if (AP.blocked && !AP.skip.has("sig")) { P.ind = AP.blocked; AP.laneSig = true; }   // keep signalling while waiting for a gap
    else if (straight && Math.abs(lat) > 1.2 && !AP.skip.has("sig")) { P.ind = lat > 0 ? 1 : -1; AP.laneSig = true; }
    else if (AP.laneSig && straight && Math.abs(lat) < 0.5) { AP.laneSig = false; const ap = approachOf(); if (!ap || ap.dn > 45) P.ind = 0; }
  }
  // steering: pure pursuit
  const look = 6 + Math.abs(P.v) * 0.55;
  const tp = pointAt(P.s + look, wantD);
  const ang = wrapA(Math.atan2(tp.x - P.x, tp.y - P.y) - P.a);
  const curv = (2 * Math.sin(ang)) / look;
  const av = Math.max(1, Math.abs(P.v));
  const yaw = av * curv, gain = STEER_GAIN(av);
  const steer = clamp(yaw / gain, -1, 1);
  const gas = kmh < target - 1.5, brake = kmh > target + 3 || (target === 0 && kmh > 0.3);
  if (JOBK) {   // passengers / fragile parcels: gentle pedals
    return { gas: gas ? clamp((target - kmh) / 25, 0.15, 0.7) : 0, brake: brake ? clamp((kmh - target) / 18 + (target === 0 ? 0.25 : 0), 0.15, 0.6) : 0, steer: clamp(yaw / gain, -1, 1) };
  }
  return { gas: gas ? 1 : 0, brake: brake ? 1 : 0, steer };
}

// =====================================================================
// BOOT
// =====================================================================
function boot() {
  renderer = new THREE.WebGLRenderer({ canvas, antialias: !TOUCH && qLevel === 0, powerPreference: "high-performance" });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  scene = new THREE.Scene();
  scene.background = new THREE.Color(0xd9ecf7);
  scene.fog = new THREE.Fog(0xd9ecf7, 200, 450);
  camera = new THREE.PerspectiveCamera(62, innerWidth / innerHeight, 0.3, 400);
  HEMI = new THREE.HemisphereLight(0xffffff, 0xc9a877, 1.05); scene.add(HEMI);
  sun = new THREE.DirectionalLight(0xfff4e0, 1.65); sun.position.set(80, 140, 60); scene.add(sun); scene.add(sun.target);
  sun.shadow.mapSize.set(1024, 1024); Object.assign(sun.shadow.camera, { left: -70, right: 70, top: 70, bottom: -70, near: 10, far: 400 }); sun.shadow.bias = -0.0008;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  // sky: a big dome, deep blue above fading to a warm haze at the horizon
  const sky = new THREE.SphereGeometry(250, 24, 12), cols = [], top = new THREE.Color(0x3f8fd8), hor = new THREE.Color(0xd9ecf7);
  for (let i = 0; i < sky.attributes.position.count; i++) { const y = sky.attributes.position.getY(i) / 250; const c = hor.clone().lerp(top, clamp(y * 2.2, 0, 1)); cols.push(c.r, c.g, c.b); }
  sky.setAttribute("color", new THREE.Float32BufferAttribute(cols, 3));
  SKY = new THREE.Mesh(sky, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide, fog: false, depthWrite: false, depthTest: false })); SKY.renderOrder = -1; scene.add(SKY);
  initMats(); initGeo(); buildWorld(); buildPlayer(); makeAgents(); initMirror(); initAids();
  // your headlights: one spotlight from the front of the car
  HEAD = new THREE.SpotLight(0xfff3d6, 60, 90, 0.55, 0.45, 1.2); HEAD.position.set(0, 0.8, -1.8); HEAD.target.position.set(0, 0, -20); PM.add(HEAD); PM.add(HEAD.target);
  // glow around your headlamps (bigger on high beam)
  { const gt = canvasTex(64, 64, (c) => { const g = c.createRadialGradient(32, 32, 1, 32, 32, 31); g.addColorStop(0, "rgba(255,250,235,1)"); g.addColorStop(0.25, "rgba(255,240,200,.55)"); g.addColorStop(1, "rgba(255,230,180,0)"); c.fillStyle = g; c.fillRect(0, 0, 64, 64); });
    HGLOW = [];
    PM.traverse((o) => { if (o.isMesh && o.material === PM.userData.headMat) { const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: gt, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false })); sp.position.copy(o.position); sp.position.z -= 0.06; sp.scale.setScalar(1.5); sp.visible = false; PM.add(sp); HGLOW.push(sp); } }); }
  buildMyCar();
  applyTime();
  setQuality(qLevel); applyCam();
  addEventListener("resize", () => { renderer.setSize(innerWidth, innerHeight, false); camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); });
  respawn(0); updateCamera(0.016);
  document.body.dataset.state = "menu"; document.body.classList.toggle("touch", TOUCH);
  $("#loading").hidden = true;
  requestAnimationFrame(loop);
  if (location.hash === "#test") TEST.toggle();
  if (/-go/.test(location.hash)) { history.replaceState(null, "", location.pathname); startRun(); }
}
// menu buttons: the two modes build different worlds, so switching mode reloads the page and starts straight away
function chooseMode(m) {
  if (m === MODE || (m === "mission" && !FREE && !JM)) { startRun(); tryFull(); return; }
  try { localStorage.setItem("sdz.mode", m); } catch (e) {}
  location.hash = m + "-go"; location.reload();
}
$("#startBtn").onclick = () => { document.body.dataset.state = "missions"; state = "missions"; };
$("#mBack").onclick = () => { document.body.dataset.state = "menu"; state = "menu"; };
(() => {   // mission list: the Training route first, the jobs, then the Jeddah missions
  const list = [{ m: "mission", name: "Training route", sub: "Town, highway & desert · checkpoints" },
    { m: "taxi", name: "🚕 Taxi shift (Jeddah)", sub: "3 random passengers · smooth driving scores comfort" },
    { m: "delivery", name: "📦 Delivery run (Jeddah)", sub: "4 fragile parcels and back to the depot" }]
    .concat(((window.JEDDAH && window.JEDDAH.missions) || []).map((q, i) => ({ m: "jm:" + i, name: "Jeddah · " + q.name, sub: q.level + " · " + q.brief })));
  list.forEach((q) => {
    const b = document.createElement("button"); b.className = "mlist" + (q.m === MODE ? " cur" : "");
    b.innerHTML = "<b></b><small></small>"; b.querySelector("b").textContent = q.name; b.querySelector("small").textContent = q.sub;
    b.onclick = () => chooseMode(q.m); $("#mList").appendChild(b);
  });
})();
$("#freeBtn").onclick = () => chooseMode("free");
// garage: pick your car and colour (saved on this device; the page reloads to build the new car)
$("#garageBtn").onclick = () => { document.body.dataset.state = "garage"; state = "garage"; };
$("#gBack").onclick = () => { document.body.dataset.state = "menu"; state = "menu"; };
(() => {
  const list = $("#gList"), cols = $("#gCols");
  const bar = (v) => `<i style="width:${Math.round(clamp(v, 0, 1) * 100)}%"></i>`;
  Object.entries(window.CARS || {}).forEach(([k, C]) => {
    const b = document.createElement("button"); b.className = "mlist" + (k === CARKEY ? " cur" : "");
    b.innerHTML = `<b></b><small></small><span class="gstats">Pull <span class="gb">${bar(C.accel / 3.4)}</span> Top <span class="gb">${bar((C.top - 140) / 60)}</span> Brakes <span class="gb">${bar((C.brake - 7) / 3)}</span> Turning <span class="gb">${bar((C.steer - 0.7) / 0.5)}</span> Size <span class="gb">${bar((C.len - 3.8) / 1.6)}</span></span>`;
    b.querySelector("b").textContent = C.name; b.querySelector("small").textContent = C.note;
    b.onclick = () => { SET.car = k; saveSet(); location.reload(); };
    list.appendChild(b);
  });
  (window.CAR_COLORS || []).forEach((c, i) => {
    const s = document.createElement("button"); s.className = "swatch" + ((SET.color ?? 0) === i ? " cur" : ""); s.style.background = "#" + c.toString(16).padStart(6, "0");
    s.onclick = () => { SET.color = i; saveSet(); location.reload(); }; cols.appendChild(s);
  });
})();
$("#endFree").onclick = () => { finishRun(); };
if (FREE) { document.body.classList.add("free"); $("#toCp").textContent = "Put my car back on the road"; $("#restart").textContent = JM ? "Restart mission" : "Restart free drive"; }
$("#againBtn").onclick = () => startRun();
$("#resume").onclick = () => togglePause();
$("#restart").onclick = () => startRun();
$("#toCp").onclick = () => { togglePause(); FREE ? recover() : respawn(); };
$("#quit").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
$("#sCam2").onclick = () => toggleCam();
$("#homeBtn").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
const bindSet = (id, key, fmtv) => { const el = $(id); const show = () => (el.textContent = fmtv(SET[key])); show(); el.onclick = () => { SET[key] = el.dataset.next ? JSON.parse(el.dataset.next)[String(SET[key])] ?? SET[key] : !SET[key]; saveSet(); show(); if (key === "cam") applyCam(); if (key === "quality") setQuality(SET.quality === "auto" ? qLevel : +SET.quality); }; };
bindSet("#sVib", "vib", (v) => `Vibration: ${v ? "on" : "off"}`);
bindSet("#sCtl", "ctl", (v) => `Steering control: ${(v || "wheel") === "wheel" ? "wheel" : "buttons"}`);
$("#sCtl").addEventListener("click", applyCtlMode);
bindSet("#sSteer", "steer", (v) => `Steering: ${v <= 0.8 ? "gentle" : v >= 1.25 ? "sharp" : "normal"}`);
bindSet("#sCards", "cards", (v) => `Sign cards: ${v ? "on" : "off"}`);
bindSet("#sCam", "cam", (v) => `Camera: ${v === "driver" ? "driver's eye" : v === "bonnet" ? "bonnet" : "behind car"}`);
bindSet("#sSnd", "snd", (v) => `Sound: ${v === false ? "off" : "on"}`);
$("#sTime").onclick = $("#mTime").onclick = () => { SET.night = !SET.night; saveSet(); applyTime(); };
bindSet("#sAids", "aids", (v) => `Driving aids: ${v === false ? "off" : "on"} (wheel-path lines + kerb sensor)`);
bindSet("#sMir", "mirror", (v) => `Rear-view mirror: ${v === false ? "off" : "on"} (driver/bonnet view)`);
bindSet("#sQ", "quality", (v) => `Graphics: ${v === "auto" ? "auto" : ["high", "medium", "low", "lowest"][+v]}`);
function tryFull() { if (TOUCH && document.documentElement.requestFullscreen) document.documentElement.requestFullscreen().catch(() => {}); }

// headless test hooks
window.SDZ = { WORLD, AIDS, toggleLights, toggleHaz, T, tfPut, kerbDist,
  P, RUN, RT: RT_, NET, NP, JM, JOB, AG, TF, findRoute: (a, b) => findRoute(NET, a, b), start: startRun, respawn, IN, AP,
  setAuto(v) { AUTO = v; if (v) { P.belt = true; if (SET.night) { P.beam = 1; applyLights(); } } },
  // put the car on any road of the network: edge id, metres along it, metres right of the centre (in the driving direction), direction +1/-1
  place(eid, s, dl = "right", dir = 1, kmh = 0) {   // dl: metres right of the centre, or "right" / "inner" lane
    const e = NET.edges[eid], p = e.pts.reduce((b, q) => (Math.abs(q.s - s) < Math.abs(b.s - s) ? q : b), e.pts[0]);
    if (dl === "right") dl = p.off; else if (dl === "inner") dl = p.off - LANE * (lanesOfPt(p) - 1);
    const h = p.a + (dir > 0 ? 0 : Math.PI), r = RT(h);
    Object.assign(P, { x: p.x + r[0] * dl, y: p.y + r[1] * dl, a: h, v: kmh / 3.6, gear: 1, steer: 0, ind: 0 });
    P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s; netReset();
    return { e: e.id, kind: e.route ? "route" : "side", lim: NP.lim };
  },
  sim(sec, dt = 1 / 60) { for (let t = 0; t < sec && state === "play"; t += dt) step(dt); return { s: P.s, fines: RUN.fines.map((f) => f.en), mistakes: RUN.mistakes.map((m) => m.en + " @" + m.where), state, v: P.v }; },
};
loadModels().then(() => { try { boot(); } catch (e) { $("#bootMsg").textContent = "Could not start 3D: " + e.message; console.error(e); } });
