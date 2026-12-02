/* =====================================================================
   SAUDI DRIVE — engine.  Data lives in level.js (map), rules.js (fines), signs.js (signs).
   Sections: utils · settings · route builder · world · agents · player · rules · HUD · input ·
             camera · loop & auto-quality · test mode & autopilot
   ===================================================================== */
import * as THREE from "three";

const LV = window.LEVEL, FINES = window.FINES, MIST = window.MISTAKES, SIGNS = window.SIGNS, SNAMES = window.SIGN_NAMES;
const $ = (s) => document.querySelector(s);
const D2R = Math.PI / 180;
const F = (a) => [Math.sin(a), Math.cos(a)];      // forward (a=0 north, + clockwise)
const RT = (a) => [Math.cos(a), -Math.sin(a)];    // right
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const wrapA = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const V3 = (x, y, h = 0) => new THREE.Vector3(x, h, -y);
const fmt = (n) => n.toLocaleString("en-US");
const TYPES = { city: { hw: 3.5, off: 1.75 }, rural: { hw: 3.5, off: 1.75 }, highway: { hw: 7, off: 5.25 } };
const RING = { Ro: 17, Ri: 8.5, Rl: 12.75, ST: 8 };

// ---------------- settings (remembered on this device) ----------------
const SET = Object.assign({ ctl: "wheel", cam: "chase", vib: true, cards: true, quality: "auto", steer: 1 }, (() => {
  try { return JSON.parse(localStorage.getItem("sdz.settings") || "{}"); } catch (e) { return {}; }
})());
const saveSet = () => { try { localStorage.setItem("sdz.settings", JSON.stringify(SET)); } catch (e) {} };
const TOUCH = matchMedia("(pointer: coarse)").matches || "ontouchstart" in window;

// =====================================================================
// ROUTE BUILDER  — turns level pieces into the driving line R[] + road geometry
// =====================================================================
function chaikin(P, it) {
  for (let k = 0; k < it; k++) {
    const Q = [P[0]];
    for (let i = 0; i < P.length - 1; i++) {
      const a = P[i], b = P[i + 1];
      Q.push([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25], [a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75]);
    }
    Q.push(P[P.length - 1]); P = Q;
  }
  return P;
}

function buildRoute(L) {
  const R = [], roads = [], juncs = [], rings = [], pieceStart = [];
  let x = L.start.x, y = L.start.y, a = (L.start.a || 0) * D2R;
  let cur = { hw: 3.5, off: 1.75, type: "city" };
  const add = (px, py, o) => {
    const l = R[R.length - 1];
    if (l && Math.hypot(px - l.x, py - l.y) < 0.2) return;
    R.push(Object.assign({ x: px, y: py }, o));
  };
  L.pieces.forEach((p, pi) => {
    pieceStart[pi] = R.length;
    if (p.t === "road" || p.t === "curve") {
      const type = p.type || "city", T = TYPES[type], prev = { ...cur };
      const len = p.t === "road" ? p.len : Math.abs(p.angle) * D2R * p.r;
      const n = Math.max(1, Math.round(len));
      const seg = { pts: [], type, center: p.center || (type === "highway" ? "double" : "broken"), pi };
      const x0 = x, y0 = y, a0 = a;
      let tc = null, sg = 0;
      if (p.t === "curve") { sg = Math.sign(p.angle); const r = RT(a); tc = [x + r[0] * p.r * sg, y + r[1] * p.r * sg]; }
      for (let i = 0; i <= n; i++) {
        const dist = (i / n) * len;
        let px, py, pa;
        if (p.t === "road") { const f = F(a0); px = x0 + f[0] * dist; py = y0 + f[1] * dist; pa = a0; }
        else { pa = a0 + (sg * dist) / p.r; const r = RT(pa); px = tc[0] - r[0] * p.r * sg; py = tc[1] - r[1] * p.r * sg; }
        const k = Math.min(1, dist / 40), e = k * k * (3 - 2 * k);
        const hw = prev.hw + (T.hw - prev.hw) * e, off = prev.off + (T.off - prev.off) * e;
        seg.pts.push({ x: px, y: py, a: pa, hw });
        const r = RT(pa);
        add(px + r[0] * off, py + r[1] * off, { kind: "road", pi, hw, off, type });
      }
      roads.push(seg);
      const l = seg.pts[seg.pts.length - 1]; x = l.x; y = l.y; a = l.a;
      cur = { hw: T.hw, off: T.off, type };
    } else if (p.t === "junction") {
      const B = cur.hw + 3.5, f = F(a), r = RT(a);
      const J = { id: juncs.length, pi, cx: x + f[0] * B, cy: y + f[1] * B, a, B, hw: cur.hw, off: cur.off, type: cur.type,
        turn: p.turn, control: p.control || "none", cross: !!p.cross || p.control === "light", arms: Object.assign({}, p.arms || {}), name: p.name || "Junction" };
      const d0 = [x + r[0] * cur.off, y + r[1] * cur.off];
      if (p.turn === "S") { for (let i = 0; i <= 2 * B; i++) add(d0[0] + f[0] * i, d0[1] + f[1] * i, { kind: "jn", pi, hw: cur.hw, off: cur.off, type: cur.type, j: J }); }
      else {
        const sg = p.turn === "R" ? 1 : -1, rad = p.turn === "R" ? B - cur.off : B + cur.off;
        const tc = [d0[0] + r[0] * rad * sg, d0[1] + r[1] * rad * sg], n = Math.ceil((rad * Math.PI) / 2);
        for (let i = 0; i <= n; i++) {
          const pa = a + (sg * (Math.PI / 2) * i) / n, rr = RT(pa);
          add(tc[0] - rr[0] * rad * sg, tc[1] - rr[1] * rad * sg, { kind: "jn", pi, hw: cur.hw, off: cur.off, type: cur.type, j: J });
        }
      }
      J.exitA = a + (p.turn === "R" ? Math.PI / 2 : p.turn === "L" ? -Math.PI / 2 : 0);
      const fe = F(J.exitA); x = J.cx + fe[0] * B; y = J.cy + fe[1] * B; a = J.exitA;
      juncs.push(J);
    } else if (p.t === "roundabout") {
      const { Ro, Ri, Rl, ST } = RING, f = F(a), r = RT(a), D = Ro + ST;
      const C = [x + f[0] * D, y + f[1] * D], k = p.exit;
      const exitA = a + ((2 - k) * Math.PI) / 2, e = F(exitA), re = RT(exitA);
      const G = { id: rings.length, pi, cx: C[0], cy: C[1], a, k, exitA, Ro, Ri, Rl, ST, arms: Object.assign({}, p.arms || {}), cars: p.cars || 3, name: p.name || "Roundabout", off: cur.off, hw: cur.hw };
      const loc = (th, rad) => [C[0] + r[0] * rad * Math.cos(th) + f[0] * rad * Math.sin(th), C[1] + r[1] * rad * Math.cos(th) + f[1] * rad * Math.sin(th)];
      const A0 = [x + r[0] * cur.off, y + r[1] * cur.off], A1 = [A0[0] + f[0] * ST, A0[1] + f[1] * ST];
      const th0 = -62 * D2R, th1 = ((k - 1) * 90 - 28) * D2R;
      const P = [A0, A1];
      for (let th = th0; th < th1; th += 4 * D2R) P.push(loc(th, Rl));
      P.push(loc(th1, Rl));
      const B1 = [C[0] + e[0] * Ro + re[0] * cur.off, C[1] + e[1] * Ro + re[1] * cur.off], B2 = [B1[0] + e[0] * ST, B1[1] + e[1] * ST];
      P.push(B1, B2);
      chaikin(P, 3).forEach((q) => {
        const inRing = Math.hypot(q[0] - C[0], q[1] - C[1]) < Ro + 0.3;
        add(q[0], q[1], { kind: inRing ? "ring" : "road", pi, hw: cur.hw, off: cur.off, type: cur.type, g: G });
      });
      G.C = C; G.u = r; G.v = f; G.e = e; G.loc = loc;
      x = C[0] + e[0] * D; y = C[1] + e[1] * D; a = exitA;
      rings.push(G);
    }
  });
  // s, tangent, lateral limits
  let s = 0;
  R.forEach((p, i) => {
    if (i) s += Math.hypot(p.x - R[i - 1].x, p.y - R[i - 1].y);
    p.s = s; p.i = i;
  });
  R.forEach((p, i) => {
    const A = R[Math.max(0, i - 1)], B = R[Math.min(R.length - 1, i + 1)];
    p.ta = Math.atan2(B.x - A.x, B.y - A.y);
    if (p.kind === "ring") { p.dmin = RING.Ri - RING.Rl; p.dmax = RING.Ro - RING.Rl; }
    else { p.dmin = -p.off; p.dmax = p.hw - p.off; }
  });
  const pS = pieceStart.map((ix) => R[Math.min(ix, R.length - 1)].s);
  juncs.forEach((J) => { J.s0 = pS[J.pi]; J.s1 = pS[J.pi + 1] ?? s; J.stopS = J.s0 - 1.2; });
  rings.forEach((G) => {
    const rs = R.filter((p) => p.kind === "ring" && p.g === G);
    G.s0 = pS[G.pi]; G.sIn = rs[0].s; G.sOut = rs[rs.length - 1].s; G.s1 = pS[G.pi + 1] ?? s;
    G.sSig = G.sOut - 14;
  });
  // events, limits, zones, manoeuvres, checkpoints
  const EV = [], zones = [], limits = [], mans = [], cps = [0];
  L.pieces.forEach((p, pi) => {
    if (p.limit) limits.push({ s: pS[pi], v: p.limit });
    (p.ev || []).forEach((e) => {
      const ee = Object.assign({ s: pS[pi] + e.at, pi }, e);
      EV.push(ee);
      if (e.k === "limit") limits.push({ s: ee.s, v: e.v });
      if (e.k === "zone") zones.push({ z: e.z, s0: ee.s, s1: ee.s + e.len });
      if (e.k === "finish") mans.push({ s: ee.s, kind: "finish" });
    });
    if (p.t === "road" || p.t === "curve") cps.push(pS[pi]);
    if (p.t === "junction" || p.t === "roundabout") cps.push(Math.max(0, pS[pi] - 45));
  });
  juncs.forEach((J) => mans.push({ s: J.s0, kind: "turn", dir: J.turn, J }));
  rings.forEach((G) => mans.push({ s: G.sIn, kind: "ring", exit: G.k, G }));
  limits.sort((a, b) => a.s - b.s); mans.sort((a, b) => a.s - b.s); EV.sort((a, b) => a.s - b.s);
  let li = 0, lim = limits.length ? limits[0].v : 50;
  R.forEach((p) => { while (li < limits.length && limits[li].s <= p.s) lim = limits[li++].v; p.limit = lim; p.lz = li; });
  const cpUniq = [...new Set(cps.map((v) => Math.round(v)))].sort((a, b) => a - b);
  return { R, roads, juncs, rings, EV, zones, mans, cps: cpUniq, total: s, pS };
}

