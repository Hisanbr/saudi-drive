// =====================================================================
// BOOT
// =====================================================================
function boot() {
  renderer = new THREE.WebGLRenderer({ canvas, antialias: !TOUCH && qLevel === 0, powerPreference: "high-performance" });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  scene = new THREE.Scene();
  scene.background = new THREE.Color(0xd9ecf7);
  scene.fog = new THREE.Fog(0xd9ecf7, 200, 450);
  camera = new THREE.PerspectiveCamera(62, innerWidth / innerHeight, 0.3, 400);
  HEMI = new THREE.HemisphereLight(0xffffff, 0xc9a877, 1.05); scene.add(HEMI);
  sun = new THREE.DirectionalLight(0xfff4e0, 1.65); sun.position.set(80, 140, 60); scene.add(sun); scene.add(sun.target);
  sun.shadow.mapSize.set(1024, 1024); Object.assign(sun.shadow.camera, { left: -70, right: 70, top: 70, bottom: -70, near: 10, far: 400 }); sun.shadow.bias = -0.0008;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  // sky: a big dome, deep blue above fading to a warm haze at the horizon
  const sky = new THREE.SphereGeometry(250, 24, 12), cols = [], top = new THREE.Color(0x3f8fd8), hor = new THREE.Color(0xd9ecf7);
  for (let i = 0; i < sky.attributes.position.count; i++) { const y = sky.attributes.position.getY(i) / 250; const c = hor.clone().lerp(top, clamp(y * 2.2, 0, 1)); cols.push(c.r, c.g, c.b); }
  sky.setAttribute("color", new THREE.Float32BufferAttribute(cols, 3));
  SKY = new THREE.Mesh(sky, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide, fog: false, depthWrite: false, depthTest: false })); SKY.renderOrder = -1; scene.add(SKY);
  initMats(); initGeo(); reserveLandmarks(); buildWorld(); buildLandmarks(); buildPractice(); buildPlayer(); makeAgents(); initMirror(); initSideMirrors(); initCockpitMirrors(); initAids();
  // your headlights: one spotlight from the front of the car
  HEAD = new THREE.SpotLight(0xfff3d6, 60, 90, 0.55, 0.45, 1.2); HEAD.position.set(0, 0.8, -1.8); HEAD.target.position.set(0, 0, -20); PM.add(HEAD); PM.add(HEAD.target);
  // glow around your headlamps (bigger on high beam)
  { const gt = canvasTex(64, 64, (c) => { const g = c.createRadialGradient(32, 32, 1, 32, 32, 31); g.addColorStop(0, "rgba(255,250,235,1)"); g.addColorStop(0.25, "rgba(255,240,200,.55)"); g.addColorStop(1, "rgba(255,230,180,0)"); c.fillStyle = g; c.fillRect(0, 0, 64, 64); });
    HGLOW = [];
    PM.traverse((o) => { if (o.isMesh && o.material === PM.userData.headMat) { const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: gt, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false })); sp.position.copy(o.position); sp.position.z -= 0.06; sp.scale.setScalar(1.5); sp.visible = false; PM.add(sp); HGLOW.push(sp); } }); }
  buildMyCar();
  applyTime();
  setQuality(qLevel); applyCam();
  setTimeout(() => loadAssets(), 400); cityUI();
  // version shown in the pause menu = the app's cache name (sw.js VERSION "sdz-NN" -> "v0.NN")
  try { caches.keys().then((ks) => { const n = Math.max(0, ...ks.map((k) => +(k.match(/^sdz-(\d+)$/) || [])[1] || 0)); if (n) $("#ver").textContent = "Version v0." + n; }).catch(() => {}); } catch (e) {}   // photos + sky light in the background (js/assets.js)
  addEventListener("resize", () => { renderer.setSize(innerWidth, innerHeight, false); camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); });
  respawn(0); updateCamera(0.016);
  document.body.dataset.state = "menu"; document.body.classList.toggle("touch", TOUCH);
  $("#loading").hidden = true;
  if (BOOT_GARAGE) { BOOT_GARAGE = false; openGarage(); }
  requestAnimationFrame(loop);
  if (location.hash === "#test") TEST.toggle();
  if (/-go/.test(location.hash)) { history.replaceState(null, "", location.pathname); startRun(); }
}
// menu buttons: the two modes build different worlds, so switching mode reloads the page and starts straight away
function chooseMode(m) {
  if (m === MODE || (m === "mission" && !FREE && !JM)) { startRun(); tryFull(); return; }
  try { localStorage.setItem("sdz.mode", m); } catch (e) {}
  location.hash = m + "-go"; location.reload();
}
$("#startBtn").onclick = () => { document.body.dataset.state = "missions"; state = "missions"; };
$("#mBack").onclick = () => { document.body.dataset.state = "menu"; state = "menu"; };
(() => {   // mission list: the Training route first, the jobs, then the Jeddah missions
  // v0.39: grouped, with level and your best stars (saved on this device by finishRun)
  const best = bestStars();
  const groups = [
    ["Jeddah missions", ((window.JEDDAH && window.JEDDAH.missions) || []).map((q, i) => ({ m: "jm:" + i, name: q.name, sub: q.brief, lvl: q.level }))],
    ["Jobs", [{ m: "taxi", name: "🚕 Taxi shift", sub: "3 random passengers · smooth driving scores comfort" }, { m: "delivery", name: "📦 Delivery run", sub: "4 fragile parcels and back to the depot" }]],
    ["Training", [{ m: "mission", name: "Training route", sub: "Town, highway & desert · checkpoints", lvl: "Easy" }, { m: "practice", name: "🅿 Practice ground", sub: "Empty lot + loop road · no traffic, no fines" }]],
  ];
  for (const [title, list] of groups) {
    const h = document.createElement("div"); h.className = "msec"; h.textContent = title; $("#mList").appendChild(h);
    list.forEach((q) => {
      const b = document.createElement("button"); b.className = "mlist" + (q.m === MODE ? " cur" : "");
      b.innerHTML = '<span class="mtop"><b></b><span><span class="best"></span> <span class="lvl"></span></span></span><small></small>';
      b.querySelector("b").textContent = q.name; b.querySelector("small").textContent = q.sub;
      const lv = b.querySelector(".lvl"); if (q.lvl) lv.textContent = q.lvl; else lv.remove();
      const st = best[q.m]; b.querySelector(".best").textContent = st ? "★".repeat(st) + "☆".repeat(3 - st) : "";
      b.onclick = () => chooseMode(q.m); $("#mList").appendChild(b);
    });
  }
})();
$("#freeBtn").onclick = () => chooseMode("free");
// garage: pick your car and colour (saved on this device; the page reloads to build the new car)
// v0.39: the garage shows your car turning slowly (camera orbit in updateCamera); picking a car or colour reloads straight
// back into the garage; "Test drive" opens the practice ground with this car.
function openGarage() { document.body.dataset.state = "garage"; state = "garage"; GAR.cam = SET.cam; SET.cam = "chase"; applyCam(); }
$("#garageBtn").onclick = openGarage;
$("#gBack").onclick = () => { SET.cam = GAR.cam || SET.cam; applyCam(); document.body.dataset.state = "menu"; state = "menu"; };
$("#gTest").onclick = () => { SET.cam = GAR.cam || SET.cam; saveSet(); chooseMode("practice"); };
const toGarage = () => { try { sessionStorage.setItem("sdz.garage", "1"); } catch (e) {} location.reload(); };
(() => {
  const list = $("#gList"), cols = $("#gCols");
  const bar = (v) => `<i style="width:${Math.round(clamp(v, 0, 1) * 100)}%"></i>`;
  Object.entries(window.CARS || {}).forEach(([k, C]) => {
    const b = document.createElement("button"); b.className = "mlist" + (k === CARKEY ? " cur" : "");
    b.innerHTML = `<b></b><small></small><span class="gstats">Pull <span class="gb">${bar(C.accel / 3.4)}</span> Top <span class="gb">${bar((C.top - 140) / 60)}</span> Brakes <span class="gb">${bar((C.brake - 7) / 3)}</span> Turning <span class="gb">${bar((C.steer - 0.7) / 0.5)}</span> Size <span class="gb">${bar((C.len - 3.8) / 1.6)}</span></span>`;
    b.querySelector("b").textContent = C.name; b.querySelector("small").textContent = C.note;
    b.onclick = () => { SET.car = k; SET.cam = GAR.cam || SET.cam; saveSet(); toGarage(); };
    list.appendChild(b);
  });
  (window.CAR_COLORS || []).forEach((c, i) => {
    const s = document.createElement("button"); s.className = "swatch" + ((SET.color ?? 0) === i ? " cur" : ""); s.style.background = "#" + c.toString(16).padStart(6, "0");
    s.onclick = () => { SET.color = i; SET.cam = GAR.cam || SET.cam; saveSet(); toGarage(); }; cols.appendChild(s);
  });
})();
$("#endFree").onclick = () => { finishRun(); };
if (PRACTICE) document.body.classList.add("practice");
// v0.40 fix: boot() is async and ends by showing the menu, so a garage reload (after picking a car / colour) opens the garage
// at the END of boot (BOOT_GARAGE), not before it. You stay in the garage; Back = menu, Test drive = practice ground.
let BOOT_GARAGE = false;
try { if (sessionStorage.getItem("sdz.garage")) { sessionStorage.removeItem("sdz.garage"); BOOT_GARAGE = true; } } catch (e) {}
tap("#pkStart", () => { if (state === "play") practiceStart(); });
tap("#mamuBtn", () => { if (state === "play") mamuPress(); });
if (FREE) { document.body.classList.add("free"); $("#toCp").textContent = "Put my car back on the road"; $("#restart").textContent = JM ? "Restart mission" : "Restart free drive"; }
$("#againBtn").onclick = () => startRun();
$("#resume").onclick = () => { togglePause(); tiltZero(); };
$("#restart").onclick = () => startRun();
$("#toCp").onclick = () => { togglePause(); FREE ? recover() : respawn(); };
$("#quit").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
$("#sCam2").onclick = () => toggleCam();
$("#homeBtn").onclick = () => { state = "menu"; document.body.dataset.state = "menu"; };
const bindSet = (id, key, fmtv) => { const el = $(id); const show = () => (el.textContent = fmtv(SET[key])); show(); el.onclick = () => { SET[key] = el.dataset.next ? JSON.parse(el.dataset.next)[String(SET[key])] ?? SET[key] : !SET[key]; saveSet(); show(); if (key === "cam") applyCam(); if (key === "quality") setQuality(SET.quality === "auto" ? qLevel : +SET.quality); }; };
bindSet("#sVib", "vib", (v) => `Vibration: ${v === false ? "off" : v === "strong" ? "strong" : "light"} (fines, crashes, kerbs)`);
bindSet("#sCtl", "ctl", (v) => `Steering control: ${{ wheel: "wheel", buttons: "◀ ▶ buttons", tilt: "tilt the phone" }[v || "wheel"]}`);
bindSet("#sSide", "side", (v) => `Wheel side: ${v === "right" ? "right (pedals left)" : "left (pedals right)"}`);
$("#sSide").addEventListener("click", applyCtlMode);
bindSet("#sRet", "ret", (v) => `Wheel return: ${+v >= 1.5 ? "quick" : +v && +v < 0.9 ? "slow" : "normal"} (how fast it straightens when you let go)`);
bindSet("#sTiltInv", "tiltInv", (v) => `Tilt direction: ${v ? "inverted" : "normal"} (tilt steering)`);
$("#sCtl").addEventListener("click", applyCtlMode);
bindSet("#sTrail", "trail", (v) => `Practice trail: ${v === false ? "off" : "on"} (where you drove)`);
bindSet("#sGood", "good", (v) => `Good-job chime: ${v === false ? "off" : "on"} (when you follow a rule)`);
bindSet("#sSteer", "steer", (v) => `Steering sensitivity: ${v <= 0.8 ? "gentle" : v >= 1.25 ? "sharp" : "normal"}`);
bindSet("#sCards", "cards", (v) => `Sign cards: ${v ? "on" : "off"}`);
bindSet("#sCam", "cam", (v) => `Camera: ${v === "driver" ? "driver's eye" + (TOUCH ? " (best on PC / tablet)" : "") : v === "bonnet" ? "cockpit" : "behind car"}`);
bindSet("#sSnd", "snd", (v) => `Sound: ${v === false ? "off" : "on"}`);
$("#sTime").onclick = $("#mTime").onclick = () => cycleTime();
bindSet("#sAids", "aids", (v) => `Driving aids: ${v === false ? "off" : "on"} (wheel-path lines + kerb sensor)`);
bindSet("#sSmir", "sidemir", (v) => `Side mirrors: ${v === false ? "off" : "on"} (cockpit + driver view)`);
bindSet("#sMir", "mirror", (v) => `Rear-view mirror: ${v === false ? "off" : "on"} (driver/bonnet view)`);
bindSet("#sPhys", "phys", (v) => `Physics: ${(v || "jolt") === "jolt" ? "Jolt (real suspension + tyres)" : "Classic"}${(v || "jolt") === "jolt" && !JPH.on && JPH.err ? " — not available here" : ""}`);
$("#sPhys").addEventListener("click", () => location.reload());
bindSet("#sWl", "wlock", (v) => `Steering lock: ${+v || (TOUCH ? 270 : 540)}° to full lock${{ 540: " (real car)", 270: " (phone)" }[+v || (TOUCH ? 270 : 540)] || ""}`);
bindSet("#sTex", "tex", (v) => `Textures: ${{ low: "low (drawn in code, no download)", med: "medium (1K photos)", high: "high (2K photos)" }[v || (TOUCH ? "med" : "high")]}`);
$("#sTex").addEventListener("click", () => location.reload());
bindSet("#sChime", "chime", (v) => `Speed chime: ${v === false ? "off" : "on"} (ding when over the limit)`);
bindSet("#sFps", "fps", (v) => `Show FPS: ${v === false ? "off" : "on"}`);
bindSet("#sQ2", "quality", (v) => `Graphics: ${v === "auto" ? "auto" : ["high", "medium", "low", "lowest"][+v]}`);
$("#sQ2").addEventListener("click", () => { const q = $("#sQ"); if (q) q.textContent = $("#sQ2").textContent; });
bindSet("#sLook", "look", (v) => `Quick-look buttons 👀: ${v === false ? "off" : "on"} (hold to look left / right)`);
const applyLookBtns = () => document.body.classList.toggle("nolook", SET.look === false);
$("#sLook").addEventListener("click", applyLookBtns); applyLookBtns();
// v0.40 pause menu in tabs (Drive · Controls · View · Sound & feel · Graphics); the last tab is remembered
function pauseTab(t) {
  document.querySelectorAll(".ptabs button").forEach((b) => b.classList.toggle("on", b.dataset.tab === t));
  document.querySelectorAll(".ppane").forEach((p) => p.classList.toggle("on", p.dataset.pane === t));
  if (SET.ptab !== t) { SET.ptab = t; saveSet(); }
}
document.querySelectorAll(".ptabs button").forEach((b) => (b.onclick = () => pauseTab(b.dataset.tab)));
pauseTab(SET.ptab || "drive");
if (!SET.carDetail) SET.carDetail = TOUCH ? "lo" : "full";
bindSet("#sCarDet", "carDetail", (v) => `Your car detail: ${(v || (TOUCH ? "lo" : "full")) === "lo" ? "light (faster, phones)" : "full (best look)"}`);
$("#sCarDet").addEventListener("click", () => location.reload());
bindSet("#sQ", "quality", (v) => `Graphics: ${v === "auto" ? "auto" : ["high", "medium", "low", "lowest"][+v]}`);
function tryFull() { if (TOUCH && document.documentElement.requestFullscreen) document.documentElement.requestFullscreen().catch(() => {}); }

