// =====================================================================
// DRIVING AIDS: where your wheels will go (two lines on the road) + a parking-style sensor for kerbs and cars
// (beeps faster and the screen edge turns red as a corner of your car gets close). Setting: SET.aids (on by default).
// =====================================================================
const AIDS = { mesh: null, near: 99, beepT: 0, el: null, N: 22 };
function initAids() {
  const N = AIDS.N, pos = new Float32Array(2 * (N + 1) * 2 * 3), idx = [];
  for (let l = 0; l < 2; l++) for (let i = 0; i < N; i++) { const b = (l * (N + 1) + i) * 2; idx.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); }
  const g = new THREE.BufferGeometry(); g.setAttribute("position", new THREE.BufferAttribute(pos, 3)); g.setIndex(idx);
  AIDS.mat = new THREE.MeshBasicMaterial({ color: 0x3ee07a, transparent: true, opacity: 0.85, depthWrite: false, depthTest: false, side: THREE.DoubleSide, fog: false });   // drawn over the car (like a parking camera overlay)
  AIDS.mesh = new THREE.Mesh(g, AIDS.mat); AIDS.mesh.frustumCulled = false; AIDS.mesh.renderOrder = 3; AIDS.mesh.visible = false; scene.add(AIDS.mesh);
  AIDS.el = document.createElement("div"); AIDS.el.id = "prox"; document.body.appendChild(AIDS.el);
}
const segDist = (px, py, a, b) => { const vx = b.x - a.x, vy = b.y - a.y, L = vx * vx + vy * vy || 1, t = clamp(((px - a.x) * vx + (py - a.y) * vy) / L, 0, 1); return Math.hypot(px - a.x - vx * t, py - a.y - vy * t); };
function kerbDist(x, y) {   // distance from a point to the nearest kerb (roads, rounded corners, roundabout island)
  let d = 99;
  const p = NP.p;
  if (p && NP.e && !NP.node && URBAN(p.type)) {
    const r = RT(p.a), lat = Math.abs((x - p.x) * r[0] + (y - p.y) * r[1]);
    d = Math.min(d, p.hw - lat); if (p.med) d = Math.min(d, lat - p.med / 2);
  }
  for (const c of WORLD.corners) { const m = c[c.length >> 1]; if (Math.abs(m.x - x) > 30 || Math.abs(m.y - y) > 30) continue; for (let i = 0; i < c.length - 1; i++) d = Math.min(d, segDist(x, y, c[i], c[i + 1])); }
  if (NP.node && NP.node.kind === "ring") d = Math.min(d, Math.hypot(x - NP.node.cx, y - NP.node.cy) - RING.Ri);
  return d;
}
function carDist(x, y) {   // distance from a point to the nearest other vehicle's body
  let d = 99;
  const vs = TF.on && TF.V ? TF.V : AG.filter((o) => o.kind === "car" && o.mesh && o.mesh.visible);
  for (const o of vs) {
    if (o.isPlayer || Math.abs(o.x - x) > 9 || Math.abs(o.y - y) > 9) continue;
    const f = F(o.a), r = RT(o.a), dx = x - o.x, dy = y - o.y, C = (o.mesh && o.mesh.userData.C) || { len: 4.6, width: 1.85 };
    const al = Math.abs(dx * f[0] + dy * f[1]) - C.len / 2, la = Math.abs(dx * r[0] + dy * r[1]) - C.width / 2;
    d = Math.min(d, Math.hypot(Math.max(al, 0), Math.max(la, 0)));
  }
  return d;
}
function updateAids(dt) {
  const on = SET.aids !== false && state === "play" && !respawnT;
  const slow = Math.abs(P.v) < 8.5;   // below ~30 km/h: parking, junctions, queues
  if (!AIDS.mesh) return;
  AIDS.mesh.visible = on && slow;
  AIDS.near = 99;
  if (!on) { AIDS.el.style.opacity = 0; return; }
  // the four corners of your car
  const f = F(P.a), r = RT(P.a), hl = CAR.len / 2, hw = CAR.width / 2;
  if (slow) for (const [a, b] of [[1, 1], [1, -1], [-1, 1], [-1, -1]]) {
    const x = P.x + f[0] * hl * a + r[0] * hw * b, y = P.y + f[1] * hl * a + r[1] * hw * b;
    AIDS.near = Math.min(AIDS.near, kerbDist(x, y), carDist(x, y));
  }
  // wheel-path lines: from the bumper you're driving towards, following the current steering
  if (AIDS.mesh.visible) {
    const k = previewK(), back = P.gear < 0, sg = back ? -1 : 1, L = Math.min(14, 7 + Math.abs(P.v) * 1.2), N = AIDS.N, pos = AIDS.mesh.geometry.attributes.position.array;
    let x = P.x + f[0] * hl * sg, y = P.y + f[1] * hl * sg, h = P.a + k * hl * sg * 0.5; const ds = L / N;
    const pts = [];
    for (let i = 0; i <= N; i++) { pts.push([x, y, h]); const ff = F(h); x += ff[0] * ds * sg; y += ff[1] * ds * sg; h += k * ds * sg; }
    for (let l = 0; l < 2; l++) {
      const off = (l ? 1 : -1) * (hw - 0.12);
      pts.forEach(([px, py, ph], i) => {
        const rr = RT(ph), w = 0.09, j = ((l * (N + 1) + i) * 2) * 3;
        for (const [q, o] of [[0, off - w], [1, off + w]]) { const X = px + rr[0] * o, Y = py + rr[1] * o; pos[j + q * 3] = X; pos[j + q * 3 + 1] = 0.07; pos[j + q * 3 + 2] = -Y; }
      });
    }
    AIDS.mesh.geometry.attributes.position.needsUpdate = true;
    AIDS.mat.color.setHex(AIDS.near < 0.35 ? 0xff3b30 : AIDS.near < 0.8 ? 0xffb020 : 0x3ee07a);
  }
  // red screen edge + beeps
  const w = AIDS.near < 0.8 ? clamp((0.8 - AIDS.near) / 0.6, 0.15, 1) : 0;
  AIDS.el.style.opacity = w.toFixed(2);
  AIDS.beepT -= dt;
  if (AIDS.near < 0.8 && AIDS.beepT <= 0 && SET.snd !== false && Math.abs(P.v) > 0.05) { AIDS.beepT = AIDS.near < 0.3 ? 0.13 : AIDS.near < 0.55 ? 0.28 : 0.5; beep(); }
}
function tick(on) {   // indicator relay click
  if (SET.snd === false || !AC) return;
  try { const o = AC.createOscillator(), g = AC.createGain(); o.type = "square"; o.frequency.value = on ? 2100 : 1500; g.gain.setValueAtTime(0.05, AC.currentTime); g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.025); o.connect(g); g.connect(AC.destination); o.start(); o.stop(AC.currentTime + 0.03); } catch (e) {}
}
function beep() {
  try {
    AC = AC || new (window.AudioContext || window.webkitAudioContext)();
    const o = AC.createOscillator(), g = AC.createGain(); o.frequency.value = 1350; o.type = "sine";
    g.gain.setValueAtTime(0.0001, AC.currentTime); g.gain.exponentialRampToValueAtTime(0.18, AC.currentTime + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.07);
    o.connect(g); g.connect(AC.destination); o.start(); o.stop(AC.currentTime + 0.08);
  } catch (e) {}
}