const RT_ = buildRoute(LV);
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
let renderer, scene, camera, sun;
const QL = [{ pr: 2, fog: 430, aa: true }, { pr: 1.5, fog: 330, aa: false }, { pr: 1, fog: 250, aa: false }, { pr: 0.75, fog: 190, aa: false }];
let qLevel = SET.quality === "auto" ? (TOUCH ? 2 : 0) : +SET.quality;

const MAT = {};
const lam = (c, o = {}) => new THREE.MeshLambertMaterial(Object.assign({ color: c }, o));
function initMats() {
  MAT.asphalt = lam(0x55585d, { side: THREE.DoubleSide });
  MAT.white = lam(0xf4f4f4, { side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2 });
  MAT.yellow = lam(0xf0c02c, { side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2 });
  MAT.walk = lam(0xcfc6b5, { side: THREE.DoubleSide });
  MAT.curb = lam(0x9a9a9a, { side: THREE.DoubleSide });
  MAT.island = lam(0x7aa356, { side: THREE.DoubleSide });
  MAT.sand = lam(0xe6cfa2);
  MAT.dune = lam(0xdcbf8c);
  MAT.green = lam(0x2f7d4a, { side: THREE.DoubleSide, transparent: true, opacity: 0.55, polygonOffset: true, polygonOffsetFactor: -3 });
  MAT.pole = lam(0x8f969c);
  MAT.trunk = lam(0x8a6a45);
  MAT.leaf = lam(0x3f7d3a);
  MAT.dark = lam(0x22262b);
  MAT.glass = lam(0x2a3640);
  MAT.tyre = lam(0x1b1b1b);
  MAT.cone = lam(0xff7a1a);
  MAT.bump = lam(0xf2c12e);
  MAT.signBack = lam(0x9aa0a6, { side: THREE.FrontSide });
  MAT.shadow = new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.25, depthWrite: false });
}

