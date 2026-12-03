/* =====================================================================
   ROAD NETWORK  —  the map as a graph: nodes (junctions, roundabouts, road ends) joined by edges (roads).
   ---------------------------------------------------------------------
   Every edge is a centre line sampled about every 1 m: pts[i] = {x, y, a (heading along the edge), hw (half width),
   off (lane centre from the road centre), type, center (paint), pi (piece id), s (metres from the edge start)}.
   Per point the edge also stores the rules for that spot: lim[i] (km/h), lz[i] (limit-zone key), zone[i] (bits, see ZB).
   Edges are two-way unless edge.oneway = +1 (only along pts) or -1 (only against pts).
   Nodes: {kind: 'junction' | 'ring' | 'end', edges[], ctl{edgeId: 'stop'|'light'|'none'}, bans[{from, to}]}.
   A mission is a ROUTE on the network: a list of {e, dir} and {n} items. buildRouteLine() turns it into the
   driving line R[] that the GPS, autopilot, checkpoints and scripted traffic follow.
   The rules engine (game.js) never needs the route: it asks netLocate() where the car is and judges
   the road, the direction and the junction approach/exit — so the same rules work on any road.
   levelToNet() converts the turtle-style mission in level.js into a network + route.
   A hand-made map (e.g. a Jeddah district) can later fill the same structures directly.
   ===================================================================== */
export const D2R = Math.PI / 180;
export const F = (a) => [Math.sin(a), Math.cos(a)];      // forward (a=0 north, + clockwise)
export const RT = (a) => [Math.cos(a), -Math.sin(a)];    // right
export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const wrapA = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
// Saudi roads are generous: 3.75 m lanes; avenues have a wide planted median (med = its full width)
export const LANE = 3.75;
// edge = extra kerbside strip beyond the last lane (parking / room to turn), like real Jeddah streets
const TY = (lanes, med = 0, edge = 0) => ({ hw: med / 2 + lanes * LANE + edge, off: med / 2 + LANE * (lanes - 0.5), med, lanes, edge });
export const TYPES = { city: TY(1, 0, 2.4), rural: TY(1), highway: TY(2), avenue: TY(2, 3, 0.6), avenue3: TY(3, 4, 0.6), freeway: TY(4, 8, 3.2) };   // freeway (v0.37): 4 lanes each way, 8 m median, 3.2 m hard shoulder
export const edgeOf = (p) => (TYPES[p.type] ? TYPES[p.type].edge : 0);
export const lanesOfPt = (p) => (TYPES[p.type] ? TYPES[p.type].lanes : Math.max(1, Math.round((p.hw - (p.med || 0) / 2) / LANE)));
// junction size: room for a rounded kerb corner (real city corners have a 8-12 m radius)
export const cornerR = (hw) => (hw > 8 ? 12 : 9);
export const URBAN = (t) => t === "city" || t === "avenue" || t === "avenue3";
export const MEDIAN = (t) => t === "avenue" || t === "avenue3" || t === "freeway";   // raised median in the middle   // kerbs, pavements, buildings
export const RING = { Ro: 17, Ri: 8.5, Rl: 12.75, ST: 8 };
export const ZB = { school: 1, nouturn: 2, noovertake: 4, nostop: 8, minspeed: 16, works: 32, nohorn: 64, uopen: 128 };   // uopen = U-turn opening in the median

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

// ---------------- graph building blocks ----------------
export function addNode(net, o) { o.nid = net.nodes.length; o.edges = []; o.ctl = o.ctl || {}; o.bans = o.bans || []; net.nodes.push(o); return o; }
export function addEdge(net, o) {
  o.id = net.edges.length;
  let s = 0;
  o.pts.forEach((p, i) => { if (i) s += Math.hypot(p.x - o.pts[i - 1].x, p.y - o.pts[i - 1].y); p.s = s; p.i = i; });
  o.len = s; o.oneway = o.oneway || 0;
  const n = o.pts.length;
  o.lim = new Array(n).fill(null); o.lz = new Array(n).fill(null); o.zone = new Uint8Array(n);
  // drawing segments: one per level piece (keeps each piece's paint and scenery rhythm)
  o.segs = [];
  let seg = null;
  o.pts.forEach((p) => {
    if (!seg || seg.pi !== p.pi) { const prev = seg && seg.pts[seg.pts.length - 1]; seg = { pi: p.pi, type: p.type, center: p.center, pts: prev ? [prev] : [] }; o.segs.push(seg); }
    seg.pts.push(p);
  });
  o.n0.edges.push(o); if (o.n1 !== o.n0) o.n1.edges.push(o);
  net.edges.push(o);
  return o;
}
// the end of edge e that touches node n: the point, the heading pointing INTO the node, and the direction (+1/-1) that leaves the node
export function edgeEnd(e, n) {
  if (e.n1 === n) { const p = e.pts[e.pts.length - 1]; return { p, hIn: p.a, away: -1 }; }
  const p = e.pts[0]; return { p, hIn: p.a + Math.PI, away: 1 };
}
const straight = (x, y, a, len, o) => { const f = F(a), out = []; for (let i = 0; i <= len; i++) out.push(Object.assign({ x: x + f[0] * i, y: y + f[1] * i, a }, o)); return out; };