// headless test hooks
window.SDZ = { WORLD, SET, SG, get renderer() { return renderer; }, get scene() { return scene; }, practiceIn, palaceIn, openIn, GATE, PAL, mamuPress, OFFR, LOOK, get TUN() { return window.TUNING; }, openGarage, practiceStart, PRACT, GAS_CURVE, TILT, WHL, get CAR() { return CAR; }, city: { NAV, JOBS, navGo, navClear, addrOf, startDelivery, stopJobs, hitchSpawn, openMap, closeMap, LANDMARKS, randomSpot: (min, max) => randomSpot(P.x, P.y, min, max) }, hero: () => ({ on: !!PM.userData.hero, err: HERO.err, wheels: (PM.userData.wheels || []).length, car: CARKEY }), sound: () => SG.out || null, wheelDeg: () => WHEEL_DEG(), JPH, jolt: () => joltInfo(), assets: () => assetInfo(), loadAssets, spot: (d) => { const r = spot(d); return { e: r.e.id, dir: r.dir, s: r.s }; }, places: () => window.PLACES, AIDS, toggleLights, toggleHaz, T, tfPut, kerbDist,
  P, RUN, RT: RT_, NET, NP, JM, JOB, AG, TF, findRoute: (a, b) => findRoute(NET, a, b), start: () => { startRun(); Object.assign(P, { engine: true, park: false, gear: 1, sel: "D" }); },   // tests: ready to drive
  startCold: startRun, ignition, selectGear, respawn, IN, AP,
  setAuto(v) { AUTO = v; if (v) { P.belt = true; if (SET.night) { P.beam = 1; applyLights(); } } },
  // put the car on any road of the network: edge id, metres along it, metres right of the centre (in the driving direction), direction +1/-1
  place(eid, s, dl = "right", dir = 1, kmh = 0) {   // dl: metres right of the centre, or "right" / "inner" lane
    const e = NET.edges[eid], p = e.pts.reduce((b, q) => (Math.abs(q.s - s) < Math.abs(b.s - s) ? q : b), e.pts[0]);
    if (dl === "right") dl = p.off; else if (dl === "inner") dl = p.off - LANE * (lanesOfPt(p) - 1);
    const h = p.a + (dir > 0 ? 0 : Math.PI), r = RT(h);
    Object.assign(P, { x: p.x + r[0] * dl, y: p.y + r[1] * dl, a: h, v: kmh / 3.6, gear: 1, sel: "D", park: false, engine: true, steer: 0, ind: 0 });
    P.loc = locate(P.x, P.y, null); P.idx = P.loc.i; P.s = P.loc.s; netReset();
    return { e: e.id, kind: e.route ? "route" : "side", lim: NP.lim };
  },
  sim(sec, dt = 1 / 60) { for (let t = 0; t < sec && state === "play"; t += dt) step(dt); return { s: P.s, fines: RUN.fines.map((f) => f.en), mistakes: RUN.mistakes.map((m) => m.en + " @" + m.where), state, v: P.v }; },
};
Promise.all([loadModels(), initJolt()]).then(() => { try { boot(); } catch (e) { $("#bootMsg").textContent = "Could not start 3D: " + e.message; console.error(e); } });
