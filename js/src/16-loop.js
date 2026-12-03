// =====================================================================
// GAME STATES, LOOP, AUTO-QUALITY
// =====================================================================
let state = "menu", last = 0, ACC = 0;
const STEP = 1 / 90;   // physics runs at a fixed 90 steps per second, whatever the screen speed
// ---- rear-view mirror (driver and bonnet cameras): the scene seen backwards into a small texture, shown mirrored ----
const MIR = { n: 0, rect: null };
function initMirror() {
  MIR.rt = new THREE.WebGLRenderTarget(384, 96);
  MIR.cam = new THREE.PerspectiveCamera(42, 4, 0.3, 170);
  MIR.sc = new THREE.Scene(); MIR.oc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 2);
  const tex = MIR.rt.texture; tex.repeat.set(-1, 1); tex.offset.set(1, 0);   // flip left-right like a real mirror
  const q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({ map: tex, depthTest: false, depthWrite: false })); q.position.z = -1; MIR.sc.add(q);
  addEventListener("resize", () => (MIR.rect = null));
}
function renderMirror() {
  const on = SET.mirror !== false && (state === "play" || state === "pause") && SET.cam !== "chase";
  if (document.body.classList.contains("mirror") !== on) { document.body.classList.toggle("mirror", on); MIR.rect = null; }
  if (!on || !MIR.rt) return;
  if (!MIR.rect) { const r = $("#mirror").getBoundingClientRect(); if (!r.width) return; MIR.rect = r; MIR.cam.aspect = r.width / r.height; MIR.cam.updateProjectionMatrix(); }
  if (!(TOUCH && ++MIR.n % 2)) {   // phones: refresh the mirror every second frame
    const f = F(P.a);
    MIR.cam.position.copy(V3(P.x + f[0] * 0.2, P.y + f[1] * 0.2, 1.3)); MIR.cam.lookAt(V3(P.x - f[0] * 30, P.y - f[1] * 30, 1.0));
    PM.visible = false; renderer.setRenderTarget(MIR.rt); renderer.render(scene, MIR.cam); renderer.setRenderTarget(null); PM.visible = true;
  }
  const r = MIR.rect;
  renderer.autoClear = false;
  renderer.setViewport(r.left, innerHeight - r.bottom, r.width, r.height); renderer.setScissor(r.left, innerHeight - r.bottom, r.width, r.height); renderer.setScissorTest(true);
  renderer.render(MIR.sc, MIR.oc);
  renderer.setScissorTest(false); renderer.setViewport(0, 0, innerWidth, innerHeight); renderer.autoClear = true;
}
// ---- side mirrors (v0.34, driver view): each door mirror shows the road behind on its side, live.
// Phones refresh them in turns (every 4th frame each); setting "Side mirrors" switches them off.
const SIDEMIR = { n: 0, list: [] };
function initSideMirrors() {
  for (const gl of (DASH && DASH.userData.mirrors) || []) {
    const rt = new THREE.WebGLRenderTarget(TOUCH ? 192 : 288, TOUCH ? 112 : 168), cam = new THREE.PerspectiveCamera(28, 0.19 / 0.11, 0.5, 160);
    rt.texture.repeat.set(-1, 1); rt.texture.offset.set(1, 0); rt.texture.colorSpace = THREE.SRGBColorSpace;
    gl.material = new THREE.MeshBasicMaterial({ map: rt.texture, fog: false }); SIDEMIR.list.push({ gl, rt, cam, sd: gl.userData.side });
  }
}
function renderSideMirrors() {
  if (!SIDEMIR.list.length || SET.sidemir === false || SET.cam !== "driver" || state !== "play") return;
  SIDEMIR.n++;
  const f = F(P.a), r = RT(P.a);
  for (let i = 0; i < SIDEMIR.list.length; i++) {
    if (TOUCH ? SIDEMIR.n % 4 !== i * 2 : SIDEMIR.n % 2 !== i) continue;
    const M = SIDEMIR.list[i], sd = M.sd;
    // camera at the mirror, looking back and a little outwards (like a well-set mirror)
    const mx = P.x + r[0] * sd * 1.05 + f[0] * 0.98, my = P.y + r[1] * sd * 1.05 + f[1] * 0.98, mh = CAR.seat - 0.22;
    M.cam.position.copy(V3(mx, my, mh));
    M.cam.lookAt(V3(mx - f[0] * 30 + r[0] * sd * 4, my - f[1] * 30 + r[1] * sd * 4, mh - 0.5));
    const bodyVis = PM.userData.body ? PM.userData.body.visible : true;
    DASH.visible = false; if (PM.userData.body) PM.userData.body.visible = true;   // you see your own car's flank, not the inside
    renderer.setRenderTarget(M.rt); renderer.render(scene, M.cam); renderer.setRenderTarget(null);
    DASH.visible = true; if (PM.userData.body) PM.userData.body.visible = bodyVis;
  }
}
// ---- v0.38 cockpit-view side mirrors: two small mirrors beside the rear-view mirror (like classic mobile driving games),
// drawn straight onto the screen; phones refresh each one every 4th frame. Setting "Side mirrors".
const CMIR = { n: 0, list: [] };
function initCockpitMirrors() {
  for (const sd of [-1, 1]) {
    const rt = new THREE.WebGLRenderTarget(TOUCH ? 160 : 240, TOUCH ? 100 : 150), cam = new THREE.PerspectiveCamera(30, 1.6, 0.5, 160);
    const tex = rt.texture; tex.repeat.set(-1, 1); tex.offset.set(1, 0); tex.colorSpace = THREE.SRGBColorSpace;
    const sc = new THREE.Scene(), q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({ map: tex, depthTest: false, depthWrite: false })); q.position.z = -1; sc.add(q);
    CMIR.list.push({ sd, rt, cam, sc, el: $(sd < 0 ? "#smL" : "#smR"), rect: null });
  }
  addEventListener("resize", () => CMIR.list.forEach((M) => (M.rect = null)));
}
function renderCockpitMirrors() {
  const on = SET.sidemir !== false && SET.cam === "bonnet" && (state === "play" || state === "pause");
  if (document.body.classList.contains("cmir") !== on) { document.body.classList.toggle("cmir", on); CMIR.list.forEach((M) => (M.rect = null)); }
  if (!on || !CMIR.list.length) return;
  CMIR.n++;
  const f = F(P.a), r = RT(P.a);
  CMIR.list.forEach((M, i) => {
    if (!M.rect) { const b = M.el.getBoundingClientRect(); if (!b.width) return; M.rect = b; M.cam.aspect = b.width / b.height; M.cam.updateProjectionMatrix(); }
    if (!TOUCH || CMIR.n % 4 === i * 2) {
      const sd = M.sd, mx = P.x + r[0] * sd * (CAR.width / 2 + 0.3) + f[0] * (CAR.len * 0.15), my = P.y + r[1] * sd * (CAR.width / 2 + 0.3) + f[1] * (CAR.len * 0.15), mh = CAR.seat - 0.15;
      M.cam.position.copy(V3(mx, my, mh)); M.cam.lookAt(V3(mx - f[0] * 30 + r[0] * sd * 7, my - f[1] * 30 + r[1] * sd * 7, mh - 0.6));
      const bv = PM.userData.body ? PM.userData.body.visible : true; if (PM.userData.body) PM.userData.body.visible = true;
      renderer.setRenderTarget(M.rt); renderer.render(scene, M.cam); renderer.setRenderTarget(null);
      if (PM.userData.body) PM.userData.body.visible = bv;
    }
    const b = M.rect; renderer.autoClear = false;
    renderer.setViewport(b.left, innerHeight - b.bottom, b.width, b.height); renderer.setScissor(b.left, innerHeight - b.bottom, b.width, b.height); renderer.setScissorTest(true);
    renderer.render(M.sc, MIR.oc);
    renderer.setScissorTest(false); renderer.setViewport(0, 0, innerWidth, innerHeight); renderer.autoClear = true;
  });
}
function setQuality(l) {
  qLevel = clamp(l, 0, 3); const q = QL[qLevel];
  renderer.setPixelRatio(Math.min(devicePixelRatio || 1, q.pr));
  renderer.setSize(innerWidth, innerHeight, false);
  scene.fog.near = q.fog * 0.45; scene.fog.far = q.fog; camera.far = q.fog + 30; camera.updateProjectionMatrix();
  renderer.shadowMap.enabled = !!q.sh; if (sun) sun.castShadow = !!q.sh;
}
const FPS = { t: 0, n: 0, warm: 3, slow: 0, fast: 0, fps: 0 };
// on-screen FPS counter (setting "Show FPS"): frames per second over the last half second + the graphics level
const FPSC = { t: 0, n: 0, worst: 0, el: null };
function fpsCounter(dt) {
  if (!FPSC.el) FPSC.el = $("#fpsBox");
  const on = SET.fps !== false && state === "play"; FPSC.el.style.display = on ? "block" : "none"; if (!on) return;
  FPSC.t += dt; FPSC.n++; FPSC.worst = Math.max(FPSC.worst, dt);
  if (FPSC.t >= 0.5) { FPSC.el.textContent = `${Math.round(FPSC.n / FPSC.t)} fps · slowest ${Math.round(FPSC.worst * 1000)} ms · ${["high", "med", "low", "lowest"][qLevel]}`; FPSC.t = FPSC.n = 0; FPSC.worst = 0; }
}
function autoQuality(dt) {
  if (SET.quality !== "auto" || state !== "play") return;
  if (FPS.warm > 0) { FPS.warm -= dt; return; }
  FPS.t += dt; FPS.n++;
  if (FPS.t < 2.5) return;
  const fps = (FPS.fps = FPS.n / FPS.t); FPS.t = FPS.n = 0;
  if ((fps < 40 && qLevel < 2) || (fps < 26 && qLevel < 3)) { if (++FPS.slow >= 2) { setQuality(qLevel + 1); FPS.slow = 0; FPS.warm = 2; } } else FPS.slow = 0;
  if (fps > 57 && qLevel > 0) { FPS.fast += 2.5; if (FPS.fast >= 20) { setQuality(qLevel - 1); FPS.fast = 0; FPS.warm = 2; } } else FPS.fast = 0;
}
function step(dt) {
  RUN.t += dt;
  if (T.accident > 0) { T.accident -= dt; if (T.accident <= 0) (FREE ? recover() : respawn()); updateAgents(dt); updateLights(dt); return; }
  if (respawnT > 0) { respawnT -= dt; if (respawnT <= 0) respawn(); }
  const prevS = physics(dt); trackSafe(dt);
  updateLights(dt);
  updateAgents(dt);
  if (checkBounds(dt)) return;
  checkRules(dt, prevS);
  if (JM) checkReroute(dt);
  cityStep(dt); practiceStep(dt);
}
function loop(t) {
  requestAnimationFrame(loop);
  const dt = Math.min(0.1, (t - last) / 1000 || 0.016); last = t;
  if (state === "play") {
    // v0.35 smoothness: the physics steps exactly up to THIS frame's time (equal small steps, each <= 1/90 s), so every
    // picture shows the car where it really is now — no stepping out of time with the screen (that was the judder).
    const fdt = dt * (TEST.fast ? 4 : 1), n = Math.min(24, Math.max(1, Math.ceil(fdt / STEP - 1e-6))), h = fdt / n;
    for (let i = 0; i < n && state === "play"; i++) step(h);
    HUD.frame(); TEST.frame();
  }
  autoQuality(dt); fpsCounter(dt);
  if (PM) { updateCamera(dt); updateAids(dt); updateMyCar(dt); if (state === "garage") garageCam(dt); }
  renderer.render(scene, camera);
  renderSideMirrors();
  renderMirror();
  renderCockpitMirrors();
}
function startRun() {
  T.lastAcc = T.lastCrash = -99; P.push = null; P.spin = 0; SAFE.q = []; SAFE.ok = false;
  RUN.fines = []; RUN.mistakes = []; RUN.spd = {}; RUN.done = new Set(); RUN.doneT = {}; RUN.t = 0; RUN.over = false; RUN.cp = 0; RUN.finished = false; RUN.good = 0; RUN.goodT = {};
  WORLD.signs.forEach((g) => (g.shown = false)); RT_.EV.forEach((e) => (e.shown = false));
  RT_.juncs.forEach((J) => { const N = J.n || J; N.light = null; N.sigL = N.sigR = false; N.minV = 99; });
  WORLD.cones.forEach((c) => (c.hit = false));
  const m4 = new THREE.Matrix4();
  WORLD.cones.forEach((c, i) => { m4.makeTranslation(c.x, 0.38, -c.y); WORLD.coneMesh.setMatrixAt(i, m4); }); WORLD.coneMesh.instanceMatrix.needsUpdate = true;
  P.belt = false; respawn(0);
  Object.assign(P, { engine: false, cranking: false, park: true, gear: 0, sel: "P" }); SG.rpm = 0;   // v0.39: every drive starts with the engine off, in P
  if (PRACTICE) { practiceStart(); RUN.god = true; P.belt = true; } AG.forEach((o) => o.reset()); tfReset();
  HUD.update(); state = "play";
  if (JOBK) { jobSeed = navigator.webdriver ? 12345 : (Date.now() % 2147483646) + 1; /* automated tests repeat the same jobs */ Object.assign(JOB, { stage: "pickup", done: 0, comfort: 100, roughT: 0 }); TARGET = randomSpot(P.x, P.y); setRoute({ e: NET.spawn.e, dir: NET.spawn.dir, s: NET.spawn.s }); jobMarker(); }
  if (PRACTICE) HUD.banner("Practice ground: no traffic, no fines. Try the straight, the slalom, the circles. ↺ Start puts you back.", 6);
  else if (JM) HUD.banner(JM.name + ": " + JM.brief + " Fasten your seat belt.", 6);
  else if (FREE) HUD.banner("Free drive in Jeddah: go anywhere. Fasten your seat belt. Fines still count!", 5);
  HUD.banner("🔑 Hold the brake and tap the key to start, then shift to D", 6);
  document.body.dataset.state = "play";
  FPS.warm = 3;
}
// ---- taxi / delivery jobs: arrive in the green box, the next target appears; passenger comfort is scored
const JOB = { stage: "pickup", done: 0, total: 0, comfort: 100, roughT: 0, marker: null, ped: null };
function jobMarker() {
  if (!JOB.marker) {
    JOB.marker = new THREE.Group();
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(2.4, 2.4, 2.2, 24, 1, true), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.35, side: THREE.DoubleSide, depthWrite: false }));
    ring.position.y = 1.1; JOB.marker.add(ring);
    const pad = new THREE.Mesh(new THREE.CircleGeometry(2.4, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0x2fd27a, transparent: true, opacity: 0.45, depthWrite: false })); pad.position.y = 0.06; JOB.marker.add(pad);
    scene.add(JOB.marker);
    JOB.ped = pedMesh(0x2c62b8); scene.add(JOB.ped);
  }
  const p = pointAt(WORLD.finish.s, 0); JOB.marker.position.copy(V3(p.x, p.y, 0));
  const r = RT(p.a), side = p.p.hw - p.p.off + 2.6;
  place(JOB.ped, p.x + r[0] * side, p.y + r[1] * side, p.a - Math.PI / 2);
  JOB.ped.visible = JOBK === "taxi" && JOB.stage === "pickup";
}
function jobNew() {
  TARGET = randomSpot(P.x, P.y);
  setRoute({ e: NP.e || NET.spawn.e, dir: NP.dir || 1, s: NP.e ? NP.s : NET.spawn.s });
  jobMarker();
}
function jobArrive() {
  if (JOBK === "taxi") {
    if (JOB.stage === "pickup") { JOB.stage = "drop"; HUD.banner("Passenger in 🙂 Drive smoothly to the green marker.", 3); vibrate(30); jobNew(); return; }
    JOB.done++; JOB.stage = "pickup";
    if (JOB.done >= 3) { finishRun(); return; }
    HUD.banner(`Passenger dropped off (${JOB.done}/3). Next pickup on the map.`, 3); jobNew();
  } else {
    JOB.done++;
    if (JOB.done >= 5) { finishRun(); return; }
    HUD.banner(JOB.done === 4 ? "Last parcel delivered. Back to the depot." : `Parcel delivered (${JOB.done}/4). Next address on the GPS.`, 3); jobNew();
  }
}
function jobComfort(dt) {   // passenger / fragile parcel aboard: hard braking, hard acceleration or sharp turns cost comfort
  const aboard = JOBK === "delivery" || JOB.stage === "drop";
  JOB.roughT -= dt;
  if (!aboard || JOB.roughT > 0) return;
  const rough = FEEL.lon < -4.0 ? "hard braking" : FEEL.lon > 2.9 ? "hard acceleration" : Math.abs(FEEL.lat) > 4.2 ? "a sharp turn" : null;
  if (rough) { JOB.comfort = Math.max(0, JOB.comfort - 8); JOB.roughT = 1.5; HUD.mistake({ en: JOBK === "taxi" ? "Passenger: that was rough!" : "Careful, fragile parcels!", tip: "Too much " + rough + ". Comfort " + JOB.comfort + "%" }); }
}
const bestStars = () => { try { return JSON.parse(localStorage.getItem("sdz.best") || "{}"); } catch (e) { return {}; } };
const GAR = { cam: null };
function finishRun() {
  RUN.finished = true; RUN.over = true; state = "result"; document.body.dataset.state = "result";
  const mn = RUN.fines.reduce((a, f) => a + f.min, 0), mx = RUN.fines.reduce((a, f) => a + f.max, 0);
  const perfect = !RUN.fines.length && !RUN.mistakes.length;
  let stars = perfect ? 3 : !RUN.fines.length ? 2 : 1;   // 3 = no fines, no mistakes; 2 = no fines; 1 = finished
  if (JOBK) stars = RUN.fines.length ? 1 : JOB.comfort >= 90 ? 3 : JOB.comfort >= 70 ? 2 : 1;
  $("#resStars").textContent = "★".repeat(stars) + "☆".repeat(3 - stars);
  if (!PRACTICE && !(FREE && !JM)) { const b = bestStars(); if ((b[MODE] || 0) < stars) { b[MODE] = stars; try { localStorage.setItem("sdz.best", JSON.stringify(b)); } catch (e) {} } }
  $("#resHead").textContent = perfect ? "Perfect drive!" : RUN.fines.length ? (FREE ? "Drive finished — with fines" : "Mission complete — with fines") : "Zero fines!";
  $("#resSum").textContent = mn ? `SAR ${fmt(mn)}${mx > mn ? " – " + fmt(mx) : ""}` : "SAR 0";
  $("#resSum").classList.toggle("bad", mn > 0);
  const m = Math.floor(RUN.t / 60), s = Math.round(RUN.t % 60);
  $("#resTime").textContent = `Time ${m}:${String(s).padStart(2, "0")} · ${RUN.fines.length} fine${RUN.fines.length === 1 ? "" : "s"} · ${RUN.mistakes.length} mistake${RUN.mistakes.length === 1 ? "" : "s"}${RUN.good ? ` · ✓ ${RUN.good} good move${RUN.good === 1 ? "" : "s"}` : ""}`;
  const ul = $("#resList"); ul.innerHTML = "";
  RUN.fines.forEach((f) => { const li = document.createElement("li"); li.className = "f"; li.textContent = `${f.en} — SAR ${fmt(f.min)}${f.max > f.min ? "–" + fmt(f.max) : ""}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  RUN.mistakes.forEach((f) => { const li = document.createElement("li"); li.textContent = `${f.en}${f.where ? " · " + f.where : ""}`; ul.appendChild(li); });
  if (perfect) { const li = document.createElement("li"); li.textContent = "Not a single mistake. That's the habit you want."; ul.appendChild(li); }
  if (JOBK) { const li = document.createElement("li"); li.textContent = `${JOBK === "taxi" ? "Passenger" : "Parcel"} comfort: ${JOB.comfort}%`; ul.prepend(li); $("#resHead").textContent = JOBK === "taxi" ? "Shift complete" : "All parcels delivered"; }
}
function togglePause() {
  if (state === "play") { hornAudio(false); state = "pause"; document.body.dataset.state = "pause"; for (const k in IN) IN[k] = 0; KB.gas = KB.brake = 0; }
  else if (state === "pause") { state = "play"; document.body.dataset.state = "play"; }
}
document.addEventListener("visibilitychange", () => { if (document.hidden && state === "play") togglePause(); });