// =====================================================================
// level.js (turtle pieces)  ->  network + route
// =====================================================================
export function levelToNet(L) {
  const net = { nodes: [], edges: [], juncs: [], rings: [] }, route = [];
  let x = L.start.x, y = L.start.y, a = (L.start.a || 0) * D2R;
  let cur = { hw: TYPES.city.hw, off: TYPES.city.off, med: 0, type: "city" };
  let node = addNode(net, { kind: "end", x, y }), open = null;
  const flush = (endNode) => {
    if (!open) throw new Error("level.js: two junctions/roundabouts in a row need a road between them");
    const e = addEdge(net, { pts: open.pts, n0: open.n0, n1: endNode, route: true });
    route.push({ e, dir: 1 }); open = null; return e;
  };
  const stub = (n, x0, y0, da, len, rule, T) => {
    const end = addNode(net, { kind: "end", wall: true });
    const e = addEdge(net, { pts: straight(x0, y0, da, len, { hw: T.hw, off: T.off, type: T.type, center: "broken", pi: "s" + net.edges.length }), n0: n, n1: end, rule, oneway: rule === "noentry" ? -1 : 0 });
    const l = e.pts[e.pts.length - 1]; end.x = l.x; end.y = l.y; end.a = da;
    return e;
  };
  L.pieces.forEach((p, pi) => {
    if (p.t === "road" || p.t === "curve") {
      const type = p.type || "city", T = TYPES[type], prev = { ...cur };
      const center = p.center || (type === "highway" ? "double" : "broken");
      const len = p.t === "road" ? p.len : Math.abs(p.angle) * D2R * p.r;
      const n = Math.max(1, Math.round(len));
      if (!open) open = { pts: [], n0: node };
      const x0 = x, y0 = y, a0 = a;
      let tc = null, sg = 0;
      if (p.t === "curve") { sg = Math.sign(p.angle); const r = RT(a); tc = [x + r[0] * p.r * sg, y + r[1] * p.r * sg]; }
      let last = null;
      for (let i = 0; i <= n; i++) {
        const dist = (i / n) * len;
        let px, py, pa;
        if (p.t === "road") { const f = F(a0); px = x0 + f[0] * dist; py = y0 + f[1] * dist; pa = a0; }
        else { pa = a0 + (sg * dist) / p.r; const r = RT(pa); px = tc[0] - r[0] * p.r * sg; py = tc[1] - r[1] * p.r * sg; }
        const k = Math.min(1, dist / 40), e = k * k * (3 - 2 * k);
        const pt = { x: px, y: py, a: pa, hw: prev.hw + (T.hw - prev.hw) * e, off: prev.off + (T.off - prev.off) * e, med: T.med, type, center, pi, name: p.name };
        last = pt;
        const l = open.pts[open.pts.length - 1];
        if (l && Math.hypot(px - l.x, py - l.y) < 0.2) continue;   // joint between pieces: keep the earlier point
        open.pts.push(pt);
      }
      x = last.x; y = last.y; a = last.a;
      cur = { hw: T.hw, off: T.off, med: T.med, type };
    } else if (p.t === "junction") {
      const B = cur.hw + cornerR(cur.hw), f = F(a);
      const J = addNode(net, { kind: "junction", id: net.juncs.length, pi, cx: x + f[0] * B, cy: y + f[1] * B, a, B, hw: cur.hw, off: cur.off, type: cur.type,
        turn: p.turn, control: p.control || "none", cross: !!p.cross || p.control === "light", arms: Object.assign({}, p.arms || {}), name: p.name || "Junction" });
      const inE = flush(J);
      J.ctl[inE.id] = J.control; J.inE = inE;
      for (const k of ["L", "S", "R"]) {
        if (k === p.turn) continue;
        const rule = J.arms[k];
        if (!rule || rule === "none") continue;
        const da = a + { L: -Math.PI / 2, S: 0, R: Math.PI / 2 }[k], fd = F(da);
        const e = stub(J, J.cx + fd[0] * B, J.cy + fd[1] * B, da, 48, rule, cur);
        if (rule === "noturn") J.bans.push({ from: inE, to: e });
      }
      J.exitA = a + (p.turn === "R" ? Math.PI / 2 : p.turn === "L" ? -Math.PI / 2 : 0);
      const fe = F(J.exitA); x = J.cx + fe[0] * B; y = J.cy + fe[1] * B; a = J.exitA;
      route.push({ n: J, pi }); net.juncs.push(J); node = J;
    } else if (p.t === "roundabout") {
      const { Ro, Ri, Rl, ST } = RING, f = F(a), r = RT(a), D = Ro + ST;
      const C = [x + f[0] * D, y + f[1] * D], k = p.exit;
      const exitA = a + ((2 - k) * Math.PI) / 2;
      const G = addNode(net, { kind: "ring", id: net.rings.length, pi, cx: C[0], cy: C[1], C, a, k, exitA, Ro, Ri, Rl, ST, arms: Object.assign({}, p.arms || {}),
        cars: p.cars || 3, name: p.name || "Roundabout", off: cur.off, hw: cur.hw, type: cur.type, u: r, v: f, e: F(exitA) });
      G.loc = (th, rad) => [C[0] + r[0] * rad * Math.cos(th) + f[0] * rad * Math.sin(th), C[1] + r[1] * rad * Math.cos(th) + f[1] * rad * Math.sin(th)];
      const inE = flush(G); G.inE = inE;
      for (const q of [1, 2, 3]) {
        if (q === k) continue;
        const rule = G.arms[q];
        if (!rule || rule === "none") continue;
        const da = a + ((2 - q) * Math.PI) / 2, fd = F(da);
        stub(G, C[0] + fd[0] * D, C[1] + fd[1] * D, da, 48 - ST, rule, cur);
      }
      const e = F(exitA); x = C[0] + e[0] * D; y = C[1] + e[1] * D; a = exitA;
      route.push({ n: G, pi }); net.rings.push(G); node = G;
    }
  });
  const end = addNode(net, { kind: "end", x, y });
  flush(end);
  // fill in 'from'/'to' of every node item
  route.forEach((it, i) => { if (it.n) { it.from = route[i - 1].e; it.to = route[i + 1].e; it.n.out = it.to; } });
  net.route = route;
  return net;
}

