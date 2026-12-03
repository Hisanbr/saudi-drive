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
    if (L.pl.kind === "palace") { RESERVED.push({ rect: [492, 792, 186, 792] }); palaceLayout(); }   // v0.40: Qasr Hisan al-Mamu grounds (the whole block)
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
// ---- v0.40 QASR HISAN AL-MAMU ("Uncle Hisan's Palace"): walled grounds east of Al-Mohammadiyah Street, entered from Hira
// Street through the Grand Mamu Gate. Inside: forecourt with fountain -> the Diwan lawn (meeting point, free drive starts
// here) -> the palace with its porch, the garage on the east wing, and a big open ground behind kept for later.
// Coordinates (game metres, x east / y north). The grounds are open ground: no road rules, no sand drag; walls stop you.
const PAL = { X0: 500, X1: 780, Y0: 195, Y1: 780, GX: 640, GW: 7, door: { x: 747.5, y: 343 } };
const palaceIn = (x, y) => FREE && LANDMARKS.some((L) => L.pl.kind === "palace") && x > PAL.X0 && x < PAL.X1 && y > PAL.Y0 + 0.6 && y < PAL.Y1;
const openIn = (x, y) => practiceIn(x, y) || palaceIn(x, y);   // open ground: no road rules, no off-road drag or reset
// solid parts (rectangles x0,x1,y0,y1 and circles x,y,r) the car bounces off
const PSOL = { rects: [], circles: [] };
const GATE = { f: 0, target: 0, tries: 0, busy: false, shout: 0, closeT: 0, near: false, openedFrom: 0, leaves: [], msgT: 0 };
const EXTRA_PALMS = [];
function palaceLayout() {
  if (PSOL.rects.length) return;
  const { X0, X1, Y0, Y1, GX, GW } = PAL, T = 0.5;
  PSOL.rects = [
    [X0 - T, X1 + T, Y1 - T, Y1 + T], [X0 - T, X0 + T, Y0, Y1], [X1 - T, X1 + T, Y0, Y1],     // north, west, east walls
    [X0 - T, GX - GW - 0.2, Y0 - T, Y0 + T], [GX + GW + 0.2, X1 + T, Y0 - T, Y0 + T],         // south wall either side of the gate
    [570, 710, 345, 392], [725, 770, 350, 385],                                              // palace, garage
    [552, 596, 268, 300],                                                                    // the Diwan tent
  ];
  PSOL.circles = [[668, 222, 6.6]];                                                          // forecourt fountain
  for (const x of [520, 560, 600, 680, 720, 760]) for (const y of [255, 318]) EXTRA_PALMS.push({ x, y, s: 1.15 });
  for (let x = 515; x < 780; x += 30) EXTRA_PALMS.push({ x, y: 772, s: 1 });
  for (const y of [205, 240]) for (const x of [600, 680]) EXTRA_PALMS.push({ x, y, s: 1.05 });
}
function buildPalace(L) {
  palaceLayout();   // (normally done already by reserveLandmarks)
  const g = new THREE.Group(), { X0, X1, Y0, Y1, GX, GW } = PAL;
  const stone = new THREE.MeshStandardMaterial({ color: 0xf3e6cc, roughness: 0.7 }), stone2 = new THREE.MeshStandardMaterial({ color: 0xe6d3ad, roughness: 0.75 });
  const gold = new THREE.MeshStandardMaterial({ color: 0xd4a640, roughness: 0.3, metalness: 0.75 }), dark = new THREE.MeshStandardMaterial({ color: 0x23211d, roughness: 0.5 });
  const lawn = new THREE.MeshStandardMaterial({ color: 0x5e9a44, roughness: 1 }), pave = new THREE.MeshStandardMaterial({ color: 0xd8cdb8, roughness: 0.9 }), ground = new THREE.MeshStandardMaterial({ color: 0xcfc4ae, roughness: 0.95 });
  const water = new THREE.MeshStandardMaterial({ color: 0x4fb3d9, roughness: 0.05, metalness: 0.3 }), cloth = new THREE.MeshStandardMaterial({ color: 0xfaf6ee, roughness: 0.9, side: THREE.DoubleSide });
  const box = (w, h, d, m, x, y, z) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); o.position.set(x, y, -z); g.add(o); return o; };   // x east, z = game y (north), y up
  const flat = (x0, x1, y0, y1, m, h = 0.03) => { const o = new THREE.Mesh(new THREE.PlaneGeometry(x1 - x0, y1 - y0).rotateX(-Math.PI / 2), m); o.position.set((x0 + x1) / 2, h, -(y0 + y1) / 2); g.add(o); return o; };
  const cyl = (r0, r1, h, m, x, y, z, seg = 16) => { const o = new THREE.Mesh(new THREE.CylinderGeometry(r0, r1, h, seg), m); o.position.set(x, y, -z); g.add(o); return o; };
  const dome = (r, m, x, y, z) => { const o = new THREE.Mesh(new THREE.SphereGeometry(r, 24, 12, 0, Math.PI * 2, 0, Math.PI / 2), m); o.position.set(x, y, -z); g.add(o); return o; };
  const sign = (w, h, draw, x, y, z, rot, glow = 0.3) => { const t = signTexture(draw, 1024, Math.round(1024 * h / w)); const m = new THREE.MeshStandardMaterial({ map: t, emissiveMap: t, emissive: 0xffffff, emissiveIntensity: glow }); const o = new THREE.Mesh(new THREE.PlaneGeometry(w, h), m); o.position.set(x, y, -z); o.rotation.y = rot; g.add(o); (WORLD.lit = WORLD.lit || []).push(m); return o; };
  // ground: open ground behind, the Diwan lawn, the forecourt, the porch + garage apron
  flat(X0, X1, Y0, Y1, ground, 0.02);
  flat(X0 + 4, GX - 6, 250, 326, lawn, 0.04); flat(GX + 6, X1 - 4, 250, 326, lawn, 0.04);
  flat(588, 692, Y0 + 1, 246, pave, 0.045); flat(GX - 6, GX + 6, Y0, 340, pave, 0.05); flat(GX - 6, 772, 328, 349, pave, 0.05);
  // compound wall (3.2 m) with a cap
  const W = (x0, x1, y0, y1) => { box(x1 - x0, 3.2, y1 - y0, stone, (x0 + x1) / 2, 1.6, (y0 + y1) / 2); box(x1 - x0 + 0.3, 0.3, y1 - y0 + 0.3, stone2, (x0 + x1) / 2, 3.35, (y0 + y1) / 2); };
  for (const r of PSOL.rects.slice(0, 5)) W(r[0], r[1], r[2], r[3]);
  // THE GRAND MAMU GATE: two tall pillars with golden domes, an arch beam with the palace's name, two sliding leaves
  for (const x of [GX - GW - 1.6, GX + GW + 1.6]) { box(3, 9, 3, stone2, x, 4.5, Y0); box(3.5, 0.6, 3.5, gold, x, 9.3, Y0); dome(1.5, gold, x, 9.6, Y0); cyl(0.08, 0.08, 1.2, gold, x, 11.6, Y0, 6); }
  box(2 * GW + 6.2, 1.6, 1.6, stone2, GX, 8.6, Y0); box(2 * GW + 6.6, 0.25, 1.9, gold, GX, 9.5, Y0); box(2 * GW + 6.6, 0.25, 1.9, gold, GX, 7.75, Y0);
  const nameDraw = (inside) => (c, w, h) => {
    c.fillStyle = "#14110c"; c.fillRect(0, 0, w, h); c.strokeStyle = "#d4a640"; c.lineWidth = 10; c.strokeRect(8, 8, w - 16, h - 16);
    c.fillStyle = "#e9c46a"; c.textAlign = "center";
    if (inside) { c.font = "bold 96px serif"; c.fillText("مع السلامة", w / 2, h * 0.5); c.font = "bold 46px system-ui, sans-serif"; c.fillStyle = "#fff"; c.fillText("MA'A AS-SALAMA · DRIVE SAFELY", w / 2, h * 0.84); return; }
    c.font = "bold 104px serif"; c.fillText("قصر حسان المامو", w / 2, h * 0.43);
    c.fillStyle = "#fff"; c.font = "bold 54px system-ui, sans-serif"; c.fillText("QASR HISAN AL-MAMU", w / 2, h * 0.68);
    c.fillStyle = "#e9c46a"; c.font = "italic 36px system-ui, sans-serif"; c.fillText("Uncle Hisan's Palace", w / 2, h * 0.87);
  };
  sign(2 * GW + 5, 2.6, nameDraw(false), GX, 8.6, Y0 - 0.82, Math.PI, 0.45);   // outer face (Hira Street side)
  sign(2 * GW + 5, 2.6, nameDraw(true), GX, 8.6, Y0 + 0.82, 0, 0.3);          // inner face
  // sliding leaves: black with gold bars (they slide behind the wall)
  const barTex = signTexture((c, w, h) => { c.clearRect(0, 0, w, h); c.fillStyle = "#1a1813"; for (let x = 0; x < w; x += 64) c.fillRect(x + 22, 0, 20, h); c.fillRect(0, 0, w, 34); c.fillRect(0, h - 34, w, 34); c.fillRect(0, h / 2 - 12, w, 24);
    c.fillStyle = "#d4a640"; for (let x = 0; x < w; x += 64) { c.beginPath(); c.arc(x + 32, 30, 14, 0, 7); c.fill(); } c.fillRect(0, h / 2 - 5, w, 10); }, 512, 256);
  const leafM = new THREE.MeshStandardMaterial({ map: barTex, alphaTest: 0.5, transparent: false, side: THREE.DoubleSide, roughness: 0.4, metalness: 0.6 });
  GATE.leaves = [-1, 1].map((sd) => { const o = new THREE.Mesh(new THREE.PlaneGeometry(GW + 0.2, 3.6), leafM); o.position.set(GX + sd * GW / 2, 1.85, -(Y0 + 0.9)); g.add(o); return { o, sd }; });
  // forecourt fountain + lamps
  cyl(6.6, 7, 0.8, stone, 668, 0.4, 222, 32); cyl(6, 6, 0.2, water, 668, 0.82, 222, 32); cyl(0.6, 1, 3, stone, 668, 2, 222); cyl(1.6, 1.6, 0.3, gold, 668, 3.5, 222);
  for (const [x, y] of [[592, 200], [688, 200], [592, 244], [688, 244], [630, 330], [650, 330]]) { cyl(0.12, 0.16, 5, dark, x, 2.5, y, 8); box(0.6, 0.6, 0.6, gold, x, 5.2, y); }
  // THE DIWAN: a big white tent with a carpet and cushions on the west lawn, a sign by the drive
  box(44, 0.06, 32, new THREE.MeshStandardMaterial({ color: 0x8e2b22, roughness: 0.9 }), 574, 0.08, 284);
  for (const [x, y] of [[553, 269], [595, 269], [553, 299], [595, 299], [574, 269], [574, 299]]) cyl(0.15, 0.15, 5.2, gold, x, 2.6, y, 8);
  { const roof = new THREE.Mesh(new THREE.ConeGeometry(30, 4, 4, 1, true), cloth); roof.rotation.y = Math.PI / 4; roof.scale.set(0.74, 1, 0.53); roof.position.set(574, 7.2, -284); g.add(roof); }
  for (let i = 0; i < 9; i++) { box(4, 0.45, 1.2, new THREE.MeshStandardMaterial({ color: i % 2 ? 0x2e5d8a : 0x9c7a2f }), 558 + i * 4.1, 0.3, 272); box(4, 0.45, 1.2, new THREE.MeshStandardMaterial({ color: i % 2 ? 0x9c7a2f : 0x2e5d8a }), 558 + i * 4.1, 0.3, 296); }
  sign(6, 1.6, (c, w, h) => { c.fillStyle = "#1f3b24"; c.fillRect(0, 0, w, h); c.fillStyle = "#e9c46a"; c.textAlign = "center"; c.font = "bold 120px serif"; c.fillText("الديوان", w / 2, h * 0.5); c.fillStyle = "#fff"; c.font = "bold 64px system-ui"; c.fillText("THE DIWAN", w / 2, h * 0.85); }, 626, 2.4, 300, -Math.PI / 2, 0.3);
  cyl(0.08, 0.08, 1.6, dark, 626.1, 0.8, 300, 6);
  // the palace: wide hall, raised centre with columns, a golden dome and two towers; a porch at the end of the drive
  box(140, 14, 40, stone, 640, 7, 365); box(50, 20, 50, stone2, 640, 10, 367); box(142, 0.8, 42, gold, 640, 14.2, 365);
  dome(15, gold, 640, 20, 367); cyl(0.3, 0.3, 4, gold, 640, 36, 367, 8);
  for (const x of [575, 705]) { cyl(3, 3.4, 26, stone2, x, 13, 350, 12); cyl(3.6, 3.6, 0.8, gold, x, 26.4, 350, 12); dome(3, gold, x, 26.8, 350); }
  for (let i = 0; i < 12; i++) cyl(0.7, 0.8, 12, stone, 596 + i * 8, 6, 343.5, 12);
  for (const [x, y] of [[633, 336], [647, 336]]) cyl(0.5, 0.5, 6, stone, x, 3, y, 10);
  box(18, 0.7, 11, stone2, 640, 6.3, 339.5); box(18.4, 0.2, 11.4, gold, 640, 6.75, 339.5);
  // garage on the east wing (door on the south side, faces the apron), with a sign
  box(45, 7, 35, stone2, 747.5, 3.5, 367.5);
  const door = new THREE.Mesh(new THREE.PlaneGeometry(10, 4.4), new THREE.MeshStandardMaterial({ color: 0x3a3f45, roughness: 0.4, metalness: 0.5 })); door.position.set(747.5, 2.2, -(349.98)); door.rotation.y = Math.PI; g.add(door);
  sign(8, 2, (c, w, h) => { c.fillStyle = "#111"; c.fillRect(0, 0, w, h); c.fillStyle = "#d4a640"; c.font = "bold 150px system-ui, sans-serif"; c.textAlign = "center"; c.fillText("GARAGE", w / 2, h * 0.72); }, 747.5, 5.6, 349.9, Math.PI, 0.3);
  // the big open ground behind the palace, kept for later
  for (let x = 520; x < 780; x += 40) flat(x - 0.15, x + 0.15, 400, 775, new THREE.MeshBasicMaterial({ color: 0xbfb39a }), 0.035);
  sign(12, 3, (c, w, h) => { c.fillStyle = "#2b2b2b"; c.fillRect(0, 0, w, h); c.fillStyle = "#ffcc00"; c.textAlign = "center"; c.font = "bold 74px system-ui"; c.fillText("RESERVED GROUND", w / 2, h * 0.36); c.fillStyle = "#fff"; c.font = "48px system-ui"; c.fillText("coming: garage course · 4x4 start · games", w / 2, h * 0.7); }, 640, 2.6, 420, Math.PI, 0.25);
  for (const x of [636, 644]) cyl(0.1, 0.1, 2.6, dark, x, 1.3, 420.1, 6);
  // v0.42 speed: ~150 separate pieces -> one mesh per material (the gate leaves stay separate: they move)
  mergeStatic(g, new Set(GATE.leaves.map((l) => l.o)));
  g.traverse((o) => { if (o.isMesh) { o.castShadow = !o.userData.flat; o.receiveShadow = true; } });
  scene.add(g); L.mesh = g;
}
function mergeStatic(g, keep) {
  const byMat = new Map();
  for (const o of [...g.children]) {
    if (!o.isMesh || keep.has(o) || Array.isArray(o.material)) continue;
    o.updateMatrix();
    let geo = o.geometry.clone().applyMatrix4(o.matrix); if (geo.index) geo = geo.toNonIndexed();
    for (const k of Object.keys(geo.attributes)) if (!["position", "normal", "uv"].includes(k)) geo.deleteAttribute(k);
    if (!geo.attributes.uv) continue;
    const k = o.material.uuid, flat = o.geometry.type === "PlaneGeometry";
    if (!byMat.has(k + flat)) byMat.set(k + flat, { m: o.material, flat, list: [] });
    byMat.get(k + flat).list.push(geo); g.remove(o);
  }
  for (const { m, flat, list } of byMat.values()) {
    let geo = null; try { geo = BGU.mergeGeometries(list); } catch (e) { geo = null; }
    if (!geo) { list.forEach((q) => { const o = new THREE.Mesh(q, m); o.userData.flat = flat; g.add(o); }); continue; }
    const o = new THREE.Mesh(geo, m); o.userData.flat = flat; g.add(o);
  }
}
// ---- the gate: a 📢 MAMU! button pops up when your car stands at the gate (slow, close). Each press plays the next of the
// owner's recorded shouts; after the shout the gate opens with the chance in js/tuning.js (mamu.chances, 4th = always).
// It slides open, welcomes you, and closes behind you once you have driven through. v0.41: shows only outside, facing the
// gate; leaving the palace, a honk near the gate (inside) opens it.
// Later (multiplayer): a guest pressing MAMU pings the host instead ("X is at the gate").
function mamuPress() {
  if (!GATE.near || GATE.busy || GATE.f > 0.02 && GATE.target === 1) return;
  const n = Math.min(4, GATE.tries + 1); GATE.tries = n; GATE.busy = true; GATE.shout = n;
  const buf = SND["mamu" + n], len = buf ? buf.duration : 1.3;
  if (buf && SET.snd !== false) playOnce("mamu" + n, 0.95); else synthMamu();
  HUD.banner(["📢 “Mamu!”", "📢 “Mamuu!!”", "📢 “MAMUUU!!!”", "📢 “MAAAMUUUUU!!!!”"][n - 1], Math.max(1.4, len));
  setTimeout(() => {
    GATE.busy = false;
    const ch = ((window.TUNING && window.TUNING.mamu) || {}).chances || [0.2, 0.4, 0.4, 1];
    if (Math.random() < (ch[n - 1] ?? 1) || n >= 4 || GATE.force) {
      GATE.target = 1; GATE.tries = 0; GATE.openedFrom = Math.sign(P.y - PAL.Y0) || -1; playOnce("impact", 0.08, 0.5);
      HUD.banner(GATE.openedFrom < 0 ? "🏰 Ahlan wa sahlan! Welcome to Qasr Hisan al-Mamu" : "👋 Ma'a as-salama — drive safely!", 3);
    } else HUD.banner(n < 3 ? "…no answer. Shout louder! 📢" : "…still nothing. One more, really loud! 📢", 2.2);
  }, len * 1000 + 150);
}
function synthMamu() {   // fallback (sound file not loaded yet): a short two-note call
  if (!AC || SET.snd === false) return;
  try { const t = AC.currentTime, o = AC.createOscillator(), g = AC.createGain(); o.type = "triangle"; o.frequency.setValueAtTime(330, t); o.frequency.setValueAtTime(440, t + 0.35); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.25, t + 0.05); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.9); o.connect(g); g.connect(AC.destination); o.start(t); o.stop(t + 1); } catch (e) {}
}
function palaceStep(dt) {
  if (!PSOL.rects.length) return;
  const dG = Math.hypot(P.x - PAL.GX, P.y - PAL.Y0);
  // gate leaves move (4 s to open fully), close behind you once you are through and clear of it
  GATE.f += clamp(GATE.target - GATE.f, -dt * 0.25, dt * 0.25);
  if (GATE.target === 1 && GATE.f > 0.98) {
    const through = Math.sign(P.y - PAL.Y0) === -GATE.openedFrom && dG > 9;
    GATE.closeT = through || dG > 60 ? GATE.closeT + dt : 0;
    if (GATE.closeT > 1.5) { GATE.target = 0; GATE.closeT = 0; }
  }
  if (dG > 30) GATE.tries = 0;   // drove away: the shouting starts again from the first
  // v0.41: from outside the 📢 MAMU button shows only when you stand at the gate FACING it; from inside a honk opens it
  const fw = F(P.a), toG = [(PAL.GX - P.x) / (dG || 1), (PAL.Y0 - P.y) / (dG || 1)], facing = fw[0] * toG[0] + fw[1] * toG[1] > 0.75;
  GATE.near = P.y < PAL.Y0 && dG < 16 && Math.abs(P.v) < 3.2 && facing && GATE.f < 0.95 && GATE.target === 0;
  if (IN.horn && P.y > PAL.Y0 && dG < 30 && GATE.target === 0 && !GATE.busy) { GATE.target = 1; GATE.tries = 0; GATE.openedFrom = 1; HUD.banner("👋 Ma'a as-salama — drive safely!", 2.5); }
  for (const L of GATE.leaves) L.o.position.x = PAL.GX + L.sd * (PAL.GW / 2 + PAL.GW * GATE.f);
  // collisions: car corners against the walls, buildings, fountain and the gate leaves
  const f = F(P.a), r = RT(P.a), hl = (CAR.len || 4.6) / 2, hw = (CAR.width || 1.8) / 2;
  if (Math.abs(P.x - 640) > 170 || P.y < 150 || P.y > 800) { GATE.free = null; return; }
  let hit = null;
  for (const [u, w] of [[hl, hw], [hl, -hw], [-hl, hw], [-hl, -hw], [0, hw], [0, -hw], [hl, 0], [-hl, 0]]) {
    const x = P.x + f[0] * u + r[0] * w, y = P.y + f[1] * u + r[1] * w;
    if (Math.abs(y - PAL.Y0 - 0.9) < 0.6 && Math.abs(x - PAL.GX) < PAL.GW + 0.3 && Math.abs(x - PAL.GX) > PAL.GW * GATE.f - 0.05) { hit = hit || "gate"; continue; }
    if (PSOL.rects.some((q) => x > q[0] && x < q[1] && y > q[2] && y < q[3]) || PSOL.circles.some((c) => Math.hypot(x - c[0], y - c[1]) < c[2])) hit = "wall";
  }
  if (!hit) { GATE.free = { x: P.x, y: P.y, a: P.a }; return; }
  // back to the last free position (the step before the contact) with a small bounce away from it
  const fr = GATE.free || (SAFE.ok ? SAFE : null), bounce = Math.min(1.2, Math.abs(P.v) * 0.15) * -Math.sign(P.v);
  if (fr) { P.x = fr.x; P.y = fr.y; P.a = fr.a; } P.v = hit === "gate" ? 0 : bounce; SAFE.q = []; SAFE.ok = false;
  if (hit === "gate") { soundBump(0.6); vibrate(40); if (RUN.t - GATE.msgT > 3) { GATE.msgT = RUN.t; HUD.banner("The gate is closed — stop at it and press 📢 MAMU!", 2.4); } }
  else accident("You hit the palace wall");
}
function mamuHud() {
  const b = $("#mamuBtn"); if (!b) return;
  const show = state === "play" && GATE.near; b.style.display = show ? "flex" : "none";
  if (show) { const t = GATE.busy ? `📢 Mamu… (${GATE.shout}/4)` : `📢 MAMU! <small>${GATE.tries ? "shout " + (GATE.tries + 1) + "/4" : "shout for the gate"}</small>`; if (b.dataset.t !== t) { b.dataset.t = t; b.innerHTML = t; } }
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
  palaceStep(dt);
  if (!CITY_ON) return;
  if (NAV.on) { checkReroute(dt); if (navArrived()) { const f = NAV.onArrive; NAV.on = false; if (NAV.marker) NAV.marker.visible = false; if (f) f(); else { HUD.banner(`📍 You have arrived: ${NAV.label.replace(/^Go to /, "")}.`, 3); navClear(); } } }
  hitchStep(dt); comfortStep(dt);
  // home: stop at the garage door (east wing of the palace, on the apron) -> the garage opens
  if (PSOL.rects.length) {
    const near = Math.hypot(P.x - PAL.door.x, P.y - PAL.door.y) < 8;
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
  if (PSOL.rects.length) { c.fillStyle = "#cfe3b4"; c.strokeStyle = "#b39b62"; c.lineWidth = 2; const x0 = mx(v, PAL.X0), y0 = my(v, PAL.Y1); c.fillRect(x0, y0, (PAL.X1 - PAL.X0) * v.sc, (PAL.Y1 - PAL.Y0) * v.sc); c.strokeRect(x0, y0, (PAL.X1 - PAL.X0) * v.sc, (PAL.Y1 - PAL.Y0) * v.sc); }   // v0.40 palace grounds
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
