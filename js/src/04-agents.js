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
