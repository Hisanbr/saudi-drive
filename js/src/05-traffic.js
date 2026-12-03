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
  const opts = n.edges.filter((o) => !(o.def && o.def.private) && (o !== c.e || (n.kind === "ring" && n.edges.length === 1)) && !(o.oneway && o.oneway !== edgeEnd(o, n).away) && !n.bans.some((b) => b.from === c.e && b.to === o));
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
  const c = { kind: "car", role: "net", mesh: m, slowLook: !!(look && look.model === "van"), active: false, x: 0, y: 0, a: 0, v: 0, e: null, dir: 1, s: 0, k: 0, mode: "edge", u: 0, nx: null, stopT: 0, stopped: false, v0: 0.85,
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
        if (this.kf === undefined || this.kf === null) this.kf = this.k;
        if (e.pts[0].type === "freeway") tfHighway(this, e, dt);   // v0.37: lane changes, overtaking, keep right, flashing
        else this.kf = this.k;
        pos = ePos(e, this.s, this.dir, edgeEnd(e, n).p.off - LANE * this.kf);
        lim = Math.min(e.lim[pos.p.i], 150) / 3.6;   // no-limit stretch: traffic cruises up to ~150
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
      const sig = this.lcSig ? this.lcSig : this.nx && (this.mode === "node" || (this.dir > 0 ? this.e.len - this.s : this.s) < 40) ? (this.nx.turn === "R" ? 1 : this.nx.turn === "L" ? -1 : 0) : 0;
      // v0.35: after you crash into it, it stops with its hazard lights on (both sides blink), honks once, then drives on
      if (this.crashT > 0) { this.crashT -= dt; dStop = 0.1; if (!this.honked && this.crashT < 5.2) { this.honked = true; honkAt(this.x, this.y, true); } }
      const haz = this.crashT > 0, blinkOn = Math.floor(performance.now() / 380) % 2 === 0, blink = (sig || haz) && blinkOn, shown = haz ? (blinkOn ? 2 : 0) : blink ? sig : 0;
      if (this.sigShown !== shown) { this.sigShown = shown; ind.forEach((b) => b.material.color.setHex(shown === 2 || b.userData.side === shown ? 0xffa000 : 0x5a3a10)); }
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
          const nx = this.nx; this.e = nx.to; this.dir = nx.away; this.k = nx.k; this.kf = nx.k; this.s = nx.away > 0 ? 0.5 : nx.to.len - 0.5; this.mode = "edge"; this.nx = null;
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
    const e = NP.e && NP.e.len > 1500 && rnd() < 0.75 ? NP.e : NET.edges[(rnd() * NET.edges.length) | 0]; if (e.len < 30 || (e.def && e.def.private)) continue;   // long roads (the highway): most cars around you
    const s = 8 + rnd() * (e.len - 16);
    let dir = rnd() < 0.5 ? 1 : -1; if (e.oneway) dir = e.oneway;
    const n = dir > 0 ? e.n1 : e.n0, lanes = lanesOf(e.pts[0]), k = lanes >= 2 && (e.works || []).some((w) => w.dir === dir) ? 1 : (rnd() * lanes) | 0, p = ePos(e, s, dir, edgeEnd(e, n).p.off - LANE * k);
    const d = Math.hypot(p.x - P.x, p.y - P.y);
    if (d < (near ? 40 : 120) || d > 380) continue;
    if (TF.cars.some((o) => o.active && Math.hypot(o.x - p.x, o.y - p.y) < 14) || Math.hypot(p.x - P.x, p.y - P.y) < 30) continue;
    const fw = e.pts[0].type === "freeway", slow = fw && c.slowLook;
    Object.assign(c, { active: true, e, s, dir, k: slow ? 0 : k, kf: slow ? 0 : k, lcT: 0, lcSig: 0, mode: "edge", u: 0, nx: null, stopped: false, stopT: 0, v: Math.min(e.lim[p.p.i], 130) / 3.6 * 0.8, v0: slow ? 0.62 + rnd() * 0.08 : fw ? 0.82 + rnd() * 0.3 : 0.78 + rnd() * 0.17, x: p.x, y: p.y, a: p.h });
    c.pers = pickPers(); c.leftT = 0; c.toldStub = false; c.flashed = false;
    { const dr = ((window.TUNING && window.TUNING.highway) || {}).normalDrift || [45, 90]; c.driftT = dr[0] + persRnd() * (dr[1] - dr[0]); }
    c.mesh.visible = true; place(c.mesh, p.x, p.y, p.h);
    return;
  }
}
// ---- v0.37 highway behaviour (freeway edges): overtake slower cars on the LEFT, return to the right when there is room,
// vans/trucks keep right and slow, fast cars flash their lights when you dawdle in the left lanes.
function laneOccupied(e, dir, s, kk, back, ahead, me) {
  for (const o of TF.cars) { if (!o.active || o === me || o.e !== e || o.dir !== dir || o.mode !== "edge") continue; const d = (o.s - s) * dir; if (d > -back && d < ahead && Math.abs((o.kf ?? o.k) - kk) < 0.75) return o; }
  if (NP.e === e && NP.dir === dir && !NP.node && NP.li !== null && NP.li !== undefined) { const kp = NP.lanes - 1 - NP.li, d = (NP.s - s) * dir; if (d > -back && d < ahead && Math.abs(kp - kk) < 0.75) return { isPlayer: true, v: Math.abs(P.v) }; }
  return null;
}
// v0.40 driver personalities on the freeway (data: js/tuning.js highway): polite ones keep right by themselves, normal ones
// stay in their lane until you flash or honk behind them (or drift right after a long while), stubborn ones never move.
let persSeed = 4242; const persRnd = () => ((persSeed = (persSeed * 16807) % 2147483647) / 2147483647);   // own stream: traffic randomness unchanged
function pickPers() { const H = (window.TUNING && window.TUNING.highway) || {}, r = persRnd(); return r < (H.polite ?? 0.15) ? "polite" : r < (H.polite ?? 0.15) + (H.normal ?? 0.78) ? "normal" : "stubborn"; }
function tfHighway(c, e, dt) {
  c.leftT = c.k > 0 ? (c.leftT || 0) + dt : 0;
  const lanes = lanesOf(e.pts[0]);
  if (Math.abs(c.kf - c.k) > 0.01) { c.kf += Math.sign(c.k - c.kf) * Math.min(Math.abs(c.k - c.kf), dt * 0.33); c.lcSig = c.k > c.kf ? -1 : 1; return; }   // moving across (~3 s per lane), signalling
  c.kf = c.k; c.lcSig = 0;
  c.lcT = (c.lcT || 0) - dt; if (c.lcT > 0) return; c.lcT = 0.8 + Math.random() * 0.6;
  const want = Math.min(e.lim[Math.round((c.s / e.len) * (e.pts.length - 1))] || 120, 150) / 3.6 * c.v0;
  const lead = laneOccupied(e, c.dir, c.s, c.k, 0.1, 45, c);
  const pers = c.pers || "normal";
  // v0.40: you flash (or honk) behind a car in a left lane -> polite / normal drivers move over when there is room; stubborn ones don't
  const asked = RUN.t - (TF.askT ?? -99) < 2 && c.k > 0 && NP.e === e && NP.dir === c.dir && !NP.node && NP.li != null;
  if (asked) { const d = (c.s - NP.s) * c.dir, kp = NP.lanes - 1 - NP.li; if (d > 3 && d < 70 && Math.abs(kp - c.k) < 0.6) {
    if (pers === "stubborn") { if (!c.toldStub) { c.toldStub = true; HUD.banner("😤 This driver will not move over. Stay patient and keep your distance — passing on the right is a fine.", 3.5); } }
    else if (!laneOccupied(e, c.dir, c.s, c.k - 1, 10, 25, c)) { c.k -= 1; c.flashed = true; return; } } }
  if (lead && (lead.v || 0) < want - 2 && c.k < lanes - 1 && !c.slowLook && !laneOccupied(e, c.dir, c.s, c.k + 1, 18, 30, c)) { c.k += 1; return; }   // overtake on the left
  const keepsRight = pers === "polite" || (pers === "normal" && c.leftT > (c.driftT || 60));
  if (c.k > 0 && keepsRight && !laneOccupied(e, c.dir, c.s, c.k - 1, 14, 70, c)) { c.k -= 1; return; }   // keep right when there is room
  // flash a slow player sitting in a left lane in front of us
  const pl = laneOccupied(e, c.dir, c.s, c.k, 0.1, 30, c);
  if (pl && pl.isPlayer && c.k > 0 && Math.abs(P.v) < want - 3 && RUN.t - (TF.flashT || -99) > 25) { TF.flashT = RUN.t; c.flashT = 1.2; HUD.banner("🔦 The car behind is flashing its lights: keep right unless you are overtaking.", 3); }
}
// test hook: put a traffic car on road e at s metres, driving direction dir, lane k (0 = right lane)
function tfPut(eid, s, dir, k = 0, pers = "normal") {
  const c = TF.cars.find((q) => !q.active) || TF.cars[TF.cars.length - 1], e = NET.edges[eid];
  const n = dir > 0 ? e.n1 : e.n0, p = ePos(e, s, dir, edgeEnd(e, n).p.off - LANE * k);
  Object.assign(c, { active: true, e, s, dir, k, kf: k, lcT: 0, mode: "edge", u: 0, nx: null, stopped: false, stopT: 0, v: 8, v0: 0.85, x: p.x, y: p.y, a: p.h, pers, leftT: 0, toldStub: false, flashed: false });
  c.mesh.visible = true; place(c.mesh, p.x, p.y, p.h); return c;
}
function tfInit() {
  TF.on = FREE && !PRACTICE; if (!TF.on) return;
  for (let i = 0; i < TF.max; i++) { const c = tfMakeCar(i); TF.cars.push(c); AG.push(c); }
}
function tfReset() { if (!TF.on) return; TF.cars.forEach((c) => c.reset()); for (let i = 0; i < TF.max; i++) tfSpawn(true); }
function tfUpdate(dt) {
  if (!TF.on) return;
  TF.V = tfVehicles();
  if (IN.flash || IN.horn) TF.askT = RUN.t;   // v0.40: flash / honk = asking the car ahead to move over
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

