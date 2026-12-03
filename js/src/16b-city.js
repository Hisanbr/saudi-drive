// =====================================================================
// CITY (v0.36, free drive in Jeddah): street addresses, full-screen map + destination GPS, the owner's landmarks
// (Al-Habib Press, the palace with its garage), and things to do: food deliveries and hitchhikers.
// Rewards are stars (no money). Data: js/places-jeddah.js (named places), map-jeddah.js (roads).
// =====================================================================
const CITY_ON = FREE && !JM && !PRACTICE;
// ---- addresses: a number from the distance along the street (odd on the right going from its first junction, even on the left)
const addrNum = (t) => { const k = Math.floor(t.s / 14); return t.dir > 0 ? 2 * k + 1 : 2 * k + 2; };
const addrOf = (t) => `No. ${addrNum(t)}, ${t.e.name || "Street"}`;
const placeSpot = (pl) => { try { return spot(pl.road); } catch (e) { return null; } };
// ---- navigation in free drive: a GPS route to any spot, a green marker, arrival when you stop next to it
const NAV = { on: false, t: null, label: "", kind: "", onArrive: null, marker: null, base: null };
function navSaveBase() { if (!NAV.base) NAV.base = { R: R.slice(), juncs: RT_.juncs, rings: RT_.rings, mans: RT_.mans, total: RT_.total }; }
function navGo(t, label, kind = "place", onArrive = null) {
  navSaveBase();
  NAV.t = t; NAV.label = label; NAV.kind = kind; NAV.onArrive = onArrive; NAV.on = true;
  TARGET = t;
  const from = NP.e && !NP.node ? { e: NP.e, dir: NP.dir, s: NP.s } : CRUMB.at || { e: NET.spawn.e, dir: NET.spawn.dir, s: NET.spawn.s };
  if (!setRoute(from)) { HUD.banner("No route found from here: drive onto a street and try again.", 3); }
  navMarker();
  return true;
}
function navClear() {
  NAV.on = false; NAV.t = null; NAV.onArrive = null; TARGET = null;
  if (NAV.base) { R.length = 0; NAV.base.R.forEach((p) => R.push(p)); Object.assign(RT_, { juncs: NAV.base.juncs, rings: NAV.base.rings, mans: NAV.base.mans, total: NAV.base.total }); P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s; }
  if (NAV.marker) NAV.marker.visible = false;
}
function navMarker() {
  if (!NAV.marker) {
    NAV.marker = new THREE.Group();
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(2.4, 2.4, 2.2, 24, 1, true), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.35, side: THREE.DoubleSide, depthWrite: false }));
    ring.position.y = 1.1; NAV.marker.add(ring);
    const pad = new THREE.Mesh(new THREE.CircleGeometry(2.4, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.45, depthWrite: false })); pad.position.y = 0.06; NAV.marker.add(pad);
    scene.add(NAV.marker);
  }
  const t = NAV.t, q = ePos(t.e, t.s, t.dir, edgeEnd(t.e, t.dir > 0 ? t.e.n1 : t.e.n0).p.off);
  NAV.marker.position.copy(V3(q.x, q.y, 0)); NAV.marker.visible = true;
}
function navArrived() {
  const t = NAV.t; if (!t || NP.node || NP.e !== t.e) return false;
  return Math.abs(NP.s - t.s) < 12 && Math.abs(P.v) < 0.6;
}
// ---- the owner's landmarks: Al-Habib Press (shop with its lit logo sign) and the palace (walls, gate, fountain, garage)
const LANDMARKS = [];
if (CITY_ON || FREE) (window.PLACES || []).forEach((pl) => {
  if (pl.kind !== "press" && pl.kind !== "palace") return;
  const t = placeSpot(pl); if (!t) return;
  LANDMARKS.push({ pl, t });
});
// areas kept free of the ordinary buildings (checked by buildScenery)
const RESERVED = [];
function reserveLandmarks() {
  if (FREE) RESERVED.push({ rect: [PRACT_LOT[0] - 25, PRACT_LOT[1] + 25, PRACT_LOT[2] - 25, PRACT_LOT[3] + 25] });   // v0.38 practice lot stays clear
  for (const L of LANDMARKS) {
    if (L.pl.kind === "press") { const q = ePos(L.t.e, L.t.s, L.t.dir, 0), p = q.p, o = p.hw + walkW(p.type) + 9; const r = RT(q.h); L.c = { x: q.x + r[0] * o, y: q.y + r[1] * o, a: q.h }; RESERVED.push({ x: L.c.x, y: L.c.y, r: 16 }); }
    if (L.pl.kind === "palace") RESERVED.push({ rect: [530, 790, 215, 540] });   // the palace grounds east of Al-Mohammadiyah Street
  }
}
const isReserved = (x, y, rad = 0) => RESERVED.some((q) => q.rect ? x > q.rect[0] - rad && x < q.rect[1] + rad && y > q.rect[2] - rad && y < q.rect[3] + rad : Math.hypot(q.x - x, q.y - y) < q.r + rad);
const LOGO = { img: null };
function buildLandmarks() {
  for (const L of LANDMARKS) {
    if (L.pl.kind === "press") buildPress(L);
    if (L.pl.kind === "palace") buildPalace(L);
  }
}
function signTexture(draw, w = 1024, h = 256) {
  const cv = document.createElement("canvas"); cv.width = w; cv.height = h; const c = cv.getContext("2d"); draw(c, w, h);
  const t = new THREE.CanvasTexture(cv); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t;
}
function buildPress(L) {
  const g = new THREE.Group(), c = L.c, W = 20, D = 14, H = 9;
  const wallM = new THREE.MeshStandardMaterial({ color: 0xf2efe9, roughness: 0.8 }), darkM = new THREE.MeshStandardMaterial({ color: 0x1b1b1b, roughness: 0.5 });
  const body = new THREE.Mesh(new THREE.BoxGeometry(W, H, D), wallM); body.position.y = H / 2; g.add(body);
  // shop front: big glass + orange frame
  const glass = new THREE.Mesh(new THREE.PlaneGeometry(W - 4, 3.4), new THREE.MeshStandardMaterial({ color: 0x223040, roughness: 0.1, metalness: 0.5, emissive: 0x000000 })); glass.position.set(0, 2, -D / 2 - 0.02); glass.rotation.y = Math.PI; g.add(glass);
  const frame = new THREE.Mesh(new THREE.BoxGeometry(W - 3, 0.35, 0.3), new THREE.MeshStandardMaterial({ color: 0xff7a00 })); frame.position.set(0, 3.9, -D / 2 - 0.1); g.add(frame);
  // the sign: black board with the press logo (owner's lettering, orange) + English name + phone
  const tex = signTexture((cx, w, h) => {
    cx.fillStyle = "#111"; cx.fillRect(0, 0, w, h);
    cx.fillStyle = "#ff7a00"; cx.fillRect(0, h - 10, w, 10);
    if (LOGO.img) { const s = Math.min((w - 60) / LOGO.img.width, (h * 0.66) / LOGO.img.height); cx.drawImage(LOGO.img, (w - LOGO.img.width * s) / 2, 12, LOGO.img.width * s, LOGO.img.height * s); }
    cx.fillStyle = "#fff"; cx.font = "bold 34px system-ui, sans-serif"; cx.textAlign = "center"; cx.fillText("AL-HABIB DIGITAL PRINTING PRESS  ·  01840-986248", w / 2, h - 26);
  });
  const signM = new THREE.MeshStandardMaterial({ map: tex, emissiveMap: tex, emissive: 0xffffff, emissiveIntensity: 0.25, roughness: 0.6 });
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(W - 1, (W - 1) / 4), signM); sign.position.set(0, H - 2.3, -D / 2 - 0.25); sign.rotation.y = Math.PI; g.add(sign);
  // a pylon sign by the road so you see it from far
  const pyl = new THREE.Mesh(new THREE.BoxGeometry(0.5, 7, 0.5), darkM); pyl.position.set(W / 2 + 1, 3.5, -D / 2 - 4); g.add(pyl);
  const ps = new THREE.Mesh(new THREE.PlaneGeometry(6, 1.5), signM); ps.position.set(W / 2 + 1, 7.4, -D / 2 - 4); ps.rotation.y = Math.PI / 2; g.add(ps);
  const ps2 = ps.clone(); ps2.rotation.y = -Math.PI / 2; ps2.position.x += 0.02; g.add(ps2);
  place(g, c.x, c.y, c.a - Math.PI / 2);   // front (-z) faces the road
  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  scene.add(g); (WORLD.lit = WORLD.lit || []).push(signM); L.mesh = g;
}
function buildPalace(L) {
  const g = new THREE.Group();
  const stone = new THREE.MeshStandardMaterial({ color: 0xf3e6cc, roughness: 0.7 }), trim = new THREE.MeshStandardMaterial({ color: 0xc9a25a, roughness: 0.35, metalness: 0.6 });
  const lawn = new THREE.MeshStandardMaterial({ color: 0x5e9a44, roughness: 1 }), pave = new THREE.MeshStandardMaterial({ color: 0xd8cdb8, roughness: 0.9 });
  const water = new THREE.MeshStandardMaterial({ color: 0x4fb3d9, roughness: 0.05, metalness: 0.3 });
  const box = (w, h, d, m, x, y, z) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); o.position.set(x, y, -z); g.add(o); return o; };   // x east, z north (game y), y up
  // grounds: lawn, paving round the drive
  for (const [ya, yb] of [[232, 362], [378, 523]]) { const gl = new THREE.Mesh(new THREE.PlaneGeometry(232, yb - ya).rotateX(-Math.PI / 2), lawn); gl.position.set(662, 0.03, -(ya + yb) / 2); g.add(gl); }   // lawn both sides of the drive
  // compound wall (3 m) with a gate opening where Palace Drive comes in (x = 545)
  const X0 = 545, X1 = 780, Y0 = 230, Y1 = 525, T = 0.8, HW = 3;
  box(X1 - X0, HW, T, stone, (X0 + X1) / 2, HW / 2, Y0); box(X1 - X0, HW, T, stone, (X0 + X1) / 2, HW / 2, Y1);
  box(T, HW, Y1 - Y0, stone, X1, HW / 2, (Y0 + Y1) / 2);
  box(T, HW, 370 - 9 - Y0, stone, X0, HW / 2, (Y0 + 361) / 2); box(T, HW, Y1 - 379, stone, X0, HW / 2, (Y1 + 379) / 2);
  for (const y of [360.5, 379.5]) { box(1.6, 5.5, 1.6, stone, X0, 2.75, y); box(1.9, 0.5, 1.9, trim, X0, 5.7, y); }   // gate pillars
  // the palace: wide hall, raised centre with columns and a golden dome
  box(70, 12, 34, stone, 690, 6, 450); box(30, 18, 30, stone, 690, 9, 448);
  for (let i = 0; i < 8; i++) { const c = new THREE.Mesh(new THREE.CylinderGeometry(0.7, 0.8, 11, 12), stone); c.position.set(662 + i * 8, 5.5, -431); g.add(c); }
  box(66, 1, 4, trim, 690, 11.5, 431);
  const dome = new THREE.Mesh(new THREE.SphereGeometry(11, 24, 14, 0, Math.PI * 2, 0, Math.PI / 2), trim); dome.position.set(690, 18, -448); g.add(dome);
  // fountain on the lawn in front
  const fb = new THREE.Mesh(new THREE.CylinderGeometry(7, 7.4, 0.8, 32), stone); fb.position.set(625, 0.4, -415); g.add(fb);
  const fw = new THREE.Mesh(new THREE.CylinderGeometry(6.4, 6.4, 0.2, 32), water); fw.position.set(625, 0.82, -415); g.add(fw);
  const fc = new THREE.Mesh(new THREE.CylinderGeometry(0.6, 1, 3, 12), stone); fc.position.set(625, 2, -415); g.add(fc);
  // garage at the end of the drive (door faces the drive), with a sign
  box(22, 6, 18, stone, 672 + 9, 3, 370);
  const door = new THREE.Mesh(new THREE.PlaneGeometry(9, 4.2), new THREE.MeshStandardMaterial({ color: 0x3a3f45, roughness: 0.4, metalness: 0.5 })); door.position.set(670 - 0.02, 2.1, -370); door.rotation.y = -Math.PI / 2; g.add(door);
  const gs = signTexture((cx, w, h) => { cx.fillStyle = "#111"; cx.fillRect(0, 0, w, h); cx.fillStyle = "#c9a25a"; cx.font = "bold 120px system-ui, sans-serif"; cx.textAlign = "center"; cx.fillText("GARAGE", w / 2, h * 0.68); });
  const gm = new THREE.Mesh(new THREE.PlaneGeometry(8, 2), new THREE.MeshStandardMaterial({ map: gs, emissiveMap: gs, emissive: 0xffffff, emissiveIntensity: 0.3 })); gm.position.set(670 - 0.05, 5.2, -370); gm.rotation.y = -Math.PI / 2; g.add(gm);
  (WORLD.lit = WORLD.lit || []).push(gm.material);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = o.geometry.type !== "PlaneGeometry"; o.receiveShadow = true; } });
  scene.add(g); L.mesh = g;
}
// ---- jobs in free drive: food delivery + hitchhikers (stars, no money)
const JOBS = { del: null, hitch: SET.hitch !== false, hitchT: 40, hp: null, stars: 0, count: 0, food: 100, roughT: 0, last: "" };
function nearestPlace(kind) {
  let best = null, bd = 1e9;
  for (const pl of window.PLACES || []) { if (pl.kind !== kind) continue; const t = placeSpot(pl); if (!t) continue; const q = ePos(t.e, t.s, t.dir, 0), d = Math.hypot(q.x - P.x, q.y - P.y); if (d < bd) { bd = d; best = { pl, t }; } }
  return best;
}
function startDelivery() {
  if (JOBS.hp) hitchCancel();
  const r = nearestPlace("food"); if (!r) return;
  JOBS.del = { stage: "pickup", rest: r };
  navGo(r.t, "Pick up: " + r.pl.name, "pickup", () => {
    const tgt = randomSpot(P.x, P.y, 450, 1600);
    JOBS.del.stage = "drop"; JOBS.del.addr = tgt; JOBS.food = 100; JOBS.del.fines0 = RUN.fines.length;
    navGo(tgt, "Deliver to " + addrOf(tgt), "drop", deliverDone);
    JOBS.del.limit = Math.round(RT_.total / 8.3 + 45); JOBS.del.t = 0;
    HUD.banner(`🍔 Order picked up. Deliver to ${addrOf(tgt)} in ${fmtT(JOBS.del.limit)}. Drive smoothly!`, 4);
  });
  HUD.banner(`🍔 Food delivery: pick up the order at ${r.pl.name}.`, 3);
}
const fmtT = (s) => `${Math.floor(s / 60)}:${String(Math.max(0, Math.round(s % 60))).padStart(2, "0")}`;
function deliverDone() {
  const d = JOBS.del, late = d.t - d.limit, clean = RUN.fines.length === d.fines0;
  const st = late <= 0 && JOBS.food >= 85 && clean ? 3 : late <= 60 && JOBS.food >= 60 ? 2 : 1;
  JOBS.stars += st; JOBS.count++;
  HUD.banner(`${"⭐".repeat(st)} Delivered to ${addrOf(d.addr)}${late > 0 ? ` (${fmtT(late)} late)` : ""}. Food ${JOBS.food}%. Next order is ready at ${d.rest.pl.name}.`, 4.5);
  JOBS.last = `${st}★`;
  startDelivery();
}
function stopJobs() { JOBS.del = null; if (JOBS.hp) hitchCancel(); navClear(); }
// hitchhikers: someone waves at the kerb ahead; stop next to them legally (signal or hazards, where stopping is allowed)
function hitchSpawn() {
  if (!NP.e || NP.node || !URBAN(NP.p.type)) return;
  const e = NP.e, dir = NP.dir, s = NP.s + dir * (70 + Math.random() * 70);
  if (s < 25 || s > e.len - 25 || (e.oneway && e.oneway !== dir)) return;
  const i = Math.round((s / e.len) * (e.pts.length - 1)), p = e.pts[i];
  if (e.zone[i] & ZB.nostop) return;
  const q = ePos(e, s, dir, p.hw + 1.4);
  const m = pedMesh(0xf4f4f4); place(m, q.x, q.y, q.h - Math.PI / 2); scene.add(m);
  JOBS.hp = { e, dir, s, m, t: 0, stage: "wait" };
  HUD.banner("👋 Hitchhiker ahead on the right: signal, pull over and stop next to them.", 3);
}
function hitchCancel() { if (JOBS.hp && JOBS.hp.m) scene.remove(JOBS.hp.m); if (JOBS.hp && JOBS.hp.stage === "ride") navClear(); JOBS.hp = null; }
function hitchStep(dt) {
  const h = JOBS.hp;
  if (!h) {
    if (!JOBS.hitch || NAV.on || JOBS.del) return;
    JOBS.hitchT -= dt; if (JOBS.hitchT <= 0 && Math.abs(P.v) > 4) { JOBS.hitchT = 60 + Math.random() * 60; hitchSpawn(); }
    return;
  }
  if (h.stage === "wait") {
    h.t += dt; h.m.position.y = Math.abs(Math.sin(h.t * 6)) * 0.12;   // waving / hopping
    const same = NP.e === h.e && NP.dir === h.dir && !NP.node, d = same ? (h.s - NP.s) * h.dir : 999;
    if ((same && d < -15) || h.t > 90 || (!same && h.t > 20)) { hitchCancel(); return; }   // drove past / gone
    if (same && Math.abs(d) < 8 && Math.abs(P.v) < 0.5) {
      const signalled = RUN.t - NP.sigT[1] < 8 || P.haz;
      if (!signalled) mistake("nosigstop", { once: "hs" + Math.round(RUN.t) });
      scene.remove(h.m); h.stage = "ride"; JOBS.food = 100; h.fines0 = RUN.fines.length;
      const tgt = randomSpot(P.x, P.y, 400, 1400); h.addr = tgt;
      navGo(tgt, "Drop off at " + addrOf(tgt), "hitch", () => {
        const clean = RUN.fines.length === h.fines0, st = JOBS.food >= 85 && clean ? 3 : JOBS.food >= 60 ? 2 : 1;
        JOBS.stars += st; JOBS.count++; JOBS.last = `${st}★`;
        HUD.banner(`${"⭐".repeat(st)} "Thank you, brother!" Dropped off at ${addrOf(h.addr)}.`, 4);
        JOBS.hp = null; JOBS.hitchT = 50; navClear();
      });
      HUD.banner(`🙂 Passenger in. Take them to ${addrOf(tgt)}.`, 3.5);
    }
  }
}
// comfort: food / passenger aboard — hard braking, hard acceleration, sharp turns, crashes
function comfortStep(dt) {
  const aboard = (JOBS.del && JOBS.del.stage === "drop") || (JOBS.hp && JOBS.hp.stage === "ride");
  if (!aboard) return;
  if (JOBS.del && JOBS.del.stage === "drop") JOBS.del.t += dt;
  JOBS.roughT -= dt; if (JOBS.roughT > 0) return;
  const rough = FEEL.lon < -4.0 ? "hard braking" : FEEL.lon > 2.9 ? "hard acceleration" : Math.abs(FEEL.lat) > 4.2 ? "a sharp turn" : null;
  if (rough) { JOBS.food = Math.max(0, JOBS.food - 8); JOBS.roughT = 1.5; HUD.mistake({ en: JOBS.del ? "Careful with the food!" : "Passenger: that was rough!", tip: "Too much " + rough + ". " + JOBS.food + "%" }); }
}
let homeT = 0;
function cityStep(dt) {
  if (!CITY_ON) return;
  if (NAV.on) { checkReroute(dt); if (navArrived()) { const f = NAV.onArrive; NAV.on = false; if (NAV.marker) NAV.marker.visible = false; if (f) f(); else { HUD.banner(`📍 You have arrived: ${NAV.label.replace(/^Go to /, "")}.`, 3); navClear(); } } }
  hitchStep(dt); comfortStep(dt);
  // home: stop at the garage door at the end of Palace Drive -> the garage opens
  const pal = LANDMARKS.find((L) => L.pl.kind === "palace");
  if (pal) {
    const en = pal.t.e.n1.kind === "end" ? pal.t.e.n1 : pal.t.e.n0, ex = en.cx ?? en.x, ey = en.cy ?? en.y, near = Math.hypot(P.x - ex, P.y - ey) < 26;
    if (near && Math.abs(P.v) < 0.4 && !NAV.on && homeT >= 0) { homeT += dt; if (homeT > 1.2) { homeT = -1; openGarageHome(); } }
    else if (!near) homeT = 0;
  }
}
function openGarageHome() {
  try { localStorage.setItem("sdz.spawn", "palace"); } catch (e) {}
  hornAudio(false); for (const k in IN) IN[k] = 0;
  state = "garage"; document.body.dataset.state = "garage"; HUD.banner("🏠 Welcome home. Pick a car in your garage.", 3);
}
// ---- full-screen map: tap a place (or any street) to drive there; jobs panel
const BIG = { cv: null, base: null, view: null, pick: null };
function mapView() {
  const xs = NET.nodes.map((n) => n.cx ?? n.x), ys = NET.nodes.map((n) => n.cy ?? n.y);
  const x0 = Math.max(Math.min(...xs), -900) - 40, x1 = Math.min(Math.max(...xs), 900) + 40, y0 = Math.max(Math.min(...ys), -900) - 40, y1 = Math.min(Math.max(...ys), 900) + 40;   // the district (far turnarounds / Makkah Road run off the edge)
  const W = BIG.cv.width, H = BIG.cv.height, sc = Math.min(W / (x1 - x0), H / (y1 - y0));
  return { sc, ox: (W - (x1 - x0) * sc) / 2 - x0 * sc, oy: (H - (y1 - y0) * sc) / 2 + y1 * sc };
}
const mx = (v, x) => v.ox + x * v.sc, my = (v, y) => v.oy - y * v.sc;
const KIND_ICON = { mosque: "🕌", school: "🏫", hospital: "🏥", mall: "🛍️", food: "🍔", fuel: "⛽", park: "🌴", office: "🏢", market: "🛒", cafe: "☕", press: "🖨️", palace: "🏰", road: "🛣️" };
function drawBigMap() {
  const cv = BIG.cv, c = cv.getContext("2d"), v = (BIG.view = mapView());
  c.fillStyle = "#e9dcc2"; c.fillRect(0, 0, cv.width, cv.height);
  c.lineCap = c.lineJoin = "round";
  for (const pass of [0, 1]) NET.edges.forEach((e) => {
    const big = /avenue/.test(e.pts[0].type), hw = e.pts[0].hw;
    c.strokeStyle = pass ? (big ? "#ffffff" : "#f6f1e6") : "#b9aa8d"; c.lineWidth = Math.max(2, (hw * 2 + (pass ? 0 : 3)) * v.sc);
    c.beginPath(); e.pts.forEach((p, i) => (i ? c.lineTo(mx(v, p.x), my(v, p.y)) : c.moveTo(mx(v, p.x), my(v, p.y)))); c.stroke();
  });
  // route
  if (NAV.on) { c.strokeStyle = "#1e88e5"; c.lineWidth = 5; c.beginPath(); R.forEach((p, i) => (i ? c.lineTo(mx(v, p.x), my(v, p.y)) : c.moveTo(mx(v, p.x), my(v, p.y)))); c.stroke(); }
  // street names (longest edge of each name)
  c.font = "600 11px system-ui, sans-serif"; c.fillStyle = "#6b5b3e"; c.textAlign = "center";
  const named = {}; NET.edges.forEach((e) => { if (e.name && (!named[e.name] || e.len > named[e.name].len)) named[e.name] = e; });
  Object.values(named).forEach((e) => { const p = e.pts[(e.pts.length / 2) | 0]; c.save(); c.translate(mx(v, p.x), my(v, p.y)); let a = -p.a + Math.PI / 2; if (a > Math.PI / 2) a -= Math.PI; if (a < -Math.PI / 2) a += Math.PI; c.rotate(a); c.fillText(e.name, 0, -7); c.restore(); });
  // places
  BIG.marks = [];
  (window.PLACES || []).forEach((pl) => {
    const t = placeSpot(pl); if (!t) return; const q = ePos(t.e, t.s, t.dir, t.e.pts[0].hw + 6), x = mx(v, q.x), y = my(v, q.y);
    BIG.marks.push({ pl, t, x, y });
    c.beginPath(); c.arc(x, y, pl.star ? 15 : 12, 0, 7); c.fillStyle = pl.star ? "#ffb300" : "#fff"; c.fill(); c.lineWidth = 2; c.strokeStyle = pl.star ? "#7a4a00" : "#555"; c.stroke();
    c.font = (pl.star ? "17px" : "14px") + " system-ui"; c.fillText(KIND_ICON[pl.kind] || "📍", x, y + 5);
    if (pl.star) { c.font = "700 12px system-ui, sans-serif"; c.fillStyle = "#3b2a00"; c.fillText((pl.kind === "press" ? "★ " : "★ ") + pl.name, x, y - 20); c.fillStyle = "#6b5b3e"; }
  });
  if (NAV.on && NAV.t) { const q = ePos(NAV.t.e, NAV.t.s, NAV.t.dir, 0); c.fillStyle = "#2fd27a"; c.beginPath(); c.arc(mx(v, q.x), my(v, q.y), 9, 0, 7); c.fill(); }
  // you
  c.save(); c.translate(mx(v, P.x), my(v, P.y)); c.rotate(P.a); c.fillStyle = "#e53935"; c.strokeStyle = "#fff"; c.lineWidth = 2; c.beginPath(); c.moveTo(0, -11); c.lineTo(8, 9); c.lineTo(0, 4); c.lineTo(-8, 9); c.closePath(); c.fill(); c.stroke(); c.restore();
}
function openMap() {
  if (!CITY_ON) return;
  if (state === "play") togglePause();
  document.body.dataset.state = "map"; state = "map";
  BIG.cv = $("#bigMap"); const r = BIG.cv.getBoundingClientRect(); BIG.cv.width = Math.round(r.width); BIG.cv.height = Math.round(r.height);
  drawBigMap(); fillPlaceList(); mapPick(null);
}
function closeMap() { state = "play"; document.body.dataset.state = "play"; }
function fillPlaceList() {
  const L = $("#mapList"); L.innerHTML = "";
  const items = [...(window.PLACES || [])].sort((a, b) => (b.star ? 1 : 0) - (a.star ? 1 : 0));
  items.forEach((pl) => { const b = document.createElement("button"); b.className = "mplace" + (pl.star ? " star" : ""); b.textContent = `${KIND_ICON[pl.kind] || "📍"} ${pl.name}`; b.onclick = () => mapPick({ pl, t: placeSpot(pl) }); L.appendChild(b); });
  $("#jobDel").textContent = JOBS.del ? "🍔 Stop deliveries" : "🍔 Start food deliveries";
  $("#jobHitch").textContent = `👋 Hitchhikers: ${JOBS.hitch ? "on" : "off"}`;
  $("#jobStats").textContent = JOBS.count ? `Jobs done: ${JOBS.count} · stars ${JOBS.stars} (avg ${(JOBS.stars / JOBS.count).toFixed(1)}★)` : "Jobs done: 0";
}
function mapPick(m) {
  BIG.pick = m; const bar = $("#mapGo");
  if (!m) { bar.style.display = NAV.on ? "flex" : "none"; $("#mapGoT").textContent = NAV.on ? "Going to: " + NAV.label : ""; $("#mapGoB").textContent = "Cancel route"; return; }
  bar.style.display = "flex"; $("#mapGoT").textContent = (m.pl ? m.pl.name + " · " : "") + addrOf(m.t); $("#mapGoB").textContent = "▶ Go here";
}
function mapTap(ev) {
  const r = BIG.cv.getBoundingClientRect(), x = ev.clientX - r.left, y = ev.clientY - r.top, v = BIG.view;
  let best = null, bd = 26;
  for (const k of BIG.marks) { const d = Math.hypot(k.x - x, k.y - y); if (d < bd) { bd = d; best = k; } }
  if (best) return mapPick({ pl: best.pl, t: best.t });
  // any street: nearest point on the network
  const wx = (x - v.ox) / v.sc, wy = (v.oy - y) / v.sc, L = nearestEdge(NET, wx, wy);
  if (L && L.e && Math.hypot(L.p.x - wx, L.p.y - wy) < 40 && URBAN(L.p.type)) { const dir = L.e.oneway || 1; mapPick({ pl: null, t: { e: L.e, dir, s: clamp(L.p.s, 10, L.e.len - 10) } }); }
}
function mapGoBtn() {
  if (!BIG.pick) { stopJobs(); mapPick(null); drawBigMap(); fillPlaceList(); return; }
  const m = BIG.pick; stopJobs();
  navGo(m.t, "Go to " + (m.pl ? m.pl.name : addrOf(m.t)), "place");
  closeMap();
}
function cityUI() {
  if (!CITY_ON) return;
  document.body.classList.add("city");
  $("#mapBtn").onclick = openMap; $("#mapClose").onclick = closeMap; $("#mapGoB").onclick = mapGoBtn;
  $("#bigMap").addEventListener("pointerdown", mapTap);
  $("#jobDel").onclick = () => { if (JOBS.del) stopJobs(); else { startDelivery(); closeMap(); return; } fillPlaceList(); drawBigMap(); };
  $("#jobHitch").onclick = () => { JOBS.hitch = !JOBS.hitch; SET.hitch = JOBS.hitch; saveSet(); if (!JOBS.hitch && JOBS.hp && JOBS.hp.stage === "wait") hitchCancel(); fillPlaceList(); };
  const img = new Image(); img.onload = () => { LOGO.img = img; for (const L of LANDMARKS) if (L.pl.kind === "press" && L.mesh) { scene.remove(L.mesh); buildPress(L); } }; img.src = "textures/alhabib-logo.png";
}
// job / destination chip under the GPS
function cityHud() {
  if (!CITY_ON) return;
  const el = $("#jobChip"); let t = "";
  if (JOBS.del) t = JOBS.del.stage === "pickup" ? `🍔 Pick up at ${JOBS.del.rest.pl.name}` : `🍔 ${addrOf(JOBS.del.addr)} · ${fmtT(JOBS.del.limit - JOBS.del.t)} · food ${JOBS.food}%`;
  else if (JOBS.hp && JOBS.hp.stage === "ride") t = `👋 ${addrOf(JOBS.hp.addr)} · comfort ${JOBS.food}%`;
  else if (NAV.on) t = "📍 " + NAV.label.replace(/^Go to /, "");
  el.style.display = t ? "block" : "none"; if (el.textContent !== t) el.textContent = t;
}