class MB {
  constructor() { this.p = []; this.i = []; }
  quad(a, b, c, d, h) {
    const n = this.p.length / 3;
    for (const q of [a, b, c, d]) this.p.push(q[0], q[2] ?? h, -q[1]);
    this.i.push(n, n + 1, n + 2, n, n + 2, n + 3);
  }
  mesh(mat) {
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(this.p, 3));
    g.setIndex(this.i); g.computeVertexNormals();
    const m = new THREE.Mesh(g, mat); m.matrixAutoUpdate = false; return m;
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

const WORLD = { solids: [], cones: [], bumps: [], crossings: [], lights: [], signs: [], arms: [] };
const roadPts = [];  // for building placement

function drawRoad(B, seg, opts = {}) {
  const pts = seg.pts, city = seg.type === "city", hwy = seg.type === "highway";
  ribbon(B.asphalt, pts, (p) => -p.hw, (p) => p.hw, 0.02);
  if (seg.center === "double") { ribbon(B.white, pts, -0.28, -0.12, 0.04); ribbon(B.white, pts, 0.12, 0.28, 0.04); }
  else if (seg.center === "solid") ribbon(B.white, pts, -0.08, 0.08, 0.04);
  else ribbon(B.white, pts, -0.08, 0.08, 0.04, [9, 4]);
  if (hwy) {
    ribbon(B.white, pts, (p) => -p.hw / 2 - 0.07, (p) => -p.hw / 2 + 0.07, 0.04, [9, 4]);
    ribbon(B.white, pts, (p) => p.hw / 2 - 0.07, (p) => p.hw / 2 + 0.07, 0.04, [9, 4]);
    ribbon(B.yellow, pts, (p) => -p.hw + 0.2, (p) => -p.hw + 0.35, 0.04);
    ribbon(B.yellow, pts, (p) => p.hw - 0.35, (p) => p.hw - 0.2, 0.04);
  } else if (!city) {
    ribbon(B.white, pts, (p) => -p.hw + 0.15, (p) => -p.hw + 0.3, 0.04);
    ribbon(B.white, pts, (p) => p.hw - 0.3, (p) => p.hw - 0.15, 0.04);
  }
  if (city && !opts.noWalk) {
    ribbon(B.walk, pts, (p) => p.hw, (p) => p.hw + 3, 0.15);
    ribbon(B.walk, pts, (p) => -p.hw - 3, (p) => -p.hw, 0.15);
    ribbon(B.curb, pts, (p) => p.hw, (p) => p.hw + 0.25, 0.16);
    ribbon(B.curb, pts, (p) => -p.hw - 0.25, (p) => -p.hw, 0.16);
  }
  pts.forEach((p, i) => { if (i % 4 === 0) roadPts.push({ x: p.x, y: p.y, hw: p.hw + (city ? 3 : 1) }); });
}
const straightPts = (x, y, a, len, hw) => {
  const f = F(a), out = [];
  for (let i = 0; i <= len; i += 1) out.push({ x: x + f[0] * i, y: y + f[1] * i, a, hw });
  return out;
};

function buildWorld() {
  const B = { asphalt: new MB(), white: new MB(), yellow: new MB(), walk: new MB(), curb: new MB(), island: new MB(), green: new MB(), bump: new MB() };
  RT_.roads.forEach((seg) => drawRoad(B, seg));
  // junctions
  RT_.juncs.forEach((J) => {
    const city = J.type === "city";
    B.asphalt.quad(...box2(J.cx, J.cy, J.a, -J.B, J.B, -J.B, J.B), 0.02);
    roadPts.push({ x: J.cx, y: J.cy, hw: J.B + 3 });
    // stop / give-way line on the approach
    if (J.control === "stop" || J.control === "light") B.white.quad(...box2(J.cx, J.cy, J.a, 0, J.hw, -J.B - 0.55, -J.B - 0.05), 0.045);
    if (J.control === "none") for (let u = 0.2; u < J.hw; u += 1) B.white.quad(...box2(J.cx, J.cy, J.a, u, u + 0.55, -J.B - 0.45, -J.B - 0.1), 0.045);
    // arms that are not on the route
    const dirs = { L: J.a - Math.PI / 2, S: J.a, R: J.a + Math.PI / 2 };
    J.armDirs = dirs;
    for (const k of ["L", "S", "R"]) {
      if (k === J.turn) continue;
      const rule = J.arms[k];
      if (!rule || rule === "none") continue;
      const da = dirs[k], f = F(da);
      const seg = { pts: straightPts(J.cx + f[0] * J.B, J.cy + f[1] * J.B, da, 48, J.hw), type: J.type, center: "broken" };
      drawRoad(B, seg);
      WORLD.solids.push({ x: J.cx + f[0] * (J.B + 52), y: J.cy + f[1] * (J.B + 52), a: da, w: 2 * J.hw + 10, d: 6, h: 9 });
      if (rule === "noentry") {
        const r = RT(da);
        WORLD.signs.push({ id: "r_noentry", x: J.cx + f[0] * (J.B + 1.5) - r[0] * (J.hw + 1.2), y: J.cy + f[1] * (J.B + 1.5) - r[1] * (J.hw + 1.2), face: da + Math.PI });
        WORLD.signs.push({ id: "r_noentry", x: J.cx + f[0] * (J.B + 1.5) + r[0] * (J.hw + 1.2), y: J.cy + f[1] * (J.B + 1.5) + r[1] * (J.hw + 1.2), face: da + Math.PI });
      }
    }
    // control signs / lights on the approach (right side)
    const f = F(J.a), r = RT(J.a), sx = J.cx - f[0] * (J.B + 1) + r[0] * (J.hw + 1.3), sy = J.cy - f[1] * (J.B + 1) + r[1] * (J.hw + 1.3);
    if (J.control === "stop") WORLD.signs.push({ id: "p_stop", x: sx, y: sy, face: J.a });
    if (J.control === "light") WORLD.lights.push({ J, x: sx, y: sy, a: J.a });
  });
  // roundabouts
  RT_.rings.forEach((G) => {
    const { Ro, Ri, ST } = RING, n = 56;
    for (let i = 0; i < n; i++) {
      const t0 = (i / n) * 2 * Math.PI, t1 = ((i + 1) / n) * 2 * Math.PI;
      const P = (t, rad) => G.loc(t, rad);
      B.asphalt.quad(P(t0, Ri), P(t0, Ro), P(t1, Ro), P(t1, Ri), 0.02);
      B.curb.quad(P(t0, Ri - 0.35), P(t0, Ri), P(t1, Ri), P(t1, Ri - 0.35), 0.2);
      B.island.quad(P(t0, 0), P(t0, Ri - 0.35), P(t1, Ri - 0.35), P(t1, 0), 0.18);
    }
    roadPts.push({ x: G.cx, y: G.cy, hw: Ro + 4 });
    // arm directions (1 right, 2 ahead, 3 left, 0 = the way we came)
    const armA = { 0: G.a + Math.PI, 1: G.a + Math.PI / 2, 2: G.a, 3: G.a - Math.PI / 2 };
    G.armA = armA;
    for (const k of [0, 1, 2, 3]) {
      const da = armA[k], f = F(da), r = RT(da);
      const isRoute = k === 0 || k === G.k;
      const rule = isRoute ? "route" : G.arms[k];
      if (!rule || rule === "none") continue;
      const len = isRoute ? ST : 48;
      const pts = straightPts(G.cx + f[0] * Ro, G.cy + f[1] * Ro, da, len, G.hw);
      drawRoad(B, { pts, type: "city", center: "broken" });
      // give-way dashes where traffic enters (right side of an incoming road = left side of outgoing direction)
      for (let u = 0.3; u < G.hw; u += 1) B.white.quad(...box2(G.cx + f[0] * (Ro + 0.6), G.cy + f[1] * (Ro + 0.6), da, -u - 0.55, -u, -0.2, 0.25), 0.045);
      if (!isRoute) {
        WORLD.solids.push({ x: G.cx + f[0] * (Ro + 54), y: G.cy + f[1] * (Ro + 54), a: da, w: 2 * G.hw + 10, d: 6, h: 9 });
        if (rule === "noentry") {
          WORLD.signs.push({ id: "r_noentry", x: G.cx + f[0] * (Ro + 2) - r[0] * (G.hw + 1.2), y: G.cy + f[1] * (Ro + 2) - r[1] * (G.hw + 1.2), face: da + Math.PI });
        }
      }
    }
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
      B.green.quad(...box2(c.x, c.y, P.a, -1.4, 1.4, -3.2, 3.2), 0.05);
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
  const blds = [], palms = [], lamps = [], dunes = [];
  const pal = [0xe9e1d0, 0xd9c8a8, 0xf2ede3, 0xc9b28d, 0xe3d3b6, 0xbfb3a0];
  RT_.roads.forEach((seg) => {
    const pts = seg.pts;
    for (let i = 6; i < pts.length - 6; i++) {
      const p = pts[i];
      if (seg.type === "city") {
        if (i % 15 === 0) for (const sd of [-1, 1]) {
          const w = 9 + rnd() * 7, dp = 9 + rnd() * 7, h = 5 + rnd() * 14, o = p.hw + 3 + 1.2 + dp / 2;
          const r = RT(p.a), x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!nearRoad(x, y, Math.max(w, dp) * 0.5) && !blds.some((b) => Math.hypot(b.x - x, b.y - y) < (Math.max(b.w, b.d) + Math.max(w, dp)) * 0.5))
            blds.push({ x, y, a: p.a, w, d: dp, h, c: pal[(rnd() * pal.length) | 0] });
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
  });
  WORLD.solids.forEach((s) => blds.push({ x: s.x, y: s.y, a: s.a, w: s.w, d: s.d, h: s.h, c: 0xd9c8a8 }));
  RT_.rings.forEach((G) => { for (let i = 0; i < 5; i++) { const t = (i / 5) * 6.283; palms.push({ x: G.cx + Math.cos(t) * 4.5, y: G.cy + Math.sin(t) * 4.5, s: 1.1 }); } });
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), col = new THREE.Color();
  // buildings
  const bm = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1), lam(0xffffff), blds.length);
  blds.forEach((b, i) => {
    q.setFromAxisAngle(up, -b.a); sc.set(b.w, b.h, b.d);
    m4.compose(V3(b.x, b.y, b.h / 2), q, sc); bm.setMatrixAt(i, m4); bm.setColorAt(i, col.setHex(b.c));
  });
  scene.add(bm);
  // window bands (darker strips) — one instanced box per building, slightly larger, thin
  const wm = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1), lam(0x5a6b78), blds.length);
  blds.forEach((b, i) => { q.setFromAxisAngle(up, -b.a); sc.set(b.w * 0.9, Math.min(1.1, b.h * 0.12), b.d + 0.08); m4.compose(V3(b.x, b.y, b.h * 0.62), q, sc); wm.setMatrixAt(i, m4); });
  scene.add(wm);
  // palms
  const tm = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.14, 0.22, 1, 6), MAT.trunk, palms.length);
  const cm = new THREE.InstancedMesh(new THREE.ConeGeometry(1, 1, 7), MAT.leaf, palms.length);
  palms.forEach((p, i) => {
    sc.set(1, 5.5 * p.s, 1); m4.compose(V3(p.x, p.y, 2.75 * p.s), q.identity(), sc); tm.setMatrixAt(i, m4);
    sc.set(2.2 * p.s, 1.3 * p.s, 2.2 * p.s); m4.compose(V3(p.x, p.y, 5.6 * p.s), q.setFromAxisAngle(new THREE.Vector3(1, 0, 0), Math.PI), sc); cm.setMatrixAt(i, m4);
  });
  scene.add(tm, cm);
  // street lamps
  const lp = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.09, 0.12, 9, 5), MAT.pole, lamps.length);
  const lh = new THREE.InstancedMesh(new THREE.BoxGeometry(0.35, 0.18, 1.6), MAT.pole, lamps.length);
  lamps.forEach((l, i) => {
    m4.compose(V3(l.x, l.y, 4.5), q.identity(), sc.set(1, 1, 1)); lp.setMatrixAt(i, m4);
    const r = RT(l.a); m4.compose(V3(l.x - r[0] * 0.8, l.y - r[1] * 0.8, 9), q.setFromAxisAngle(up, -l.a + Math.PI / 2), sc.set(1, 1, 1)); lh.setMatrixAt(i, m4);
  });
  scene.add(lp, lh);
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
    const J = L.J, f = F(J.a), r = RT(J.a);
    const g2 = g.clone(); g2.position.copy(V3(J.cx + f[0] * (J.B + 1) - r[0] * (J.hw + 1.3), J.cy + f[1] * (J.B + 1) - r[1] * (J.hw + 1.3), 0)); scene.add(g2);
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
  GEO.wheel = new THREE.CylinderGeometry(0.34, 0.34, 0.26, 10).rotateZ(Math.PI / 2);
  GEO.lamp = new THREE.BoxGeometry(0.32, 0.12, 0.06);
  GEO.shadow = new THREE.PlaneGeometry(2.1, 4.6).rotateX(-Math.PI / 2);
}
function carMesh(color, opts = {}) {
  const g = new THREE.Group();
  const body = new THREE.Mesh(GEO.body, lam(color)); body.position.y = 0.6; g.add(body);
  const cab = new THREE.Mesh(GEO.cabin, MAT.glass); cab.position.set(0, 1.18, 0.25); g.add(cab);
  const roof = new THREE.Mesh(new THREE.BoxGeometry(1.5, 0.06, 1.9), lam(color)); roof.position.set(0, 1.47, 0.25); g.add(roof);
  for (const [x, z] of [[-0.86, -1.4], [0.86, -1.4], [-0.86, 1.35], [0.86, 1.35]]) { const w = new THREE.Mesh(GEO.wheel, MAT.tyre); w.position.set(x, 0.34, z); g.add(w); }
  const head = new THREE.MeshBasicMaterial({ color: 0xfff6d0 }), tail = new THREE.MeshBasicMaterial({ color: 0x7a0f14 });
  for (const x of [-0.6, 0.6]) {
    const h = new THREE.Mesh(GEO.lamp, head); h.position.set(x, 0.72, -2.16); g.add(h);
    const t = new THREE.Mesh(GEO.lamp, tail); t.position.set(x, 0.75, 2.16); g.add(t);
  }
  const sh = new THREE.Mesh(GEO.shadow, MAT.shadow); sh.position.y = 0.03; g.add(sh);
  g.userData = { tail, cab, roof, body };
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
const P = { x: 0, y: 0, a: 0, v: 0, steer: 0, gear: 1, belt: false, ind: 0, indT: 0, braking: false, idx: 0, s: 0, d: 0, dot: 1, loc: null };
let PM, DASH, WHEEL, BL = [], INDL = [], REV;
function buildPlayer() {
  PM = carMesh(0xf7f7f7);
  const ind = new THREE.MeshBasicMaterial({ color: 0x5a3a10 });
  for (const [x, z, side] of [[-0.86, -2.1, -1], [0.86, -2.1, 1], [-0.86, 2.1, -1], [0.86, 2.1, 1]]) {
    const m = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.12, 0.12), ind.clone()); m.position.set(x, 0.75, z); m.userData.side = side; PM.add(m); INDL.push(m);
  }
  BL = [PM.userData.tail];
  REV = new THREE.MeshBasicMaterial({ color: 0x555555 });
  const rv = new THREE.Mesh(GEO.lamp, REV); rv.position.set(0, 0.62, 2.16); PM.add(rv);
  // driver's-eye parts (Saudi cars are left-hand drive)
  DASH = new THREE.Group();
  const dash = new THREE.Mesh(new THREE.BoxGeometry(1.72, 0.5, 0.6), MAT.dark); dash.position.set(0, 0.74, -1.05); DASH.add(dash);
  const dashTop = new THREE.Mesh(new THREE.BoxGeometry(1.72, 0.04, 0.5), lam(0x3a3f45)); dashTop.position.set(0, 1.0, -1.08); DASH.add(dashTop);
  for (const x of [-0.95, 0.95]) { const pl = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.8, 0.035), MAT.dark); pl.position.set(x, 1.38, -0.98); pl.rotation.x = -0.55; pl.rotation.z = x < 0 ? 0.25 : -0.25; DASH.add(pl); }
  WHEEL = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.022, 6, 20), MAT.dark); WHEEL.position.set(-0.38, 0.98, -0.72); WHEEL.rotation.x = -0.55; DASH.add(WHEEL);
  const spoke = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.025, 0.02), MAT.dark); WHEEL.add(spoke);
  for (const x of [-0.9, 0.9]) { const door = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.55, 1.9), MAT.dark); door.position.set(x, 0.78, -0.3); DASH.add(door); }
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
  // ring cars
  RT_.rings.forEach((G) => {
    for (let i = 0; i < G.cars; i++) {
      const m = carMesh(CAR_COLS[(i + G.id * 2) % CAR_COLS.length]); scene.add(m);
      AG.push({ kind: "car", role: "ring", G, th0: 0.4 + i * 0.8, th: 0, w: 0, mesh: m, x: 0, y: 0, a: 0,
        reset() { this.th = this.th0; this.w = 7 / RING.Rl; },
        update(dt) {
          const near = Math.hypot(P.x - G.cx, P.y - G.cy) < 230; this.mesh.visible = near; if (!near) return;
          // slow down if the player is in the ring just ahead
          let tw = 7.5 / RING.Rl;
          const pr = Math.hypot(P.x - G.cx, P.y - G.cy);
          if (pr < RING.Ro + 2) {
            const pth = Math.atan2((P.x - G.cx) * G.v[0] + (P.y - G.cy) * G.v[1], (P.x - G.cx) * G.u[0] + (P.y - G.cy) * G.u[1]);
            const ahead = wrapA(pth - this.th);
            if (ahead > 0 && ahead < 0.95) tw = ahead < 0.45 ? 0 : tw * 0.3;
          }
          for (const o of AG) if (o !== this && o.role === "ring" && o.G === G) { const ah = wrapA(o.th - this.th); if (ah > 0 && ah < 0.55) tw = Math.min(tw, 0.1); }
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
      const m = carMesh(CAR_COLS[(i * 3 + J.id) % CAR_COLS.length]); scene.add(m);
      AG.push({ kind: "car", role: "cross", J, dir: i % 2 ? -1 : 1, mesh: m, p: -999, v: 10, x: 0, y: 0, a: 0, active: false,
        reset() { this.active = false; this.mesh.visible = false; this.p = -999; },
        update(dt) {
          if (!this.active) { this.mesh.visible = false; return; }
          const u = RT(J.a), f = F(J.a), lane = -this.dir * J.off;
          let tv = 10;
          const inBox = Math.abs(P.s - J.s0 - J.B) < J.B + 1 && P.idx && R[P.idx].kind === "jn";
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
    const m = carMesh(CAR_COLS[(i * 2 + 1) % CAR_COLS.length]); scene.add(m); m.visible = false;
    AG.push({ kind: "car", role: "oncoming", mesh: m, ts: 0, v: 0, active: false, x: 0, y: 0, a: 0,
      reset() { this.active = false; this.mesh.visible = false; },
      update(dt) {
        if (!this.active) return;
        this.ts -= this.v * dt;
        const p = sampleAt(this.ts);
        if (this.ts < P.s - 40 || p.kind !== "road") { this.active = false; this.mesh.visible = false; return; }
        const dOpp = p.type === "highway" ? -p.off - 5.25 : -2 * p.off;
        const q = pointAt(this.ts, dOpp); this.x = q.x; this.y = q.y; this.a = q.a + Math.PI; place(this.mesh, q.x, q.y, this.a); this.mesh.visible = true;
      } });
  }
  AG.forEach((o) => o.reset());
}
let oncT = 3;
function updateAgents(dt) {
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
function updateLights(dt) {
  WORLD.lights.forEach((L) => {
    const J = L.J;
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
const RUN = { spd: {}, fines: [], mistakes: [], done: new Set(), t: 0, over: false, cp: 0, god: false, finished: false };
const T = { over: 0, shoulder: 0, cross: 0, left: 0, wrong: 0, nostop: 0, min: 0, accident: 0 };
const pieceName = (s) => { const p = sampleAt(s); return LV.pieces[p.pi]?.name || ""; };
function fine(key, extra = {}) {
  const once = extra.once || key;
  if (RUN.done.has(once) || RUN.over) return;
  RUN.done.add(once);
  const fz = FINES[key]; if (!fz) return;
  const rec = { key, en: extra.en || fz.en, ar: fz.ar, min: extra.min ?? fz.min, max: extra.max ?? fz.max, sign: extra.sign || fz.sign, where: pieceName(P.s) };
  if (RUN.god) return;
  RUN.fines.push(rec); HUD.fine(rec); vibrate([90, 50, 160]);
}
function mistake(key, extra = {}) {
  const once = extra.once || key;
  if (RUN.done.has(once) || RUN.over) return;
  RUN.done.add(once);
  const m = MIST[key]; if (!m || RUN.god) return;
  RUN.mistakes.push({ key, en: m.en, where: pieceName(P.s) }); HUD.mistake(m); vibrate(60);
}
function accident(what) {
  if (RUN.over || T.accident > 0) return;
  T.accident = 1.6;
  RUN.mistakes.push({ key: "accident", en: "Accident — " + what, where: pieceName(P.s) });
  HUD.mistake({ en: "Accident!", tip: what + ". Back to the last checkpoint." }, true);
  vibrate([200, 80, 200]); shake = 0.6; P.v = 0;
}
function speedTier(lim, over) {
  const tab = lim >= 140 ? window.SPEED_TABLE.B : window.SPEED_TABLE.A;
  let t = null; tab.forEach((r) => { if (over >= r.over) t = r; });
  return t;
}
function checkRules(dt, prevS) {
  const L = P.loc, p = R[L.i], s = P.s, kmh = Math.abs(P.v) * 3.6, d = P.d;
  const crossed = (x) => prevS < x && s >= x;
  // seat belt
  if (!P.belt && kmh > 5) fine("seatbelt");
  // speed
  const lim = p.limit, zk = "z" + p.lz;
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
  // lateral position (skipped when off the route near a junction: the side-road check decides there)
  const nearNode = L.dist > 5 && (RT_.juncs.some((J) => Math.hypot(P.x - J.cx, P.y - J.cy) < J.B + 62) || RT_.rings.some((G) => Math.hypot(P.x - G.cx, P.y - G.cy) < RING.Ro + 62));
  if (!nearNode && (p.kind === "road" || p.kind === "ring")) {
    const oneSide = p.dmax + 0.55;
    T.shoulder = d > oneSide ? T.shoulder + dt : 0;
    if (T.shoulder > 0.7) fine("shoulder", { once: "sh" + p.pi });
    const wall = p.kind === "ring" ? p.dmax + 4 : p.type === "city" ? p.dmax + 4.2 : p.dmax + 22;
    if (d > wall) accident(p.type === "city" ? "You hit the kerb and a wall" : "You drove off the road");
    if (p.kind === "ring" && d < p.dmin + 0.95) accident("You hit the roundabout island");
    if (p.kind === "road") {
      const fwd = P.dot > 0.3 && P.gear > 0;
      const overLine = d < p.dmin - 0.15;
      const banned = zoneAt(s, "noovertake") || (LV.pieces[p.pi] && LV.pieces[p.pi].center === "solid") || p.type === "highway";
      T.cross = fwd && overLine && banned ? T.cross + dt : 0;
      if (T.cross > 0.5) fine("overtake", { once: "ov" + p.pi });
      T.left = fwd && overLine && !banned ? T.left + dt : 0;
      if (T.left > 3) mistake("keepright", { once: "kr" + p.pi });
      const farOpp = d < p.dmin - p.hw - 4.5;
      if (farOpp && p.type === "city") accident("You hit the kerb on the other side");
    }
  }
  // wrong way / U-turn (only when facing backwards in drive)
  const facingBack = P.dot < -0.3 && P.gear > 0 && Math.abs(P.v) > 1.5;
  if (facingBack && zoneAt(s, "nouturn")) fine("uturn", { once: "ut" + p.pi });
  T.wrong = facingBack && (p.kind === "ring" || d > p.dmin + 0.3) ? T.wrong + dt : 0;
  if (T.wrong > 1.4) fine("wrongway", { once: "ww" + p.pi });
  // junctions
  RT_.juncs.forEach((J) => {
    if (s > J.s0 - 60 && s < J.s1 + 5) {
      if (s > J.stopS - 12 && s <= J.stopS + 0.5) J.minV = Math.min(J.minV ?? 99, kmh);
      if (crossed(J.stopS)) {
        if (J.control === "stop" && (J.minV ?? 99) > 1.5) fine("stop", { once: "stop" + J.id });
        if (J.control === "light" && J.light) {
          if (J.light.st === "red") fine("redlight", { once: "rl" + J.id });
          else if (J.light.st === "amber") mistake("amber", { once: "am" + J.id });
        }
      }
      if (crossed(J.s0) && J.cross && J.control !== "light") {
        const conflict = AG.some((o) => o.role === "cross" && o.J === J && o.active && o.p > -22 && o.p < J.B + 1);
        if (conflict) fine("giveway", { once: "gw" + J.id });
      }
      if (J.turn !== "S") {
        const dir = J.turn === "R" ? 1 : -1;
        if (s > J.s0 - 50 && s < J.s0 + J.B && P.ind === dir) J.sig = true;
        if (crossed(J.s0 + J.B * 0.6) && !J.sig) fine("signal", { once: "sg" + J.id, en: `No ${J.turn === "R" ? "right" : "left"} signal before turning` });
      }
    }
    // left the route into a side road?
    const dc = Math.hypot(P.x - J.cx, P.y - J.cy);
    if (dc < 60 && dc > J.B + 4 && L.dist > 6 && !T.accident) {
      let best = null, bd = -2;
      for (const k of ["L", "S", "R"]) { const f = F(J.armDirs[k]); const dd = ((P.x - J.cx) * f[0] + (P.y - J.cy) * f[1]) / dc; if (dd > bd) { bd = dd; best = k; } }
      if (best && best !== J.turn && bd > 0.8) {
        const rule = J.arms[best];
        if (rule === "noentry") { fine("noentry", { once: "ne" + J.id }); respawnSoon("No entry! Back to the checkpoint."); }
        else if (rule === "noturn") { fine("noturn", { once: "nt" + J.id }); respawnSoon("That turn is banned. Back to the checkpoint."); }
        else if (rule === "legal") { mistake("wrongturn", { once: "wt" + J.id + ":" + RUN.t.toFixed(0) }); respawnSoon("Wrong turn. Back to the checkpoint."); }
      }
    }
  });
  // roundabouts
  RT_.rings.forEach((G) => {
    if (crossed(G.sIn - 0.5)) {
      const thE = -Math.PI / 2;
      const conflict = AG.some((o) => o.role === "ring" && o.G === G && (() => { const dl = wrapA(thE - o.th); return dl > -0.2 && dl < 0.9; })());
      if (conflict) fine("ringway", { once: "rg" + G.id });
    }
    if (s > G.sSig && s < G.sOut + 2 && P.ind === 1) G.sig = true;
    if (crossed(G.sOut) && !G.sig) fine("signal", { once: "rs" + G.id, en: "No right signal when leaving the roundabout" });
    const dc = Math.hypot(P.x - G.cx, P.y - G.cy);
    if (dc > RING.Ro + 4 && dc < RING.Ro + 60 && L.dist > 6 && !T.accident) {
      let best = null, bd = -2;
      for (const k of [1, 2, 3]) { const f = F(G.armA[k]); const dd = ((P.x - G.cx) * f[0] + (P.y - G.cy) * f[1]) / dc; if (dd > bd) { bd = dd; best = k; } }
      if (best && best !== G.k && bd > 0.85) {
        const rule = G.arms[best];
        if (rule === "noentry") { fine("noentry", { once: "rne" + G.id }); respawnSoon("No entry! Back to the checkpoint."); }
        else if (rule === "legal") { mistake("wrongturn", { once: "rwt" + G.id + ":" + RUN.t.toFixed(0) }); respawnSoon(`Wrong exit — the GPS said exit ${G.k}.`); }
        else respawnSoon("No road there. Back to the checkpoint.");
      }
    }
  });
  // crossings, bumps
  WORLD.crossings.forEach((c) => {
    if (crossed(c.s - 1.5)) { const w = AG.find((o) => o.role === "walker" && o.c === c); if (w && w.onRoad()) fine("pedestrian", { once: "pd" + c.s }); }
  });
  WORLD.bumps.forEach((b) => { if (crossed(b.s)) { bump = 0.35; bumpAmp = clamp((kmh - 6) / 30, 0, 1.4); if (kmh > 30) mistake("bump", { once: "bp" + b.s }); } });
  // horn
  hornAudio(IN.horn && state === "play");
  if (IN.horn && zoneAt(s, "nohorn")) fine("horn", { once: "hn" + p.pi });
  // no stopping
  T.nostop = zoneAt(s, "nostop") && kmh < 1 ? T.nostop + dt : 0;
  if (T.nostop > 2.5) fine("nostop", { once: "ns" + Math.round(s / 50) });
  // minimum speed
  T.min = zoneAt(s, "minspeed") && kmh < 60 && kmh > 0 ? T.min + dt : 0;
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
  if (WORLD.finish && Math.abs(s - WORLD.finish.s) < 3.5 && Math.abs(d) < 1.6 && kmh < 1 && !RUN.finished) finishRun();
  // checkpoints
  RT_.cps.forEach((c, i) => { if (s >= c + 2 && i > RUN.cp && !T.accident) RUN.cp = i; });
  // indicator auto-cancel after a manoeuvre
  if (P.ind) {
    P.indT += dt;
    const doneJ = RT_.juncs.some((J) => J.turn !== "S" && crossed(J.s1 + 6));
    const doneG = RT_.rings.some((G) => crossed(G.s1 + 2));
    if (doneJ || doneG || P.indT > 30) P.ind = 0;
  }
}
let respawnT = 0, respawnMsg = "";
function respawnSoon(msg) { if (respawnT > 0) return; respawnT = 1.3; respawnMsg = msg; HUD.banner(msg, 2.2); P.v *= 0.3; }

function respawn(cpIndex = RUN.cp) {
  const s = RT_.cps[cpIndex] ?? 0, q = pointAt(s, 0);
  Object.assign(P, { x: q.x, y: q.y, a: q.a, v: 0, steer: 0, gear: 1, ind: 0 });
  P.idx = q.p.i; P.loc = locate(P.x, P.y, P.idx); P.s = P.loc.s;
  RT_.juncs.forEach((J) => { if (J.s0 > s) { J.minV = 99; J.sig = false; if (J.light) J.light = null; } });
  RT_.rings.forEach((G) => { if (G.s0 > s) G.sig = false; });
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
    const kmh = Math.abs(P.v) * 3.6, p = R[P.loc.i];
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
    $("#tWheel svg").style.transform = `rotate(${(WHL.v * 135).toFixed(1)}deg)`;
    // GPS
    const m = RT_.mans.find((q) => q.s > P.s - 4);
    let t = "Follow the road", ic = "↑", dist = "";
    if (P.dot < -0.3 && P.gear > 0) { t = "Turn around"; ic = "↺"; }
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
    // messages
    RT_.EV.forEach((e) => { if (e.k === "msg" && !e.shown && P.s > e.s) { e.shown = true; HUD.banner(e.text, 5); } });
    drawMinimap();
    // progress
    $("#prog").style.width = (clamp(P.s / (WORLD.finish ? WORLD.finish.s : RT_.total), 0, 1) * 100).toFixed(1) + "%";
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
  RT_.roads.forEach((s) => drawPts(s.pts));
  RT_.juncs.forEach((J) => { for (const k of ["L", "S", "R"]) if (J.arms[k] && J.arms[k] !== "none" && k !== J.turn) { const f = F(J.armDirs[k]); drawPts([{ x: J.cx, y: J.cy }, { x: J.cx + f[0] * 50, y: J.cy + f[1] * 50 }, { x: J.cx + f[0] * 50, y: J.cy + f[1] * 50 }, { x: J.cx + f[0] * 50, y: J.cy + f[1] * 50 }]); } });
  RT_.rings.forEach((G) => { const [a, b] = tr(G.cx, G.cy); mctx.beginPath(); mctx.arc(a, b, RING.Rl, 0, 7); mctx.stroke(); for (const k of [1, 2, 3]) if (G.arms[k] && G.arms[k] !== "none") { const f = F(G.armA[k]); drawPts([{ x: G.cx + f[0] * RING.Ro, y: G.cy + f[1] * RING.Ro }, 0, 0, { x: G.cx + f[0] * 65, y: G.cy + f[1] * 65 }].map((q) => q || { x: G.cx + f[0] * 40, y: G.cy + f[1] * 40 })); } });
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
function vibrate(p) { if (SET.vib && navigator.vibrate) try { navigator.vibrate(p); } catch (e) {} }

// =====================================================================
// INPUT
// =====================================================================
const IN = { gas: 0, brake: 0, left: 0, right: 0, horn: 0 };
const WHL = { id: null, v: 0, a0: 0, base: 0 };   // on-screen steering wheel (Dr. Driving style)
let AUTO = false;
const KEYS = { KeyH: "horn", ArrowUp: "gas", KeyW: "gas", ArrowDown: "brake", KeyS: "brake", ArrowLeft: "left", KeyA: "left", ArrowRight: "right", KeyD: "right" };
addEventListener("keydown", (e) => {
  if (e.repeat) return;
  if (KEYS[e.code]) { IN[KEYS[e.code]] = 1; e.preventDefault(); }
  if (e.code === "KeyR") toggleGear();
  if (e.code === "KeyQ" || e.code === "KeyZ") toggleInd(-1);
  if (e.code === "KeyE" || e.code === "KeyX") toggleInd(1);
  if (e.code === "KeyB") toggleBelt();
  if (e.code === "KeyC") toggleCam();
  if (e.code === "KeyK" && state === "play") respawn();
  if (e.code === "Escape" || e.code === "KeyP") togglePause();
  if (e.code === "Backquote") TEST.toggle();
});
addEventListener("keyup", (e) => { if (KEYS[e.code]) IN[KEYS[e.code]] = 0; });
addEventListener("blur", () => { for (const k in IN) IN[k] = 0; if (typeof ptrs !== "undefined") ptrs.clear(); });
// Touch controls: one invisible layer catches every finger and picks the nearest control,
// with a generous margin, so fingers don't have to land exactly on a button and can slide between buttons.
const CTL = [
  { id: "#tWheel", k: "wheel" }, { id: "#hornBtn", k: "horn" }, { id: "#tLeft", k: "left" }, { id: "#tRight", k: "right" }, { id: "#tGas", k: "gas" }, { id: "#tBrake", k: "brake" },
  { id: "#gearBtn", tap: () => toggleGear() }, { id: "#bL", tap: () => toggleInd(-1) }, { id: "#bR", tap: () => toggleInd(1) },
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
function refreshHeld() {
  IN.gas = IN.brake = IN.left = IN.right = IN.horn = 0;
  for (const c of ptrs.values()) if (c.k !== "wheel") IN[c.k] = 1;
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
  if (c.k === "wheel") { const r = c.node.getBoundingClientRect(); WHL.id = e.pointerId; WHL.cx = r.left + r.width / 2; WHL.cy = r.top + r.height / 2; WHL.r = r.width / 2; WHL.x0 = e.clientX; WHL.a0 = Math.atan2(e.clientY - WHL.cy, e.clientX - WHL.cx); WHL.base = WHL.v; try { layer.setPointerCapture(e.pointerId); } catch (x) {} vibrate(6); return; }
  if (c.tap) { c.tap(); vibrate(10); c.node.classList.add("on"); setTimeout(() => c.node.classList.remove("on"), 150); return; }
  ptrs.set(e.pointerId, c); try { layer.setPointerCapture(e.pointerId); } catch (x) {}
  vibrate(8); refreshHeld();
});
layer.addEventListener("pointermove", (e) => {
  if (state === "edit") { if (EDIT.drag && EDIT.drag.id === e.pointerId) placeCtl(EDIT.drag.c, e.clientX / innerWidth, e.clientY / innerHeight); return; }
  if (lookMove(e)) return;
  if (WHL.id === e.pointerId) {
    // turn the wheel: angle around its centre (or sideways drag near the centre), full lock = 135°
    const dx = e.clientX - WHL.cx, dy = e.clientY - WHL.cy, near = Math.hypot(dx, dy) < WHL.r * 0.35;
    let v;
    if (near) v = WHL.base + (e.clientX - WHL.x0) / (WHL.r * 1.3);
    else { let da = Math.atan2(dy, dx) - WHL.a0; da = wrapA(da); v = WHL.base + da / (Math.PI * 0.75); }
    WHL.v = clamp(v, -1, 1);
    return;
  }
  if (!ptrs.has(e.pointerId)) return;
  const c = hitCtl(e.clientX, e.clientY, true);
  if (c && c !== ptrs.get(e.pointerId)) { ptrs.set(e.pointerId, c); vibrate(5); refreshHeld(); }
});
const lift = (e) => {
  if (EDIT.drag && EDIT.drag.id === e.pointerId) { const c = EDIT.drag.c; EDIT.drag = null; saveLayout(); return; }
  if (lookEnd(e)) return;
  if (WHL.id === e.pointerId) { WHL.id = null; return; }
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
tap("#beltBtn", () => toggleBelt()); tap("#camBtn", () => toggleCam()); tap("#pauseBtn", () => togglePause());
function toggleGear() {
  if (Math.abs(P.v) > 0.6) { HUD.banner("Stop first, then change gear", 1.6); return; }
  P.gear = -P.gear;
}
function toggleInd(d) { P.ind = P.ind === d ? 0 : d; P.indT = 0; }
function toggleBelt() { P.belt = !P.belt; HUD.banner(P.belt ? "Seat belt on ✓" : "Seat belt off", 1.4); }
function toggleCam() { SET.cam = SET.cam === "chase" ? "driver" : "chase"; saveSet(); applyCam(); }

// =====================================================================
// PHYSICS
// =====================================================================
let shake = 0, bump = 0, bumpAmp = 1;
// how fast the car turns at a given speed (m/s): strong at low speed, calmer on the highway
const STEER_GAIN = (av) => 2.0 * clamp(av / 1.5, 0, 1) / (1 + av * 0.075);
function physics(dt) {
  if (!WHL.id && WHL.v !== 0) { WHL.v *= Math.exp(-9 * dt); if (Math.abs(WHL.v) < 0.01) WHL.v = 0; }   // wheel springs back
  const digital = (IN.right - IN.left) * SET.steer;
  const ctl = AUTO ? autopilot(dt) : { gas: IN.gas, brake: IN.brake, steer: digital || WHL.v * SET.steer };
  const target = clamp(ctl.steer, -1, 1);
  P.steer += (target - P.steer) * (1 - Math.exp(-(target === 0 ? 14 : 11) * dt));
  let v = P.v;
  if (ctl.brake) { const b = 17 * dt; v = Math.abs(v) <= b ? 0 : v - Math.sign(v) * b; }
  else if (ctl.gas) {
    if (P.gear > 0) { if (v < 0) v = Math.min(0, v + 9 * dt); else v += 5.2 * (1 - v / 45) * dt; }
    else { if (v > 0) v = Math.max(0, v - 9 * dt); else v = Math.max(-5, v - 2.4 * dt); }
  } else {
    const drag = (1.3 + 0.0012 * v * v) * dt; v = Math.abs(v) <= drag ? 0 : v - Math.sign(v) * drag;
  }
  P.v = v; P.braking = !!ctl.brake;
  const av = Math.abs(v);
  const yawRate = P.steer * STEER_GAIN(av) * Math.sign(v || 1);
  P.a = wrapA(P.a + yawRate * dt);
  const f = F(P.a); P.x += f[0] * v * dt; P.y += f[1] * v * dt;
  P.loc = locate(P.x, P.y, P.idx); P.idx = P.loc.i;
  const prevS = P.s; P.s = P.loc.s; P.d = P.loc.d;
  P.dot = Math.cos(P.a - R[P.loc.i].ta);
  return prevS;
}

// =====================================================================
// CAMERA
// =====================================================================
const camPos = new THREE.Vector3(), camLook = new THREE.Vector3();
function applyCam() {
  const drv = SET.cam === "driver";
  if (!PM) return;
  PM.userData.cab.visible = !drv; PM.userData.roof.visible = !drv; DASH.visible = drv;
  camera.fov = drv ? 72 : 62; camera.near = drv ? 0.05 : 0.3; camera.updateProjectionMatrix();
  $("#camBtn").textContent = drv ? "👁 Driver" : "🚗 Chase";
  camPos.set(0, 0, 0);
}
function updateCamera(dt) {
  place(PM, P.x, P.y, P.a);
  INDL.forEach((m) => m.material.color.setHex(P.ind && m.userData.side === P.ind && Math.floor(performance.now() / 380) % 2 === 0 ? 0xffa000 : 0x5a3a10));
  BL[0].color.setHex(P.braking ? 0xff2020 : 0x7a0f14); REV.color.setHex(P.gear < 0 ? 0xffffff : 0x555555);
  if (WHEEL) WHEEL.rotation.z = -P.steer * 1.6;
  LOOK.yaw += (LOOK.target - LOOK.yaw) * (1 - Math.exp(-(LOOK.id === null ? 5 : 14) * dt));
  const f = F(P.a), fl = F(P.a + LOOK.yaw);
  let sh = 0;
  if (shake > 0) { shake -= dt; sh = shake * 0.4; }
  if (bump > 0) bump -= dt;
  const bob = bump > 0 ? Math.sin(bump * 30) * 0.07 * bumpAmp : 0;
  if (SET.cam === "driver") {
    const r = RT(P.a);
    camera.position.copy(V3(P.x + r[0] * -0.38 + f[0] * -0.15, P.y + r[1] * -0.38 + f[1] * -0.15, 1.36 + bob));
    camera.lookAt(V3(P.x + fl[0] * 20 + r[0] * -0.38, P.y + fl[1] * 20 + r[1] * -0.38, 1.05));
  } else {
    const back = P.gear < 0 ? -1 : 1;
    const fb = Math.abs(LOOK.yaw) > 0.02 ? fl : f;
    const want = V3(P.x - fb[0] * 7.2 * back, P.y - fb[1] * 7.2 * back, 3.1);
    if (camPos.lengthSq() === 0) camPos.copy(want);
    camPos.lerp(want, 1 - Math.exp(-11 * dt));
    camera.position.copy(camPos);
    camLook.copy(V3(P.x + fb[0] * 5 * back, P.y + fb[1] * 5 * back, 1.1 + bob));
    camera.lookAt(camLook);
  }
  if (sh) { camera.position.x += (Math.random() - 0.5) * sh; camera.position.y += (Math.random() - 0.5) * sh; }
}

// =====================================================================
// GAME STATES, LOOP, AUTO-QUALITY
// =====================================================================
let state = "menu", last = 0, ACC = 0;
const STEP = 1 / 90;   // physics runs at a fixed 90 steps per second, whatever the screen speed
function setQuality(l) {
  qLevel = clamp(l, 0, 3); const q = QL[qLevel];
  renderer.setPixelRatio(Math.min(devicePixelRatio || 1, q.pr));
  renderer.setSize(innerWidth, innerHeight, false);
  scene.fog.near = q.fog * 0.3; scene.fog.far = q.fog; camera.far = q.fog + 20; camera.updateProjectionMatrix();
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
  if (T.accident > 0) { T.accident -= dt; if (T.accident <= 0) respawn(); updateAgents(dt); updateLights(dt); return; }
  if (respawnT > 0) { respawnT -= dt; if (respawnT <= 0) respawn(); }
  const prevS = physics(dt);
  updateLights(dt);
  updateAgents(dt);
  checkRules(dt, prevS);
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
  if (PM) updateCamera(dt);
  renderer.render(scene, camera);
}
function startRun() {
  RUN.fines = []; RUN.mistakes = []; RUN.spd = {}; RUN.done = new Set(); RUN.t = 0; RUN.over = false; RUN.cp = 0; RUN.finished = false;
  WORLD.signs.forEach((g) => (g.shown = false)); RT_.EV.forEach((e) => (e.shown = false));
  RT_.juncs.forEach((J) => { J.light = null; J.sig = false; J.minV = 99; });
  RT_.rings.forEach((G) => (G.sig = false));
  WORLD.cones.forEach((c) => (c.hit = false));
  const m4 = new THREE.Matrix4();
  WORLD.cones.forEach((c, i) => { m4.makeTranslation(c.x, 0.38, -c.y); WORLD.coneMesh.setMatrixAt(i, m4); }); WORLD.coneMesh.instanceMatrix.needsUpdate = true;
  P.belt = false; respawn(0); AG.forEach((o) => o.reset());
  HUD.update(); state = "play";
  document.body.dataset.state = "play";
  FPS.warm = 3;
}
function finishRun() {
  RUN.finished = true; RUN.over = true; state = "result"; document.body.dataset.state = "result";
  const mn = RUN.fines.reduce((a, f) => a + f.min, 0), mx = RUN.fines.reduce((a, f) => a + f.max, 0);
  const perfect = !RUN.fines.length && !RUN.mistakes.length;
  $("#resHead").textContent = perfect ? "Perfect drive!" : RUN.fines.length ? "Mission complete — with fines" : "Zero fines!";
  $("#resSum").textContent = mn ? `SAR ${fmt(mn)}${mx > mn ? " – " + fmt(mx) : ""}` : "SAR 0";
  $("#resSum").classList.toggle("bad", mn > 0);
  const m = Math.floor(RUN.t / 60), s = Math.round(RUN.t % 60);
  $("#resTime").textContent = `Time ${m}:${String(s).padStart(2, "0")} · ${RUN.fines.length} fine${RUN.fines.length === 1 ? "" : "s"} · ${RUN.mistakes.length} mistake${RUN.mistakes.length === 1 ? "" : "s"}`;
  const ul = $("#resList"); ul.innerHTML = "";
  RUN.fines.forEach((f) => { const li = document.createElement("li"); li.className = "f"; li.textContent = `${f.en} — SAR ${fmt(f.min)}${f.max > f.min ? "–" + fmt(f.max) : ""}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  RUN.mistakes.forEach((f) => { const li = document.createElement("li"); li.textContent = `${f.en}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  if (perfect) { const li = document.createElement("li"); li.textContent = "Not a single mistake. That's the habit you want."; ul.appendChild(li); }
}
function togglePause() {
  if (state === "play") { hornAudio(false); state = "pause"; document.body.dataset.state = "pause"; for (const k in IN) IN[k] = 0; }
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
      `v ${(P.v * 3.6).toFixed(0)} lim ${p.limit}  dot ${P.dot.toFixed(2)}  cp ${RUN.cp}  q ${qLevel} fps ${FPS.fps.toFixed(0)}  auto ${AUTO} god ${RUN.god}`;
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
    if (!AP.skip.has("stop") && J.control === "stop" && (J.minV ?? 99) > 1 && P.s < J.stopS) stopAt(J.stopS, "stop");
    if (!AP.skip.has("light") && J.control === "light" && J.light && J.light.st !== "green" && P.s < J.stopS) stopAt(J.stopS, "light");
    if (J.cross && J.control !== "light" && P.s < J.s0 && P.s > J.s0 - 15) {
      const conflict = AG.some((o) => o.role === "cross" && o.J === J && o.active && o.p > -30 && o.p < J.B + 2.5);
      if (conflict) stopAt(J.s0 - 0.5, "gw");
    }
    if (!AP.skip.has("sig") && J.turn !== "S" && P.s > J.s0 - 45 && P.s < J.s0) P.ind = J.turn === "R" ? 1 : -1;
  });
  RT_.rings.forEach((G) => {
    if (P.s < G.sIn && P.s > G.sIn - 25) {
      const thE = -Math.PI / 2;
      const conflict = AG.some((o) => o.role === "ring" && o.G === G && (() => { const dl = wrapA(thE - o.th); return dl > -0.45 && dl < 1.25; })());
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
  // works lane
  let wantD = 0;
  if (zoneAt(P.s + 25, "works")) wantD = -3.5;
  // steering: pure pursuit
  const look = 6 + Math.abs(P.v) * 0.55;
  const tp = pointAt(P.s + look, wantD);
  const ang = wrapA(Math.atan2(tp.x - P.x, tp.y - P.y) - P.a);
  const curv = (2 * Math.sin(ang)) / look;
  const av = Math.max(1, Math.abs(P.v));
  const yaw = av * curv, gain = STEER_GAIN(av);
  const steer = clamp(yaw / gain, -1, 1);
  const gas = kmh < target - 1.5, brake = kmh > target + 3 || (target === 0 && kmh > 0.3);
  return { gas: gas ? 1 : 0, brake: brake ? 1 : 0, steer };
}

// =====================================================================
// BOOT
// =====================================================================
function boot() {
  renderer = new THREE.WebGLRenderer({ canvas, antialias: !TOUCH && qLevel === 0, powerPreference: "high-performance" });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  scene = new THREE.Scene();
  scene.background = new THREE.Color(0xcfe6f3);
  scene.fog = new THREE.Fog(0xcfe6f3, 100, 330);
  camera = new THREE.PerspectiveCamera(62, innerWidth / innerHeight, 0.3, 400);
  scene.add(new THREE.HemisphereLight(0xffffff, 0xc9a877, 1.15));
  sun = new THREE.DirectionalLight(0xffffff, 1.5); sun.position.set(80, 140, 60); scene.add(sun);
  initMats(); initGeo(); buildWorld(); buildPlayer(); makeAgents();
  setQuality(qLevel); applyCam();
  addEventListener("resize", () => { renderer.setSize(innerWidth, innerHeight, false); camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); });
  respawn(0); updateCamera(0.016);
  document.body.dataset.state = "menu"; document.body.classList.toggle("touch", TOUCH);
  $("#loading").hidden = true;
  requestAnimationFrame(loop);
  if (location.hash === "#test") TEST.toggle();
}
// menu buttons
$("#startBtn").onclick = () => { startRun(); tryFull(); };
$("#againBtn").onclick = () => startRun();
$("#resume").onclick = () => togglePause();
$("#restart").onclick = () => startRun();
$("#toCp").onclick = () => { togglePause(); respawn(); };
$("#quit").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
$("#sCam2").onclick = () => toggleCam();
$("#homeBtn").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
const bindSet = (id, key, fmtv) => { const el = $(id); const show = () => (el.textContent = fmtv(SET[key])); show(); el.onclick = () => { SET[key] = el.dataset.next ? JSON.parse(el.dataset.next)[String(SET[key])] ?? SET[key] : !SET[key]; saveSet(); show(); if (key === "cam") applyCam(); if (key === "quality") setQuality(SET.quality === "auto" ? qLevel : +SET.quality); }; };
bindSet("#sVib", "vib", (v) => `Vibration: ${v ? "on" : "off"}`);
bindSet("#sCtl", "ctl", (v) => `Steering control: ${(v || "wheel") === "wheel" ? "wheel" : "buttons"}`);
$("#sCtl").addEventListener("click", applyCtlMode);
bindSet("#sSteer", "steer", (v) => `Steering: ${v <= 0.8 ? "gentle" : v >= 1.25 ? "sharp" : "normal"}`);
bindSet("#sCards", "cards", (v) => `Sign cards: ${v ? "on" : "off"}`);
bindSet("#sCam", "cam", (v) => `Camera: ${v === "driver" ? "driver's eye" : "behind car"}`);
bindSet("#sQ", "quality", (v) => `Graphics: ${v === "auto" ? "auto" : ["high", "medium", "low", "lowest"][+v]}`);
function tryFull() { if (TOUCH && document.documentElement.requestFullscreen) document.documentElement.requestFullscreen().catch(() => {}); }

// headless test hooks
window.SDZ = {
  P, RUN, RT: RT_, start: startRun, respawn, IN, AP,
  setAuto(v) { AUTO = v; if (v) P.belt = true; },
  sim(sec, dt = 1 / 60) { for (let t = 0; t < sec && state === "play"; t += dt) step(dt); return { s: P.s, fines: RUN.fines.map((f) => f.en), mistakes: RUN.mistakes.map((m) => m.en + " @" + m.where), state, v: P.v }; },
};
try { boot(); } catch (e) { $("#bootMsg").textContent = "Could not start 3D: " + e.message; console.error(e); }
