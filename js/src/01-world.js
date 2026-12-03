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
          if (!nearRoad(x, y, Math.max(w, dp) * 0.5) && !isReserved(x, y, Math.max(w, dp) * 0.5) && !blds.some((b) => Math.hypot(b.x - x, b.y - y) < (Math.max(b.w, b.d) + Math.max(w, dp)) * 0.5) && !mosques.some((b) => Math.hypot(b.x - x, b.y - y) < (Math.max(b.w, b.d) + Math.max(w, dp)) * 0.5) && !stations.some((b) => Math.hypot(b.x - x, b.y - y) < 16 + Math.max(w, dp) * 0.5))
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
        if ((seg.type === "highway" || (seg.type === "freeway" && i % 110 === 0)) && i % 55 === 0) { const r = RT(p.a), o = p.hw + 1.8; lamps.push({ x: p.x + r[0] * o, y: p.y + r[1] * o, a: p.a }); lamps.push({ x: p.x - r[0] * o, y: p.y - r[1] * o, a: p.a + Math.PI }); }
        if (i % 9 === 0) for (const sd of [-1, 1]) {
          const o = p.hw + 25 + rnd() * 140, r = RT(p.a), x = p.x + r[0] * o * sd, y = p.y + r[1] * o * sd;
          if (!nearRoad(x, y, 18) && !isReserved(x, y, 30)) dunes.push({ x, y, sx: 10 + rnd() * 26, sy: 2 + rnd() * 6, sz: 8 + rnd() * 20, a: rnd() * 6 });
        }
      }
    }
  }));

  WORLD.solids.forEach((s) => blds.push({ x: s.x, y: s.y, a: s.a, w: s.w, d: s.d, h: s.h, c: 0xd9c8a8, solid: true }));
  palms.push(...EXTRA_PALMS);   // v0.40: palms in the palace grounds (16b-city)
  RT_.rings.forEach((G) => { for (let i = 0; i < 5; i++) { const t = (i / 5) * 6.283; palms.push({ x: G.cx + Math.cos(t) * 4.5, y: G.cy + Math.sin(t) * 4.5, s: 1.1 }); } });
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), col = new THREE.Color();
  // v0.42 speed: thousands of palms / lamps / dunes were ONE instanced mesh each, always drawn whole (~800k triangles a frame).
  // Split into 250 m map cells, each its own instanced mesh with its own bounds, so cells out of view or past the fog
  // (camera far plane) are skipped. place(m4, item, i) sets the matrix of item i. Returns the list of meshes.
  const chunked = (geo, mat, list, place, o = {}) => {
    const cells = new Map(), out = [];
    list.forEach((it, i) => { const k = Math.floor(it.x / 250) + "," + Math.floor(it.y / 250); if (!cells.has(k)) cells.set(k, []); cells.get(k).push(i); });
    for (const ids of cells.values()) {
      const im = new THREE.InstancedMesh(geo, mat, ids.length);
      ids.forEach((id, j) => { place(m4, list[id], id); im.setMatrixAt(j, m4); if (o.color) im.setColorAt(j, col.setHex(o.color(list[id]))); });
      im.computeBoundingSphere(); im.castShadow = !!o.shadow; if (o.hidden) im.visible = false; scene.add(im); out.push(im);
    }
    return out;
  };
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
  const tCols = [0xf4f4f4, 0x4f86c6, 0xe9d9b0];
  chunked(new THREE.CylinderGeometry(0.75, 0.75, 1.5, 8), lam(0xffffff), tanks.map((t) => ({ x: t[0], y: t[1], z: t[2], c: t[3] })), (m, t) => m.compose(V3(t.x, t.y, t.z + 0.75 + 0.6), q.identity(), sc.set(1, 1, 1)), { shadow: true, color: (t) => tCols[t.c] });
  chunked(bGeo, lam(0xd7dadd), acs.map((a) => ({ x: a[0], y: a[1], z: a[2], a: a[3] })), (m, a) => m.compose(V3(a.x, a.y, a.z + 0.6 + 0.45), q.setFromAxisAngle(up, -a.a), sc.set(1.4, 0.9, 1.0)));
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
  trunkTex.repeat.set(1, 3);
  chunked(new THREE.CylinderGeometry(0.17, 0.26, 1, 7), lam(0xffffff, { map: trunkTex }), palms, (m, p) => m.compose(V3(p.x, p.y, 2.9 * p.s), q.identity(), sc.set(1, 5.8 * p.s, 1)), { shadow: true });
  chunked(crownGeo, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }), palms, (m, p, i) => m.compose(V3(p.x, p.y, 5.8 * p.s), q.setFromAxisAngle(up, (i * 2.399) % 6.283), sc.set(p.s, p.s, p.s)), { shadow: true });
  // street lamps
  MAT.lampHead = new THREE.MeshBasicMaterial({ color: 0x8f969c });
  chunked(new THREE.CylinderGeometry(0.09, 0.12, 9, 5), MAT.pole, lamps, (m, l) => m.compose(V3(l.x, l.y, 4.5), q.identity(), sc.set(1, 1, 1)));
  chunked(new THREE.BoxGeometry(0.35, 0.18, 1.6), MAT.lampHead, lamps, (m, l) => { const r = RT(l.a); m.compose(V3(l.x - r[0] * 0.8, l.y - r[1] * 0.8, 9), q.setFromAxisAngle(up, -l.a + Math.PI / 2), sc.set(1, 1, 1)); });
  // pools of light under the lamps (only shown at night)
  const pool = canvasTex(64, 64, (c, w, h) => { const gr = c.createRadialGradient(32, 32, 2, 32, 32, 31); gr.addColorStop(0, "rgba(255,214,150,0.55)"); gr.addColorStop(1, "rgba(255,214,150,0)"); c.fillStyle = gr; c.fillRect(0, 0, w, h); });
  const pools = chunked(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: pool, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false }), lamps,
    (m, l) => { const r = RT(l.a); m.compose(V3(l.x - r[0] * 1.6, l.y - r[1] * 1.6, 0.06), q.identity(), sc.set(16, 1, 16)); }, { hidden: true });
  WORLD.pools = { set visible(v) { pools.forEach((o) => (o.visible = v)); } };
  // dunes
  chunked(new THREE.SphereGeometry(1, 9, 6), MAT.dune, dunes, (m, d) => m.compose(V3(d.x, d.y, -0.4), q.setFromAxisAngle(up, d.a), sc.set(d.sx, d.sy, d.sz)));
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