// =====================================================================
// hand-made map (e.g. map-jeddah.js)  ->  network.  No route: free drive.
// =====================================================================
const DEF_LIM = { city: 50, avenue: 70, avenue3: 80, rural: 80, highway: 100, freeway: 120 };
export function mapToNet(M) {
  const net = { nodes: [], edges: [], juncs: [], rings: [], free: true, name: M.name };
  const by = {}, T = (r) => TYPES[r.type || "city"];
  M.nodes.forEach((d) => {
    const n = addNode(net, { kind: d.kind || "junction", name: d.name || "", x: d.x, y: d.y, cx: d.x, cy: d.y, a: 0, def: d, pi: "n" + d.id, wall: (d.kind === "end" && !d.nowall) });
    by[d.id] = n;
  });
  // node sizes from the widest road that meets them
  M.roads.forEach((r) => [r.from, r.to].forEach((k) => { const n = by[k]; n.hw = Math.max(n.hw || 0, T(r).hw); n.off = Math.max(n.off || 0, T(r).off); n.type = r.type || "city"; }));
  net.nodes.forEach((n) => {
    if (n.kind === "junction") { n.B = n.hw + cornerR(n.hw); n.id = net.juncs.length; n.cycle = !!n.def.light; net.juncs.push(n); }
    if (n.kind === "ring") {
      Object.assign(n, RING, { id: net.rings.length, C: [n.x, n.y], u: RT(0), v: F(0), cars: n.def.cars ?? 3, k: 0 });
      n.loc = (th, rad) => [n.x + n.u[0] * rad * Math.cos(th) + n.v[0] * rad * Math.sin(th), n.y + n.u[1] * rad * Math.cos(th) + n.v[1] * rad * Math.sin(th)];
      net.rings.push(n);
    }
  });
  const trim = (n) => (n.kind === "junction" ? n.B : n.kind === "ring" ? RING.Ro + RING.ST : 0);
  M.roads.forEach((r, ri) => {
    const A = by[r.from], B = by[r.to], t = T(r), type = r.type || "city";
    const a = Math.atan2(B.x - A.x, B.y - A.y), f = F(a), L = Math.hypot(B.x - A.x, B.y - A.y) - trim(A) - trim(B), n = Math.max(1, Math.round(L));
    const x0 = A.x + f[0] * trim(A), y0 = A.y + f[1] * trim(A), pts = [];
    for (let i = 0; i <= n; i++) pts.push({ x: x0 + f[0] * (L * i) / n, y: y0 + f[1] * (L * i) / n, a, hw: t.hw, off: t.off, med: t.med, type, center: r.center || (type === "avenue" || type === "avenue3" || type === "highway" || type === "freeway" ? "double" : "broken"), pi: "r" + ri, name: r.name || "" });
    const e = addEdge(net, { pts, n0: A, n1: B, route: false, oneway: r.oneway || 0, name: r.name || "", def: r });
    e.lim.fill(r.limit || DEF_LIM[type] || 50); e.lz.fill("e" + e.id);
    (r.zones || []).forEach((z, zi) => e.pts.forEach((p, i) => { if (p.s >= z.at && p.s <= z.at + z.len) { e.zone[i] |= ZB[z.z] || 0; if (z.z === "uopen") p.uo = true; if (z.limit) { e.lim[i] = z.limit; e.lz[i] = "e" + e.id + "z" + zi; } } }));
    // street features (edge-local s): zebra crossings, speed bumps, road works closing the right lane for one direction
    const S = (at) => clamp(at, 3, e.len - 3);
    e.crossings = (r.crossings || []).map((at) => ({ s: S(at), e }));
    e.bumps = (r.bumps || []).map((at) => ({ s: S(at), e }));
    e.works = (r.works || []).map((w) => ({ s0: S(w.at), s1: S(w.at + w.len), dir: w.dir || 1, e }));
    e.works.forEach((w) => e.pts.forEach((p, i) => { if (p.s >= w.s0 - 40 && p.s <= w.s1 + 20) { e.zone[i] |= ZB.works; if (e.lim[i] > 50) { e.lim[i] = 50; e.lz[i] = "e" + e.id + "w"; } } }));
    // controls for the approaches into each end
    for (const [n, other] of [[A, B], [B, A]]) {
      if (n.kind !== "junction") continue;
      const ns = Math.abs(other.x - n.x) < Math.abs(other.y - n.y);
      const axis = ns ? "NS" : "EW", d = n.def;
      n.ctl[e.id] = d.light ? "light" : d.stop === axis ? "stop" : d.yield === axis ? "none" : "prio";
      n.control = d.light ? "light" : n.control;
    }
  });
  const sp = M.spawn || { road: 0, at: 20, dir: 1 };
  net.spawn = { e: net.edges[sp.road], s: sp.at, dir: sp.dir || 1 };
  return net;
}
// a route of one road (free drive has no mission route; the engine still wants a driving line)
export function freeRoute(net) {
  const e = net.spawn.e, R = e.pts.map((p) => { const r = RT(p.a); return { x: p.x + r[0] * p.off, y: p.y + r[1] * p.off, kind: "road", pi: p.pi, hw: p.hw, off: p.off, type: p.type, e, ei: p.i, s: p.s, i: p.i, ta: p.a, dmin: -p.off, dmax: p.hw - p.off, limit: e.lim[p.i], lz: 0 }; });
  return { R, juncs: [], rings: net.rings, EV: [], zones: [], mans: [], cps: [0], total: e.len, pS: [], net };
}

