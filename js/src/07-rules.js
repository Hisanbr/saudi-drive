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
// v0.38: doing it right — a soft chime + green tick, only when a situation really tested you; each kind at most
// about once a minute (so it stays special). Counted on the result screen.
function good(key, text) {
  if (RUN.over || state !== "play" || AUTO) return;
  RUN.goodT = RUN.goodT || {}; RUN.good = (RUN.good || 0) + 1;
  if (RUN.t - (RUN.goodT[key] ?? -99) < 50) return;
  RUN.goodT[key] = RUN.t; HUD.good(text); goodChime();
}
function mistake(key, extra = {}) {
  const once = extra.once || key;
  if (seen(once) || RUN.over) return;
  RUN.done.add(once); RUN.doneT[once] = RUN.t;
  const m = MIST[key]; if (!m || RUN.god) return;
  RUN.mistakes.push({ key, en: m.en, where: pieceName(P.s) }); HUD.mistake(m); vibrate(60);
}
// v0.37 highway rules (freeway roads): overtaking on the right = fine; dawdling in the left lanes with the right lane
// free = mistake; closer than ~1 s behind the car ahead for 3 s = mistake (the 2-second rule).
function highwayRules(dt) {
  if (!NP.e || NP.node || NP.p.type !== "freeway" || NP.li === null || NP.li === undefined) { T.keep = T.tail = 0; return; }
  const e = NP.e, dir = NP.dir, kp = NP.lanes - 1 - NP.li, v = Math.abs(P.v);
  let ahead = null, passingSomeone = false, rightFree = kp > 0;
  for (const o of TF.cars) {
    if (!o.active || o.e !== e || o.dir !== dir || o.mode !== "edge") continue;
    const d = (o.s - NP.s) * dir, ok = o.kf ?? o.k;
    if (Math.abs(ok - kp) < 0.6 && d > 0 && (!ahead || d < ahead.d)) ahead = { o, d };
    if (ok < kp - 0.4 && d > -15 && d < 90) { rightFree = false; if (d < 40 && (o.v || 0) < v) passingSomeone = true; }
    // overtaking on the right: a car in a lane to your LEFT goes from ahead of you to behind you
    const rel = d, prev = o.relP; o.relP = rel;
    if (ok > kp + 0.6 && prev !== undefined && prev > 1 && rel <= 1 && v > (o.v || 0) + 1 && v > 12) fine("rightpass", { once: "rp" + TF.cars.indexOf(o) + ":" + Math.floor(RUN.t / 30) });
  }
  if (ahead && v > 16) { const gap = ahead.d - CAR.len / 2 - 2.3, hw = gap / v; T.tail = hw < 1.0 ? (T.tail || 0) + dt : 0; } else T.tail = 0;
  if (T.tail > 3) { T.tail = -20; mistake("tailgate", { once: "tg" + Math.floor(RUN.t / 20) }); }
  T.keep = rightFree && !passingSomeone && v > 15 ? (T.keep || 0) + dt : 0;
  if (T.keep > 20) { T.keep = -40; mistake("keepright", { once: "kr" + Math.floor(RUN.t / 60) }); }
}
// v0.35: you are NOT sent back any more after hitting something. Walls/kerbs: the car bounces back to where it just was
// and stops. Only driving far off the road (or out of the map) still puts you back on the road.
function accident(what, o = {}) {
  if (RUN.over || T.accident > 0 || RUN.t - (T.lastAcc || -99) < 1.5) return;
  T.lastAcc = RUN.t;
  const wall = /kerb|wall|island/.test(what), reset = !wall && !o.stay;
  if (reset) T.accident = 1.6;
  RUN.mistakes.push({ key: "accident", en: "Accident — " + what, where: pieceName(P.s) });
  HUD.mistake({ en: "Accident!", tip: what + (reset ? (FREE ? ". Your car is put back on the road." : ". Back to the last checkpoint.") : ".") }, true);
  vibrate([200, 80, 200]); shake = 0.6; playOnce("impact", 0.6); soundBump(1.2);
  if (wall && SAFE.ok) { P.x = SAFE.x; P.y = SAFE.y; P.a = SAFE.a; P.v = -Math.sign(P.v) * Math.min(1.5, Math.abs(P.v) * 0.15); }
  else P.v = 0;
}
// last good position (0.25 s ago, on the road): where a wall bounces you back to
const SAFE = { ok: false, x: 0, y: 0, a: 0, t: 0, q: [] };
function trackSafe(dt) {
  SAFE.t += dt; if (SAFE.t < 0.05) return; SAFE.t = 0;
  SAFE.q.push({ x: P.x, y: P.y, a: P.a }); if (SAFE.q.length > 6) { const s0 = SAFE.q.shift(); Object.assign(SAFE, s0); SAFE.ok = true; }
}
// v0.35: crashing into a car or truck is physical — you are pushed out of it, lose speed (bounce), get spun if the hit
// is off-centre; the other car stops with its hazards on and honks. Small taps = a mistake, real hits = an accident.
function crash(o, hit) {
  const f = F(P.a), r = RT(P.a), of = F(o.a || 0), ov = o.v || 0;
  const vmx = f[0] * P.v + (P.push ? P.push[0] : 0), vmy = f[1] * P.v + (P.push ? P.push[1] : 0);
  const vrx = vmx - of[0] * ov, vry = vmy - of[1] * ov, vn = vrx * hit.nx + vry * hit.ny;   // < 0 = closing
  // push out of the other car (it is heavier for the game: it barely moves)
  P.x += hit.nx * (hit.pen + 0.02); P.y += hit.ny * (hit.pen + 0.02);
  if (vn >= -0.05) return;   // already separating: just resting against it
  const heavy = o.kind === "truck" ? 0.95 : 0.65, J = -(1 + 0.25) * vn * heavy;   // bounce (restitution 0.25)
  const nvx = vmx + J * hit.nx, nvy = vmy + J * hit.ny;
  P.v = nvx * f[0] + nvy * f[1];                       // forward part stays your speed
  const lat = nvx * r[0] + nvy * r[1]; P.push = [r[0] * lat, r[1] * lat];   // sideways part: you slide, then grip
  // spin: an off-centre hit turns the car (contact point vs your centre)
  const cx = hit.A[0] - P.x, cy = hit.A[1] - P.y, torque = cx * (J * hit.ny) - cy * (J * hit.nx);
  P.spin = clamp((P.spin || 0) - torque * 0.35, -2.2, 2.2);
  const kmh = Math.abs(vn) * 3.6;
  if (o.role === "net") { o.v *= 0.3; o.crashT = 6; o.honked = false; }
  else if (o.v !== undefined) o.v *= 0.3;
  shake = clamp(kmh / 40, 0.15, 0.7); soundBump(clamp(kmh / 25, 0.3, 1.4)); if (kmh > 8) playOnce("impact", clamp(kmh / 50, 0.2, 0.7));
  vibrate(kmh > 8 ? [120, 60, 120] : 40);
  if (RUN.t - (T.lastCrash || -99) < 2) return;        // one penalty per crash, not per frame
  T.lastCrash = RUN.t;
  const what = "You crashed into a " + (o.kind === "truck" ? "truck" : "car");
  if (kmh < 10) mistake("tap", { once: "tap" + Math.floor(RUN.t / 10) });
  else { RUN.mistakes.push({ key: "accident", en: "Accident — " + what, where: pieceName(P.s) }); HUD.mistake({ en: "Accident!", tip: `${what} at ${Math.round(kmh)} km/h. Keep your distance.` }, true); }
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
  else if (ctl === "stop") good("stop", "Full stop at the STOP sign");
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
    else if (tk === "R" || tk === "L") good("turnsig", "Signalled before the turn");
    if (NP.lanesIn >= 2 && NP.liIn != null && ((tk === "L" && NP.liIn !== 0) || (tk === "R" && NP.liIn !== NP.lanesIn - 1))) mistake("wronglane", { once: "wl" + n.nid + ":" + RUN.t.toFixed(0) });
    if (tk !== "S") NP.cancel = 6;
  }
  if (n.kind === "ring") {
    if (from && NP.ringT - NP.ringSig > 16) fine("signal", { once: "rs" + n.nid, en: "No right signal when leaving the roundabout" });
    else if (from) good("ringsig", "Signalled out of the roundabout");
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
// v0.40 off-road: leaving a rural road or highway into the sand is no accident any more — the sand holds the car back and a
// chip says "Return to the road". Only city kerbs/walls and the edge of the map still stop you.
const OFFR = { rural: false, off: false };
function networkRules(dt, kmh) {
  if (openIn(P.x, P.y)) { OFFR.off = false; netTrack(); T.shoulder = T.cross = T.left = T.wrong = T.opp = 0; return; }   // v0.38: the practice lot is open asphalt
  const pe = NP.e, ps = NP.s, pn = NP.node;
  const prevNode = netTrack();
  if (NP.e && NP.e === pe && !NP.node && !pn && ps !== NP.s) {   // passing a zebra crossing or a speed bump on this road
    for (const c of NP.e.crossings || []) if ((ps - c.s) * (NP.s - c.s) <= 0 && c.walker && c.walker.onRoad()) fine("pedestrian", { once: "pd" + NP.e.id + ":" + Math.round(c.s) });
    for (const b of NP.e.bumps || []) if ((ps - b.s) * (NP.s - b.s) <= 0) { bump = 0.35; bumpAmp = clamp((kmh - 6) / 30, 0, 1.4); soundBump(bumpAmp); if (kmh > 30) mistake("bump", { once: "bp" + NP.e.id + ":" + Math.round(b.s) }); }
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
    T.cross = T.left = T.wrong = 0; if (!NP.node && NP.dist > 1e8 && !OFFR.rural) accident("You drove off the road");
    OFFR.off = !NP.node && NP.dist > 1e8 && OFFR.rural;
    cornerKerb(dt); return;
  }
  // ---- on a road (route or not, either direction)
  const p = NP.p, e = NP.e, dl = NP.dl, hw = p.hw, pid = p.pi;
  OFFR.rural = !URBAN(p.type); OFFR.off = OFFR.rural && Math.abs(dl) > hw + 2.5;
  // only the very end of a road (where the junction box starts) is unclear; beside the road the pavement is the pavement
  const nearCorner = NP.dist > hw && (NP.s < 1.5 || NP.s > e.len - 1.5) && NET.nodes.some((n) => (n.kind === "junction" && Math.hypot(P.x - n.cx, P.y - n.cy) < n.B * 1.45 + 6) || (n.kind === "ring" && Math.hypot(P.x - n.cx, P.y - n.cy) < n.Ro + n.ST + 6));
  if (nearCorner) cornerKerb(dt);
  if (!nearCorner) {
    T.shoulder = dl > hw + 0.55 ? T.shoulder + dt : 0;
    if (T.shoulder > 0.7) fine("shoulder", { once: "sh" + pid });
    if (URBAN(p.type) && dl > hw + walkW(p.type) + 1.2) accident("You hit the kerb and a wall");   // v0.40: rural roads / highways: the sand slows you, no reset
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
        else if (p.type === "freeway" && li > NP.li && li === lanes - 1) good("keepright", "Back to the right lane, signalled");
        else good("lanesig", "Signalled the lane change");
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
  // v0.38 good job: the limit dropped and you brought your speed under it within ~10 s
  if (lim < (T.limPrev ?? lim) && kmh > lim + 3) T.drop = RUN.t;
  T.limPrev = lim;
  if (T.drop != null) { if (kmh <= lim + 1) { good("slowdown", `Slowed down for the ${lim} limit`); T.drop = null; } else if (RUN.t - T.drop > 10) T.drop = null; }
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
  WORLD.bumps.forEach((b) => { if (crossed(b.s)) { bump = 0.35; bumpAmp = clamp((kmh - 6) / 30, 0, 1.4); soundBump(bumpAmp); if (kmh > 30) mistake("bump", { once: "bp" + b.s }); } });
  // horn
  hornAudio(IN.horn && state === "play");
  if (IN.horn && (NP.zone & ZB.nohorn)) fine("horn", { once: "hn" + (NP.p ? NP.p.pi : 0) });
  // no stopping
  T.nostop = (NP.zone & ZB.nostop) && !NP.node && kmh < 1 ? T.nostop + dt : 0;
  if (T.nostop > 2.5) fine("nostop", { once: "ns" + (NP.e ? NP.e.id : 0) + ":" + Math.round(NP.s / 50) });
  // minimum speed
  T.min = (NP.zone & ZB.minspeed) && !OFFR.off && kmh < 60 && kmh > 0 ? T.min + dt : 0;   // v0.40: not while off the road in the sand
  if (T.min > 6) mistake("minspeed", { once: "ms" });
  highwayRules(dt);
  // collisions
  const me = circlesOf({ kind: "car", x: P.x, y: P.y, a: P.a });
  for (const o of AG) {
    if (!o.mesh.visible) continue;
    if (Math.abs(o.x - P.x) > 12 || Math.abs(o.y - P.y) > 12) continue;
    const cs = circlesOf(o);
    let hit = null;
    for (const A of me) for (const B of cs) { const dx = A[0] - B[0], dy = A[1] - B[1], d = Math.hypot(dx, dy), pen = A[2] + B[2] - d; if (pen > 0 && (!hit || pen > hit.pen)) hit = { A, B, pen, nx: d > 1e-6 ? dx / d : 1, ny: d > 1e-6 ? dy / d : 0 }; }
    if (hit) { if (o.kind === "car" || o.kind === "truck") crash(o, hit); else accident(o.kind === "ped" ? "You hit a pedestrian" : "You hit a camel", { stay: true }); break; }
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
  const out = P.x < BOUNDS.x0 || P.x > BOUNDS.x1 || P.y < BOUNDS.y0 || P.y > BOUNDS.y1 || (FREE && !nodeAt(NET, P.x, P.y) && !nearestEdge(NET, P.x, P.y) && !openIn(P.x, P.y) && !OFFR.rural);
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
  Object.assign(P, { x: p.x + r[0] * dl, y: p.y + r[1] * dl, a: h, v: 0, steer: 0, gear: P.park ? 0 : 1, sel: P.park ? "P" : "D", ind: 0 });
  P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s;
  netReset(); T.accident = 0; respawnT = 0; P.push = null; P.spin = 0; SAFE.q = []; SAFE.ok = false;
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
  Object.assign(P, { x: q.x, y: q.y, a: q.a, v: 0, steer: 0, gear: P.park ? 0 : 1, sel: P.park ? "P" : "D", ind: 0 });
  P.idx = q.p.i; P.loc = locate(P.x, P.y, P.idx); P.s = P.loc.s;
  RT_.juncs.forEach((J) => { if (J.s0 > s) { J.minV = 99; J.sigL = J.sigR = false; if (J.light) J.light = null; } });
  netReset();
  AG.forEach((o) => { if (o.role !== "ring") o.reset(); });
  T.accident = 0; respawnT = 0; P.push = null; P.spin = 0; SAFE.q = []; SAFE.ok = false;
}

