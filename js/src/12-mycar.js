// =====================================================================
// YOUR CAR: glossy paint with sky reflections, a proper bonnet and a live instrument cluster (driver / bonnet views)
// =====================================================================
const MYCAR = { env: null, paint: null, bonnet: null, cluster: null, cv: null, cx: null, tex: null, t: 0 };
function makeEnv() {   // a tiny sky + ground scene turned into a reflection map
  const es = new THREE.Scene(), g = new THREE.SphereGeometry(10, 24, 12), cols = [];
  const top = new THREE.Color(0x3f8fd8), hor = new THREE.Color(0xeaf4fb), gnd = new THREE.Color(0xb89a70);
  for (let i = 0; i < g.attributes.position.count; i++) { const y = g.attributes.position.getY(i) / 10; const c = y > 0 ? hor.clone().lerp(top, Math.min(1, y * 2)) : gnd.clone().lerp(hor, Math.max(0, 1 + y * 4)); cols.push(c.r, c.g, c.b); }
  g.setAttribute("color", new THREE.Float32BufferAttribute(cols, 3));
  es.add(new THREE.Mesh(g, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide })));
  const pm = new THREE.PMREMGenerator(renderer); const rt = pm.fromScene(es, 0.02); pm.dispose(); return rt.texture;
}
function buildMyCar() {
  MYCAR.env = makeEnv();
  const col = new THREE.Color(window.CAR_COLORS[SET.color ?? 0] ?? 0xf7f7f7);
  // 1) glossy paint on the outside model (keeps the model's own texture: glass, lights, trim)
  const inner = PM.userData.body;
  if (PM.userData.hero) { MYCAR.paint = PM.userData.paintMats; MYCAR.paint.forEach((m) => (m.envMap = MYCAR.env)); }   // detailed model: keeps its own materials (reflections come from the sky light)
  else if (PM.userData.kenney && inner) {
    const mats = new Map();
    inner.traverse((o) => { if (!o.isMesh) return; const m0 = o.material; if (!mats.has(m0)) mats.set(m0, new THREE.MeshStandardMaterial({ map: m0.map, roughness: 0.34, metalness: 0.08, envMap: MYCAR.env, envMapIntensity: 0.7 })); o.material = mats.get(m0); });
    MYCAR.paint = [...mats.values()];
  }
  // 2) the bonnet you see from the driver's seat / bonnet camera: a smooth crowned panel with a crease, cowl and wipers
  const W = CAR.width - 0.16, z0 = -1.22, z1 = -(CAR.len / 2) + 0.12, seg = 18, base = CAR.seat - 0.33, drop = 0.1;
  const g = new THREE.PlaneGeometry(W, z0 - z1, seg, seg).rotateX(-Math.PI / 2);
  const pos = g.attributes.position;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), zz = pos.getZ(i), t = (zz + (z0 - z1) / 2) / (z0 - z1);   // t: 0 at the windscreen, 1 at the nose
    const u = x / (W / 2), crown = 0.05 * (1 - u * u) - 0.035 * Math.pow(Math.abs(u), 6), crease = 0.012 * Math.exp(-Math.pow((Math.abs(u) - 0.45) / 0.05, 2));
    const nose = -drop * t * t - (t > 0.9 ? Math.pow((t - 0.9) / 0.1, 2) * 0.12 : 0);
    pos.setXYZ(i, x * (1 - 0.05 * t), base + crown + crease + nose, z0 - t * (z0 - z1));
  }
  g.computeVertexNormals();
  const bm = new THREE.MeshStandardMaterial({ color: col, roughness: 0.3, metalness: 0.08, envMap: MYCAR.env, envMapIntensity: 0.55 });
  const B = new THREE.Group(); B.add(new THREE.Mesh(g, bm));
  const blk = lam(0x111316);
  const cowl = new THREE.Mesh(new THREE.BoxGeometry(W + 0.04, 0.05, 0.16), blk); cowl.position.set(0, base + 0.03, z0 + 0.05); B.add(cowl);
  for (const [x, r] of [[-0.42, 0.12], [0.2, 0.06]]) { const w = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.018, 0.025), blk); w.position.set(x, base + 0.07, z0 + 0.02); w.rotation.y = r; B.add(w); }
  for (const sd of [-1, 1]) { const f = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.07, z0 - z1), bm); f.position.set(sd * (W / 2 + 0.04), base - 0.02, (z0 + z1) / 2); B.add(f); }   // wing tops
  B.visible = false; PM.add(B); MYCAR.bonnet = B;
  // 3) instrument cluster: speedometer + rev counter + warning lamps, drawn into a small texture
  MYCAR.cv = document.createElement("canvas"); MYCAR.cv.width = 512; MYCAR.cv.height = 192; MYCAR.cx = MYCAR.cv.getContext("2d");
  MYCAR.tex = new THREE.CanvasTexture(MYCAR.cv); MYCAR.tex.colorSpace = THREE.SRGBColorSpace; MYCAR.tex.anisotropy = 4;
  const cl = new THREE.Mesh(new THREE.PlaneGeometry(0.58, 0.2175), new THREE.MeshBasicMaterial({ map: MYCAR.tex, fog: false }));
  cl.position.set(-0.4, 0.99, -0.87); cl.rotation.x = -0.3; DASH.add(cl); MYCAR.cluster = cl;
  drawCluster();
}
function engineRpm() { return SG.rpm || 850; }   // same rpm as the engine sound (js/src/09-audio-feel.js)
function drawCluster() {
  const c = MYCAR.cx, W = 512, H = 192, night = SET.night === true;
  c.fillStyle = "#07090c"; c.fillRect(0, 0, W, H);
  const gauge = (cx, cy, R, val, max, step, label, red) => {
    c.save(); c.translate(cx, cy);
    const a0 = Math.PI * 0.75, a1 = Math.PI * 2.25, ang = (v) => a0 + (a1 - a0) * clamp(v / max, 0, 1);
    c.lineWidth = 3; c.strokeStyle = "#2a3038"; c.beginPath(); c.arc(0, 0, R, a0, a1); c.stroke();
    if (red) { c.strokeStyle = "#d33"; c.lineWidth = 5; c.beginPath(); c.arc(0, 0, R - 3, ang(red), a1); c.stroke(); }
    c.fillStyle = night ? "#9fd0ff" : "#e8eef4"; c.font = "bold 15px sans-serif"; c.textAlign = "center"; c.textBaseline = "middle";
    for (let v = 0; v <= max + 0.01; v += step) { const a = ang(v); c.strokeStyle = "#cfd6dd"; c.lineWidth = 2; c.beginPath(); c.moveTo(Math.cos(a) * (R - 4), Math.sin(a) * (R - 4)); c.lineTo(Math.cos(a) * (R - 13), Math.sin(a) * (R - 13)); c.stroke(); c.fillText(String(Math.round(v)), Math.cos(a) * (R - 26), Math.sin(a) * (R - 26)); }
    const a = ang(val); c.strokeStyle = "#ff3b1f"; c.lineWidth = 4; c.beginPath(); c.moveTo(-Math.cos(a) * 8, -Math.sin(a) * 8); c.lineTo(Math.cos(a) * (R - 8), Math.sin(a) * (R - 8)); c.stroke();
    c.fillStyle = "#1b1f25"; c.beginPath(); c.arc(0, 0, 9, 0, 7); c.fill();
    c.fillStyle = "#8a96a3"; c.font = "11px sans-serif"; c.fillText(label, 0, R * 0.45);
    c.restore();
  };
  const kmh = Math.abs(P.v) * 3.6;
  gauge(96, 100, 86, kmh, 200, 20, "km/h");
  gauge(W - 96, 100, 86, engineRpm() / 1000, 8, 1, "×1000 rpm", CAR.sound.redline / 1000);
  // centre: digital speed, gear, warning lamps
  c.textAlign = "center"; c.textBaseline = "middle";
  c.fillStyle = "#fff"; c.font = "bold 34px sans-serif"; c.fillText(String(Math.round(kmh)), W / 2, 70);
  c.fillStyle = "#8a96a3"; c.font = "12px sans-serif"; c.fillText("km/h", W / 2, 94);
  c.fillStyle = !P.engine ? "#777" : P.gear < 0 ? "#ffcc00" : P.park ? "#9fd8ff" : "#7fe08a"; c.font = "bold 22px sans-serif"; c.fillText(P.engine ? P.sel : "OFF", W / 2, 124);
  const blink = Math.floor(performance.now() / 380) % 2 === 0;
  const lamp = (x, y, on, color, draw) => { c.save(); c.translate(x, y); c.globalAlpha = on ? 1 : 0.13; c.fillStyle = c.strokeStyle = color; draw(); c.restore(); };
  const arrow = (d) => () => { c.beginPath(); c.moveTo(14 * d, 0); c.lineTo(0, -10); c.lineTo(0, -4); c.lineTo(-12 * d, -4); c.lineTo(-12 * d, 4); c.lineTo(0, 4); c.lineTo(0, 10); c.closePath(); c.fill(); };
  lamp(W / 2 - 58, 30, blink && (P.ind === -1 || P.haz), "#3ddc56", arrow(-1));
  lamp(W / 2 + 58, 30, blink && (P.ind === 1 || P.haz), "#3ddc56", arrow(1));
  lamp(W / 2 - 20, 30, P.beam === 1 || (P.beam === 0 && false), "#3ddc56", () => { c.lineWidth = 2.5; c.beginPath(); c.arc(4, 0, 8, -1.6, 1.6); c.stroke(); for (let k = -1; k <= 1; k++) { c.beginPath(); c.moveTo(-3, k * 5); c.lineTo(-12, k * 5 + 3); c.stroke(); } });
  lamp(W / 2 + 20, 30, P.beam === 2 || IN.flash > 0, "#2f7bff", () => { c.lineWidth = 2.5; c.beginPath(); c.arc(4, 0, 8, -1.6, 1.6); c.stroke(); for (let k = -1; k <= 1; k++) { c.beginPath(); c.moveTo(-3, k * 5); c.lineTo(-12, k * 5); c.stroke(); } });
  lamp(W / 2, 160, P.haz && blink, "#ff3b30", () => { c.lineWidth = 3; c.beginPath(); c.moveTo(0, -11); c.lineTo(12, 9); c.lineTo(-12, 9); c.closePath(); c.stroke(); });
  lamp(W / 2 - 40, 160, !P.belt, "#ff3b30", () => { c.beginPath(); c.arc(0, -8, 4, 0, 7); c.fill(); c.lineWidth = 3; c.beginPath(); c.moveTo(-6, 10); c.lineTo(-3, -2); c.lineTo(3, -2); c.lineTo(6, 10); c.stroke(); c.beginPath(); c.moveTo(-7, -3); c.lineTo(7, 9); c.stroke(); });
  lamp(W / 2 + 40, 160, !!AIDS.near && AIDS.near < 0.8, "#ffb020", () => { c.font = "bold 16px sans-serif"; c.fillText("P", 0, 0); c.lineWidth = 2; c.beginPath(); c.arc(0, 0, 11, 0, 7); c.stroke(); });
  MYCAR.tex.needsUpdate = true;
}
function updateMyCar(dt) {
  const drv = SET.cam === "driver", bon = SET.cam === "bonnet";
  if (MYCAR.bonnet) MYCAR.bonnet.visible = drv || bon;
  if (PM.userData.kenney && PM.userData.body) PM.userData.body.visible = !(drv || bon);   // from inside you see the bonnet + cockpit, not the low-poly shell
  if (MYCAR.paint) { const k = SET.night ? 0.1 : 0.7; MYCAR.paint.forEach((m) => (m.envMapIntensity = k)); if (MYCAR.bonnet) MYCAR.bonnet.children[0].material.envMapIntensity = SET.night ? 0.1 : 0.55; }
  // headlamp boxes and their glow sit just past the nose: not shown from inside (the light beam still is)
  PM.traverse((o) => { if (o.isMesh && o.material === PM.userData.headMat) o.visible = !(drv || bon); });
  if (HGLOW && (drv || bon)) HGLOW.forEach((g) => (g.visible = false));
  INDL.forEach((m) => (m.visible = !(drv || bon) && (!PM.userData.hero || m.userData.lit)));   // detailed car: only the blinking light shows (its own lamps are in the model)
  MYCAR.t -= dt;
  if ((drv || bon) && MYCAR.t <= 0) { MYCAR.t = 1 / 15; drawCluster(); }
}