// =====================================================================
// MISSIONS ON A NETWORK: shortest route (Dijkstra over road + direction) and the GPS driving line
// =====================================================================
// start / target: {e, dir, s}. No U-turns at junctions; one-way roads and banned turns respected.
export function findRoute(net, start, target) {
  const key = (e, d) => e.id * 2 + (d > 0 ? 1 : 0);
  const dist = new Map(), prev = new Map(), Q = [];
  const toEnd = (e, d, s) => (d > 0 ? e.len - s : s);
  const push = (e, d, c, from) => { const k = key(e, d); if (dist.has(k) && dist.get(k) <= c) return; dist.set(k, c); prev.set(k, from); Q.push([c, e, d]); };
  // direct: target ahead on the same road in the same direction
  if (start.e === target.e && (target.dir == null || target.dir === start.dir) && (target.s - start.s) * start.dir > 5) return [{ e: start.e, dir: start.dir }];
  push(start.e, start.dir, toEnd(start.e, start.dir, start.s), null);
  let best = null;
  while (Q.length) {
    Q.sort((p, q) => p[0] - q[0]); const [c, e, d] = Q.shift();
    if (c > dist.get(key(e, d))) continue;
    if (best && c > best.c) break;
    const n = d > 0 ? e.n1 : e.n0;
    if (n.kind !== "junction" && n.kind !== "ring") continue;
    for (const o of n.edges) {
      if (o === e && !(n.kind === "ring" && n.edges.length === 1)) continue;   // U-turn only round a turnaround roundabout
      const away = edgeEnd(o, n).away;
      if (o.oneway && o.oneway !== away) continue;
      if (n.bans.some((b) => b.from === e && b.to === o)) continue;
      const t = wrapA(edgeEnd(o, n).hIn + Math.PI - edgeEnd(e, n).hIn), pen = n.kind === "ring" ? 15 : t < -0.6 ? 25 : t > 0.6 ? 10 : 0;
      if (o === target.e && (target.dir == null || target.dir === away)) {
        const cc = c + pen + (away > 0 ? target.s : o.len - target.s);
        if (!best || cc < best.c) best = { c: cc, e: o, d: away, from: [e, d, n] };
      }
      push(o, away, c + pen + o.len, [e, d, n]);
    }
  }
  if (!best) return null;
  const items = [{ e: best.e, dir: best.d }];
  let cur = best.from;
  while (cur) { const [e, d, n] = cur; items.unshift({ n }); items.unshift({ e, dir: d }); cur = prev.get(key(e, d)); }
  items.forEach((it, i) => { if (it.n) { it.from = items[i - 1].e; it.to = items[i + 1].e; } });
  return items;
}
// driving line for a route on a hand-made map; route items are wrapped so the autopilot/GPS get per-pass data
export function buildNetRoute(net, items, start, target) {
  const R = [];
  const add = (px, py, o) => { const l = R[R.length - 1]; if (l && Math.hypot(px - l.x, py - l.y) < 0.2) return; R.push(Object.assign({ x: px, y: py }, o)); };
  const juncs = [], rings = [], mans = [];
  // lanes: turn left from the inner lane, right/straight/roundabout from the right lane; after a left turn
  // you arrive in the inner lane and move back to the right. Lane changes end 40 m before a junction (solid lines).
  const nodeTurn = (it) => (it.n.kind === "ring" ? "ring" : (() => { const t = wrapA(edgeEnd(it.to, it.n).hIn + Math.PI - edgeEnd(it.from, it.n).hIn); return t > 0.6 ? "R" : t < -0.6 ? "L" : "S"; })());
  const laneOff = (e, inner) => { const p = e.pts[0], lanes = lanesOfPt(p); return inner ? p.off - LANE * (lanes - 1) : p.off; };
  items.forEach((it, idx) => { if (it.n) { it.turn = nodeTurn(it); it.offIn = laneOff(it.from, it.turn === "L"); it.offOut = laneOff(it.to, it.turn === "L"); } });
  const sm = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
  items.forEach((it, idx) => {
    if (it.e) {
      let pts = it.dir > 0 ? it.e.pts : it.e.pts.slice().reverse();
      if (idx === 0) pts = pts.filter((p) => (p.s - start.s) * it.dir >= -0.5);
      const right = pts.length ? pts[0].off : 0, prev = items[idx - 1], next = items[idx + 1];
      const o0 = prev ? prev.offOut : right, o1 = next ? next.offIn : right, L = pts.length ? Math.abs(pts[pts.length - 1].s - pts[0].s) : 0;
      pts.forEach((p) => {
        const a = Math.abs(p.s - pts[0].s), b = L - a;
        let off = o0 + (right - o0) * sm((a - 25) / 30);          // leave the lane you arrived in
        if (o1 !== right) off = off + (o1 - off) * sm((70 - b) / 30); // be in the turning lane 40 m before the junction
        for (const w of it.e.works || []) if (w.dir === it.dir) {   // road works close the right lane: use the next lane
          const dw = it.dir > 0 ? p.s - w.s0 : w.s1 - p.s, k = sm((dw + 80) / 30) * (1 - sm((dw - (w.s1 - w.s0) - 15) / 25));
          off = off + (laneOff(it.e, false) - LANE - off) * k;
        }
        const r = RT(p.a + (it.dir > 0 ? 0 : Math.PI));
        add(p.x + r[0] * off, p.y + r[1] * off, { kind: "road", pi: p.pi, hw: p.hw, off, type: p.type, e: it.e, ei: p.i, limit: it.e.lim[p.i], lz: 0 });
      });
    } else {
      const n = it.n, i0 = Math.max(0, R.length - 1);   // the junction starts at the mouth (= last road point)
      const path = n.kind === "ring" ? ringPath(n, it.from, it.to) : junctionPath(n, it.from, it.to, it.offIn, it.offOut);
      const W = Object.create(n); W.n = n; W.inE = it.from; W.outE = it.to; W.i0 = i0;
      path.forEach((q) => add(q[0], q[1], { kind: n.kind === "ring" ? (Math.hypot(q[0] - n.cx, q[1] - n.cy) < RING.Ro + 0.3 ? "ring" : "road") : "jn", pi: n.pi, hw: n.hw, off: n.off, type: n.type, j: n.kind === "junction" ? W : undefined, g: n.kind === "ring" ? W : undefined, limit: R.length ? R[R.length - 1].limit : 50, lz: 0 }));
      W.i1 = R.length;
      if (n.kind === "junction") {
        const t = wrapA(edgeEnd(it.to, n).hIn + Math.PI - edgeEnd(it.from, n).hIn);
        W.turn = t > 0.6 ? "R" : t < -0.6 ? "L" : "S"; W.control = n.ctl[it.from.id] || "prio"; W.cross = false;
        juncs.push(W);
      } else {
        // exit number: count the arms anticlockwise from where you come in
        const hin = edgeEnd(it.from, n).hIn, u = RT(hin), v = F(hin);
        const th = (e) => { const f = F(edgeEnd(e, n).hIn + Math.PI); let a = Math.atan2(f[0] * v[0] + f[1] * v[1], f[0] * u[0] + f[1] * u[1]); if (a <= -Math.PI / 2 + 0.05) a += 2 * Math.PI; return a; };
        const arms = n.edges.filter((e) => e !== it.from).sort((p, q) => th(p) - th(q));
        W.k = it.to === it.from ? 1 : arms.indexOf(it.to) + 1; W.u = u; W.v = v; W.thE = -Math.PI / 2;
        W.loc = (a, rad) => [n.cx + u[0] * rad * Math.cos(a) + v[0] * rad * Math.sin(a), n.cy + u[1] * rad * Math.cos(a) + v[1] * rad * Math.sin(a)];
        rings.push(W);
      }
    }
  });
  let s = 0;
  R.forEach((p, i) => { if (i) s += Math.hypot(p.x - R[i - 1].x, p.y - R[i - 1].y); p.s = s; p.i = i; });
  R.forEach((p, i) => {
    const A = R[Math.max(0, i - 1)], B = R[Math.min(R.length - 1, i + 1)];
    p.ta = Math.atan2(B.x - A.x, B.y - A.y);
    if (p.kind === "ring") { p.dmin = RING.Ri - RING.Rl; p.dmax = RING.Ro - RING.Rl; } else { p.dmin = -p.off; p.dmax = p.hw - p.off; }
  });
  juncs.forEach((J) => { J.s0 = R[J.i0].s; J.s1 = R[Math.min(J.i1, R.length - 1)].s; J.stopS = J.s0 - 1.2; if (J.turn !== "S") mans.push({ s: J.s0, kind: "turn", dir: J.turn, J }); });
  rings.forEach((G) => {
    const rs = R.slice(G.i0, G.i1).filter((p) => p.kind === "ring");
    G.s0 = R[G.i0].s; G.sIn = rs[0].s; G.sOut = rs[rs.length - 1].s; G.s1 = R[Math.min(G.i1, R.length - 1)].s; G.sSig = G.sOut - 14;
    mans.push({ s: G.sIn, kind: "ring", exit: G.k, G });
  });
  // finish: the route point on the target road nearest the target spot
  const last = items[items.length - 1];
  let fq = null; R.forEach((p) => { if (p.e === last.e && (!fq || Math.abs(p.e.pts[p.ei].s - target.s) < Math.abs(fq.e.pts[fq.ei].s - target.s))) fq = p; });
  const fs = fq ? fq.s : s;
  mans.push({ s: fs, kind: "finish" });
  mans.sort((a, b) => a.s - b.s);
  return { R, juncs, rings, EV: [{ k: "finish", s: fs }], zones: [], mans, cps: [0], total: s, pS: [], net, finishS: fs };
}

