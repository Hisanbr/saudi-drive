// =====================================================================
// PRACTICE GROUND (v0.38, menu: "Practice ground"): a big flat asphalt lot in the desert south of Makkah Road, ringed by
// a two-lane practice loop road. No traffic, no fines — just you, the steering and the pedals.
//   grid every 5 m (brighter every 25 m) · long straight with distance boards every 50 m and a braking box at the end ·
//   cone slalom · 10 / 15 / 20 m circles · figure-8 · two parking bays.
// While driving: the green wheel-path lines, a fading trail of where you drove, and a side panel with wheel angle,
// gas/brake bars, speed and turning radius. "↺ Start" puts you back at the start of the straight.
// Lot coordinates (metres, x = east, y = north) are PRACT_LOT in 00-core.js; map-jeddah.js has the loop road.
// =====================================================================
const PRACT = { cones: [], trail: [], trailT: 0, line: null, box: null, brakeV: 0, msgT: 0 };
const practiceIn = (x, y) => FREE && x > PRACT_LOT[0] - 2 && x < PRACT_LOT[1] + 2 && y > PRACT_LOT[2] - 2 && y < PRACT_LOT[3] + 2;
const PG = { sy: -1060, sx0: 2060, sx1: 2470, box: [2440, 2446], slalomY: -1135, circles: [[2100, -1250, 10], [2150, -1250, 15], [2215, -1250, 20]], eight: [[2302, -1250, 14], [2330, -1250, 14]], bays: [2420, -1262] };
function buildPractice() {
  if (!FREE) return;
  const [x0, x1, y0, y1] = PRACT_LOT, W = x1 - x0, H = y1 - y0, g = new THREE.Group(); scene.add(g);
  // asphalt with a 5 m grid (one 25 m tile repeated; the tile's edge line is the brighter 25 m line)
  const tex = canvasTex(256, 256, (c, w, h) => {
    c.fillStyle = "#2a2c2f"; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 1800; i++) { c.fillStyle = `rgba(255,255,255,${Math.random() * 0.05})`; c.fillRect(Math.random() * w, Math.random() * h, 2, 2); }
    c.strokeStyle = "rgba(255,255,255,0.13)"; c.lineWidth = 2;
    for (let k = 1; k < 5; k++) { const p = (k * w) / 5; c.beginPath(); c.moveTo(p, 0); c.lineTo(p, h); c.moveTo(0, p); c.lineTo(w, p); c.stroke(); }
    c.strokeStyle = "rgba(255,255,255,0.32)"; c.lineWidth = 4; c.strokeRect(0, 0, w, h);
  }, 1);
  tex.repeat.set(W / 25, H / 25);
  const lot = new THREE.Mesh(new THREE.PlaneGeometry(W, H).rotateX(-Math.PI / 2), new THREE.MeshLambertMaterial({ map: tex }));
  lot.position.copy(V3((x0 + x1) / 2, (y0 + y1) / 2, 0.035)); lot.receiveShadow = true; g.add(lot);
  const paint = (col = 0xf4f4f0) => new THREE.MeshBasicMaterial({ color: col });
  const strip = (ax, ay, bx, by, w = 0.15, col) => {   // a painted line from a to b
    const L = Math.hypot(bx - ax, by - ay), m = new THREE.Mesh(new THREE.PlaneGeometry(w, L).rotateX(-Math.PI / 2), paint(col));
    m.position.copy(V3((ax + bx) / 2, (ay + by) / 2, 0.05)); m.rotation.y = Math.atan2(bx - ax, by - ay); g.add(m);
  };
  const ring = (cx, cy, r, col = 0xffd23a) => { const m = new THREE.Mesh(new THREE.RingGeometry(r - 0.09, r + 0.09, 96).rotateX(-Math.PI / 2), paint(col)); m.position.copy(V3(cx, cy, 0.05)); g.add(m); };
  // the straight: a 3.6 m lane, boards every 50 m, braking box at the end
  strip(PG.sx0, PG.sy - 1.8, PG.sx1, PG.sy - 1.8); strip(PG.sx0, PG.sy + 1.8, PG.sx1, PG.sy + 1.8);
  for (let d = 50; PG.sx0 + d < PG.box[0]; d += 50) { strip(PG.sx0 + d, PG.sy - 1.8, PG.sx0 + d, PG.sy + 1.8, 0.12, 0x9fd8ff); board(g, PG.sx0 + d, PG.sy + 4.5, d + " m"); }
  const [b0, b1] = PG.box; strip(b0, PG.sy - 1.8, b0, PG.sy + 1.8, 0.3, 0xffd23a); strip(b1, PG.sy - 1.8, b1, PG.sy + 1.8, 0.3, 0xffd23a);
  const bx = new THREE.Mesh(new THREE.PlaneGeometry(b1 - b0, 3.6).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xffd23a, transparent: true, opacity: 0.22, depthWrite: false }));
  bx.position.copy(V3((b0 + b1) / 2, PG.sy, 0.045)); g.add(bx); board(g, b1 + 3, PG.sy + 4.5, "STOP BOX", "#ffd23a");
  board(g, PG.sx0 - 2, PG.sy + 4.5, "START", "#7dff9a");
  // slalom cones (knock one and it falls over)
  const cg = new THREE.ConeGeometry(0.26, 0.72, 12), cm = new THREE.MeshLambertMaterial({ color: 0xff6a1a });
  for (let i = 0; i < 10; i++) { const m = new THREE.Mesh(cg, cm); const x = 2080 + i * 18, y = PG.slalomY; m.position.copy(V3(x, y, 0.36)); m.castShadow = true; g.add(m); PRACT.cones.push({ m, x, y, down: false }); }
  board(g, 2070, PG.slalomY + 5, "SLALOM");
  PG.circles.forEach(([cx, cy, r]) => { ring(cx, cy, r); board(g, cx, cy + r + 3, r + " m"); });
  PG.eight.forEach(([cx, cy, r]) => ring(cx, cy, r, 0xffffff)); board(g, PG.eight[0][0] + 14, PG.eight[0][1] + 17, "FIGURE 8");
  // two parking bays (2.6 x 5.5 m), nose in from the north
  const [px, py] = PG.bays;
  for (let k = 0; k < 3; k++) strip(px + k * 2.6, py, px + k * 2.6, py - 5.5, 0.12);
  strip(px, py - 5.5, px + 5.2, py - 5.5, 0.12); board(g, px + 2.6, py + 3, "PARKING");
  // your trail: the last ~10 s of where the car went
  // v0.39: the trail fades from orange (now) into the asphalt (8 s ago); setting "Practice trail"
  const tg = new THREE.BufferGeometry().setFromPoints(Array.from({ length: 100 }, () => new THREE.Vector3())), cols = new Float32Array(300);
  const c0 = new THREE.Color(0x2a2c2f), c1 = new THREE.Color(0xffa531), cc = new THREE.Color();
  for (let i = 0; i < 100; i++) { cc.copy(c0).lerp(c1, Math.pow(i / 99, 1.6)); cols.set([cc.r, cc.g, cc.b], i * 3); }
  tg.setAttribute("color", new THREE.BufferAttribute(cols, 3));
  PRACT.line = new THREE.Line(tg, new THREE.LineBasicMaterial({ vertexColors: true }));
  PRACT.line.frustumCulled = false; PRACT.line.visible = false; scene.add(PRACT.line);
}
// a small board on two legs with text, facing south-ish (readable from the lot)
function board(g, x, y, text, col = "#ffffff") {
  const cv = document.createElement("canvas"); cv.width = 256; cv.height = 96; const c = cv.getContext("2d");
  c.fillStyle = "#1a3a5a"; c.fillRect(0, 0, 256, 96); c.strokeStyle = "#fff"; c.lineWidth = 6; c.strokeRect(3, 3, 250, 90);
  c.fillStyle = col; c.font = "bold 46px system-ui,sans-serif"; c.textAlign = "center"; c.textBaseline = "middle"; c.fillText(text, 128, 50);
  const t = new THREE.CanvasTexture(cv); t.colorSpace = THREE.SRGBColorSpace;
  const b = new THREE.Mesh(new THREE.PlaneGeometry(2.4, 0.9), new THREE.MeshBasicMaterial({ map: t }));
  b.position.copy(V3(x, y, 1.6)); g.add(b);
  const back = new THREE.Mesh(new THREE.PlaneGeometry(2.4, 0.9), new THREE.MeshLambertMaterial({ color: 0x3a3f45 })); back.rotation.y = Math.PI; back.position.copy(b.position); g.add(back);
  const leg = new THREE.Mesh(new THREE.BoxGeometry(0.06, 1.2, 0.06), new THREE.MeshLambertMaterial({ color: 0x888888 }));
  for (const s of [-1, 1]) { const l = leg.clone(); l.position.copy(V3(x + s * 1.0, y, 0.6)); g.add(l); }
}
// start of the straight, facing east
function practiceStart() {
  Object.assign(P, { x: PG.sx0 + 4, y: PG.sy, a: Math.PI / 2, v: 0, steer: 0, ind: 0 });
  WHL.v = 0; T.accident = 0; P.push = null; P.spin = 0; SAFE.q = []; SAFE.ok = false; netReset();
  PRACT.trail.length = 0; PRACT.cones.forEach((c) => { c.down = false; c.m.rotation.set(0, 0, 0); c.m.position.copy(V3(c.x, c.y, 0.36)); });
}
function practiceStep(dt) {
  if (!PRACTICE) return;
  // trail
  PRACT.trailT -= dt;
  if (PRACT.trailT <= 0) { PRACT.trailT = 0.08; if (Math.abs(P.v) > 0.3 || !PRACT.trail.length) { PRACT.trail.push([P.x, P.y]); if (PRACT.trail.length > 100) PRACT.trail.shift(); } }
  const pos = PRACT.line.geometry.attributes.position, n = PRACT.trail.length;
  for (let i = 0; i < 100; i++) { const q = PRACT.trail[Math.max(0, n - 100 + i)] || PRACT.trail[0] || [P.x, P.y]; pos.setXYZ(i, q[0], 0.07, -q[1]); }
  pos.needsUpdate = true; PRACT.line.visible = n > 1 && SET.trail !== false;
  // cones: knocked over when the car's body passes over them
  const f = F(P.a), r = RT(P.a);
  for (const c of PRACT.cones) {
    if (c.down) continue;
    const dx = c.x - P.x, dy = c.y - P.y, al = dx * f[0] + dy * f[1], la = dx * r[0] + dy * r[1];
    if (Math.abs(al) < CAR.len / 2 + 0.2 && Math.abs(la) < CAR.width / 2 + 0.2) { c.down = true; c.m.rotation.z = Math.PI / 2; c.m.position.copy(V3(c.x + f[0] * 0.8, c.y + f[1] * 0.8, 0.26)); soundBump(0.4); HUD.banner("Cone down", 1.2); }
  }
  // braking box: when you come to a stop on the straight after driving faster than 20 km/h, how close was the front bumper?
  const kmh = Math.abs(P.v) * 3.6, onStraight = Math.abs(P.y - PG.sy) < 3 && P.x > PG.sx0 && P.x < PG.box[1] + 40;
  if (onStraight && kmh > 20) PRACT.brakeV = Math.max(PRACT.brakeV, kmh);
  if (!onStraight) PRACT.brakeV = 0;
  if (onStraight && PRACT.brakeV > 20 && kmh < 0.5) {
    const front = P.x + f[0] * CAR.len / 2, [b0, b1] = PG.box;
    if (front >= b0 && front <= b1) good("brakebox", `Stopped in the box (from ${Math.round(PRACT.brakeV)} km/h)`);
    else if (front > b0 - 40 && front < b1 + 40) HUD.banner(front < b0 ? `Stopped ${(b0 - front).toFixed(1)} m short of the box` : `Stopped ${(front - b1).toFixed(1)} m past the box`, 3);
    PRACT.brakeV = 0;
  }
  // side panel
  PRACT.msgT -= dt; if (PRACT.msgT > 0) return; PRACT.msgT = 0.1;
  const k = previewK(), rad = Math.abs(k) > 0.002 ? 1 / Math.abs(k) : null;
  $("#pkWheel").textContent = `${Math.round(WHL.v * WHEEL_DEG())}°`;
  $("#pkRad").textContent = rad && rad < 400 ? `${rad.toFixed(1)} m` : "straight";
  $("#pkSpd").textContent = `${Math.round(kmh)} km/h`;
  $("#pkGas").style.width = `${Math.round(clamp(Math.max(IN.gas, KB.g), 0, 1) * 100)}%`;
  $("#pkBrk").style.width = `${Math.round(clamp(Math.max(IN.brake, KB.b), 0, 1) * 100)}%`;
}
