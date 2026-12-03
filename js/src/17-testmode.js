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
  let target = Math.min(p.limit, 140) - 6 + (AP.skip.has("speed") ? 32 : 0);   // no-limit stretch (999): cruise at ~134
  // look ahead for curvature
  for (let k = 5; k < 60; k += 5) {
    const q = sampleAt(P.s + k), dA = Math.abs(wrapA(q.ta - p.ta));
    if (dA > 0.05) target = Math.min(target, Math.max(16, 3.6 * Math.sqrt((2.6 * k) / (dA + 0.01)) ));
    const lim = Math.min(q.limit, 140) - 6 + (AP.skip.has("speed") ? 32 : 0); if (lim < target && k < 45) target = Math.min(target, lim + k * 0.6);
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
    if (g < 45) target = Math.min(target, Math.max(0, (g - 3 - (CAR.len - 4.6)) * 2.2));   // longer / quicker cars keep a bit more room
    { // safety net: any car straight ahead within 40 m (also inside junctions / slowing to turn off) keeps us back
      const f = F(P.a), r = RT(P.a);
      for (const o of TF.V) { if (o.isPlayer || o.on === false) continue;
        for (const tt of [0, 0.8, 1.6]) {   // where it is now and where it will be (a car turning across our path)
          const of = o.a !== undefined ? F(o.a) : [0, 0], ox = o.x + of[0] * (o.v || 0) * tt, oy = o.y + of[1] * (o.v || 0) * tt;
          const dx = ox - P.x, dy = oy - P.y, fw = dx * f[0] + dy * f[1], lat = Math.abs(dx * r[0] + dy * r[1]);
          if (fw > 0 && fw < 40 && lat < 2.4) target = Math.min(target, Math.max(0, (fw - CAR.len / 2 - 5 - P.v * tt) * 2.2)); } } }
    const ap = approachOf();
    if (ap && ap.dn < 18) {
      const n = ap.n, ctl = n.kind === "ring" ? "ring" : n.ctl[ap.e.id] || "prio";
      const W = RT_.juncs.find((q) => q.n === n && q.inE === ap.e);
      const minorGo = ctl === "none" || ctl === "ring" || (ctl === "stop" && (n.minV ?? 99) <= 1);
      if (minorGo && (tfPrioConflict(n, ap.e, me, TF.V) || (ctl !== "ring" && boxBusy(n, ap.e, me, TF.V)))) stopAt(P.s + ap.dn - 1.6, "tf");   // give way: also wait while someone is crossing the box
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