// =====================================================================
// turn paths through nodes (used for the route line; later also for network traffic)
// =====================================================================
// lane point at the node end of an edge, for traffic driving INTO the node (inbound) or OUT of it
export function laneEnd(e, n, inbound, off) {
  const E = edgeEnd(e, n), h = inbound ? E.hIn : E.hIn + Math.PI, r = RT(h), o = off ?? E.p.off;
  return { x: E.p.x + r[0] * o, y: E.p.y + r[1] * o, h, p: E.p, off: o };
}
// junction: straight line, or straight + circular fillet + straight (tangent to both lanes)
export function junctionPath(J, from, to, offIn, offOut) {
  const A = laneEnd(from, J, true, offIn), B = laneEnd(to, J, false, offOut), out = [];
  const turn = wrapA(B.h - A.h);
  if (Math.abs(turn) < 0.2) { const L = Math.hypot(B.x - A.x, B.y - A.y), n = Math.max(1, Math.round(L)); for (let i = 0; i <= n; i++) out.push([A.x + (B.x - A.x) * i / n, A.y + (B.y - A.y) * i / n]); return out; }
  // corner = where the two lane lines meet
  const fa = F(A.h), fb = F(B.h), den = fa[0] * fb[1] - fa[1] * fb[0];
  const t = ((B.x - A.x) * fb[1] - (B.y - A.y) * fb[0]) / den, Cx = A.x + fa[0] * t, Cy = A.y + fa[1] * t;
  const d0 = Math.hypot(Cx - A.x, Cy - A.y), d1 = Math.hypot(B.x - Cx, B.y - Cy), tl = Math.min(d0, d1);
  const rad = tl / Math.tan(Math.abs(turn) / 2), sg = Math.sign(turn);
  const P0 = [Cx - fa[0] * tl, Cy - fa[1] * tl], P1 = [Cx + fb[0] * tl, Cy + fb[1] * tl];
  for (let i = 0; i < Math.floor(d0 - tl); i++) out.push([A.x + fa[0] * i, A.y + fa[1] * i]);
  const r0 = RT(A.h), tc = [P0[0] + r0[0] * rad * sg, P0[1] + r0[1] * rad * sg], n = Math.ceil(rad * Math.abs(turn));
  for (let i = 0; i <= n; i++) { const pa = A.h + (turn * i) / n, rr = RT(pa); out.push([tc[0] - rr[0] * rad * sg, tc[1] - rr[1] * rad * sg]); }
  for (let i = 1; i <= Math.floor(d1 - tl); i++) out.push([P1[0] + fb[0] * i, P1[1] + fb[1] * i]);
  out.push([B.x, B.y]);
  return out;
}
// roundabout: enter, go anticlockwise on the middle of the ring, leave by the exit arm
export function ringPath(G, from, to, offIn, offOut) {
  const { Ro, Rl, ST } = RING, A = laneEnd(from, G, true, offIn), B = laneEnd(to, G, false, offOut);
  const u = RT(A.h), v = F(A.h), C = [G.cx, G.cy];
  const loc = (th, rad) => [C[0] + u[0] * rad * Math.cos(th) + v[0] * rad * Math.sin(th), C[1] + u[1] * rad * Math.cos(th) + v[1] * rad * Math.sin(th)];
  const fb = F(B.h), thx = Math.atan2(fb[0] * v[0] + fb[1] * v[1], fb[0] * u[0] + fb[1] * u[1]);
  const th0 = -62 * D2R; let th1 = thx - 28 * D2R; while (th1 <= th0) th1 += 2 * Math.PI;
  const P = [[A.x, A.y], [A.x + v[0] * ST, A.y + v[1] * ST]];
  for (let th = th0; th < th1; th += 4 * D2R) P.push(loc(th, Rl));
  P.push(loc(th1, Rl));
  const rb = RT(B.h), B1 = [C[0] + fb[0] * Ro + rb[0] * B.off, C[1] + fb[1] * Ro + rb[1] * B.off];
  P.push(B1, [B1[0] + fb[0] * ST, B1[1] + fb[1] * ST]);
  return chaikin(P, 3);
}

// =====================================================================
// route -> driving line R[] (+ junction/roundabout route data, events, limits, zones, checkpoints)
// =====================================================================
export function buildRouteLine(net, L) {
  const R = [];
  const add = (px, py, o) => { const l = R[R.length - 1]; if (l && Math.hypot(px - l.x, py - l.y) < 0.2) return; R.push(Object.assign({ x: px, y: py }, o)); };
  net.route.forEach((it) => {
    if (it.e) {
      const pts = it.dir > 0 ? it.e.pts : it.e.pts.slice().reverse();
      pts.forEach((p) => { const r = RT(p.a + (it.dir > 0 ? 0 : Math.PI)); add(p.x + r[0] * p.off, p.y + r[1] * p.off, { kind: "road", pi: p.pi, hw: p.hw, off: p.off, type: p.type, e: it.e, ei: p.i }); });
    } else if (it.n.kind === "junction") {
      const J = it.n;
      junctionPath(J, it.from, it.to).forEach((q) => add(q[0], q[1], { kind: "jn", pi: it.pi, hw: J.hw, off: J.off, type: J.type, j: J }));
    } else {
      const G = it.n;
      ringPath(G, it.from, it.to).forEach((q) => add(q[0], q[1], { kind: Math.hypot(q[0] - G.cx, q[1] - G.cy) < RING.Ro + 0.3 ? "ring" : "road", pi: it.pi, hw: G.hw, off: G.off, type: G.type, g: G }));
    }
  });
  let s = 0;
  R.forEach((p, i) => { if (i) s += Math.hypot(p.x - R[i - 1].x, p.y - R[i - 1].y); p.s = s; p.i = i; });
  R.forEach((p, i) => {
    const A = R[Math.max(0, i - 1)], B = R[Math.min(R.length - 1, i + 1)];
    p.ta = Math.atan2(B.x - A.x, B.y - A.y);
    if (p.kind === "ring") { p.dmin = RING.Ri - RING.Rl; p.dmax = RING.Ro - RING.Rl; }
    else { p.dmin = -p.off; p.dmax = p.hw - p.off; }
  });
  const pS = L.pieces.map((_, pi) => { const q = R.find((p) => p.pi === pi); return q ? q.s : s; });
  const juncs = net.juncs, rings = net.rings;
  juncs.forEach((J) => { J.s0 = pS[J.pi]; J.s1 = pS[J.pi + 1] ?? s; J.stopS = J.s0 - 1.2; });
  rings.forEach((G) => {
    const rs = R.filter((p) => p.kind === "ring" && p.g === G);
    G.s0 = pS[G.pi]; G.sIn = rs[0].s; G.sOut = rs[rs.length - 1].s; G.s1 = pS[G.pi + 1] ?? s;
    G.sSig = G.sOut - 14;
  });
  // events, limits, zones, manoeuvres, checkpoints (mission data, measured along the route)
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
  // copy the route's limits and zones onto the network roads it uses (both directions read the same values for now)
  R.forEach((p) => {
    if (!p.e) return;
    p.e.lim[p.ei] = p.limit; p.e.lz[p.ei] = "z" + p.lz;
    zones.forEach((z) => { if (p.s >= z.s0 && p.s <= z.s1) p.e.zone[p.ei] |= ZB[z.z] || 0; });
  });
  const nodeLim = (n) => { const q = R.find((p) => p.s >= (n.s0 ?? 0)); return q ? q.limit : 50; };
  net.edges.forEach((e) => {
    if (!e.route) { const n = e.n0.kind === "end" ? e.n1 : e.n0; e.lim.fill(nodeLim(n)); e.lz.fill("e" + e.id); return; }
    let lv = null, lk = null;
    for (let i = 0; i < e.lim.length; i++) { if (e.lim[i] == null) { e.lim[i] = lv; e.lz[i] = lk; } else { lv = e.lim[i]; lk = e.lz[i]; } }
    for (let i = e.lim.length - 1; i >= 0; i--) { if (e.lim[i] == null) { e.lim[i] = lv ?? 50; e.lz[i] = lk ?? "e" + e.id; } else { lv = e.lim[i]; lk = e.lz[i]; } }
  });
  const cpUniq = [...new Set(cps.map((v) => Math.round(v)))].sort((a, b) => a - b);
  return { R, juncs, rings, EV, zones, mans, cps: cpUniq, total: s, pS, net };
}

// =====================================================================
// where is the car on the network?
// =====================================================================
export function indexNet(net, cell = 20) {
  const G = new Map(), key = (i, j) => i * 73856093 ^ j * 19349663;
  net.edges.forEach((e) => {
    for (let i = 0; i < e.pts.length - 1; i++) {
      const A = e.pts[i], B = e.pts[i + 1], item = { e, i };
      for (let cx = Math.floor(Math.min(A.x, B.x) / cell); cx <= Math.floor(Math.max(A.x, B.x) / cell); cx++)
        for (let cy = Math.floor(Math.min(A.y, B.y) / cell); cy <= Math.floor(Math.max(A.y, B.y) / cell); cy++) {
          const k = key(cx, cy); let l = G.get(k); if (!l) G.set(k, (l = [])); l.push(item);
        }
    }
  });
  net.grid = G; net.cell = cell; net.key = key;
}
// node the point is inside (junction box or roundabout disc incl. its short entry/exit stubs), or null
export function nodeAt(net, x, y) {
  for (const n of net.nodes) {
    if (n.kind === "junction") {
      const dx = x - n.cx, dy = y - n.cy; if (Math.abs(dx) > n.B * 1.5 || Math.abs(dy) > n.B * 1.5) continue;
      const r = RT(n.a), f = F(n.a);
      if (Math.abs(dx * r[0] + dy * r[1]) <= n.B && Math.abs(dx * f[0] + dy * f[1]) <= n.B) return n;
    } else if (n.kind === "ring") {
      if (Math.hypot(x - n.cx, y - n.cy) < n.Ro + n.ST) return n;
    }
  }
  return null;
}
// nearest road: {e, i, t, s (along the edge), d (+ = right of the edge direction, from the centre line), dist, p}
export function nearestEdge(net, x, y) {
  const C = net.cell, cx = Math.floor(x / C), cy = Math.floor(y / C);
  let best = null;
  const scan = (rad, skipIn) => {
    for (let i = cx - rad; i <= cx + rad; i++) for (let j = cy - rad; j <= cy + rad; j++) {
      if (skipIn && Math.abs(i - cx) < rad && Math.abs(j - cy) < rad) continue;
      const l = net.grid.get(net.key(i, j)); if (!l) continue;
      for (const it of l) {
        const A = it.e.pts[it.i], B = it.e.pts[it.i + 1], dx = B.x - A.x, dy = B.y - A.y, L2 = dx * dx + dy * dy || 1;
        const t = clamp(((x - A.x) * dx + (y - A.y) * dy) / L2, 0, 1), qx = A.x + dx * t, qy = A.y + dy * t;
        const dist = Math.hypot(x - qx, y - qy);
        if (!best || dist < best.dist) best = { e: it.e, i: it.i, t, qx, qy, dist };
      }
    }
  };
  scan(1, false);
  if (!best || best.dist > C) scan(2, true);
  if (!best) return null;
  const A = best.e.pts[best.i], B = best.e.pts[best.i + 1], r = RT(A.a);
  best.s = A.s + (B.s - A.s) * best.t;
  best.d = (x - best.qx) * r[0] + (y - best.qy) * r[1];
  best.p = best.t < 0.5 ? A : B;
  return best;
}
