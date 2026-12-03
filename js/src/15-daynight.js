// =====================================================================
// DAY / NIGHT — night: dark sky, lit windows and street lamps, headlights (switch yours on!)
// =====================================================================
let HEAD = null;
// time of day: day · sunset (Update 0: low warm sun, orange haze) · night. SET.night stays true only at night (rules use it).
const TIMES = ["day", "sunset", "night"];
const timeKey = () => (TIMES.includes(SET.time) ? SET.time : SET.night === true ? "night" : "day");
const TLOOK = {
  day:    { bg: 0xd9ecf7, top: 0x3f8fd8, hemi: [1.05, 0xffffff, 0xc9a877], sun: [1.65, 0xfff4e0], sunOff: [60, 140, 45] },
  sunset: { bg: 0xf0b98a, top: 0x5a6fa8, hemi: [0.8, 0xffd6b0, 0x9a7458], sun: [1.45, 0xffa45c], sunOff: [120, 38, 60] },
  night:  { bg: 0x0c1526, top: 0x050a18, hemi: [0.32, 0x8fa6d6, 0x2a2418], sun: [0.12, 0x9fb6ff], sunOff: [60, 140, 45], hor: 0x1c2a48 },
};
function cycleTime() { const i = TIMES.indexOf(timeKey()); SET.time = TIMES[(i + 1) % 3]; SET.night = SET.time === "night"; saveSet(); applyTime(); }
function applyTime() {
  const tk = timeKey(), L = TLOOK[tk], n = tk === "night"; SET.night = n;
  document.body.classList.toggle("night", n); document.body.classList.toggle("sunset", tk === "sunset");
  const bg = new THREE.Color(L.bg);
  scene.background = bg; scene.fog.color.copy(bg);
  HEMI.intensity = L.hemi[0]; HEMI.color.setHex(L.hemi[1]); HEMI.groundColor.setHex(L.hemi[2]);
  sun.intensity = L.sun[0]; sun.color.setHex(L.sun[1]); SUNOFF = L.sunOff;
  if (renderer) loadSky();
  if (SKY) { const top = new THREE.Color(L.top), hor = new THREE.Color(L.hor ?? L.bg), pos = SKY.geometry.attributes.position, col = SKY.geometry.attributes.color;
    for (let i = 0; i < pos.count; i++) { const c = hor.clone().lerp(top, clamp((pos.getY(i) / 250) * 2.2, 0, 1)); col.setXYZ(i, c.r, c.g, c.b); } col.needsUpdate = true; }
  (WORLD.bldMats || []).forEach((m) => { m.emissive.setHex(n ? 0xffffff : 0x000000); m.emissiveIntensity = n ? 0.85 : 0; });
  if (WORLD.pools) WORLD.pools.visible = n;
  if (MAT.lampHead) MAT.lampHead.color.setHex(n ? 0xfff2c8 : 0x8f969c);
  if (HEAD) applyLights();
  $("#sTime").textContent = `Time: ${tk}`; $("#mTime").textContent = n ? "🌙 Night drive" : tk === "sunset" ? "🌇 Sunset drive" : "☀️ Day drive";
}
function applyLights() {   // your headlights
  // beam: 0 off, 1 low (dipped), 2 high (main). Holding Flash = high beam for as long as you hold it.
  P.lights = P.beam > 0;
  const hi = P.beam === 2 || IN.flash > 0, on = P.lights || IN.flash > 0;
  HEAD.visible = on; HEAD.intensity = (SET.night ? 60 : 8) * (hi ? 1.7 : 1); HEAD.distance = hi ? 170 : 75; HEAD.angle = hi ? 0.42 : 0.55;
  HEAD.target.position.set(0, hi ? 0.4 : 0, hi ? -70 : -22);
  PM.userData.headMat.color.setHex(on ? 0xffffff : 0xe8e2c8);
  if (HGLOW) { HGLOW.forEach((g) => { g.visible = on && SET.cam === "chase"; g.scale.setScalar(hi ? 2.6 : 1.5); g.material.opacity = SET.night ? (hi ? 0.95 : 0.7) : IN.flash > 0 ? 1 : 0.35; if (IN.flash > 0 && !SET.night) g.scale.setScalar(3.4); }); }   // v0.38: a flash shows in daylight too
  AIDS.lightKey = (on ? 1 : 0) + (hi ? 2 : 0);
  const b = $("#lightBtn"); b.classList.toggle("on", P.beam === 1); b.classList.toggle("hi", P.beam === 2);
  b.textContent = P.beam === 2 ? "🔆 High" : P.beam === 1 ? "💡 Low" : "💡 Off";
}
function toggleLights() { P.beam = (P.beam + 1) % 3; applyLights(); HUD.banner(P.beam === 2 ? "High beam" : P.beam === 1 ? "Headlights on (low beam)" : "Headlights off", 1.2); }
function toggleHaz() { P.haz = !P.haz; $("#hazBtn").classList.toggle("on", P.haz); HUD.banner(P.haz ? "Hazard lights on" : "Hazard lights off", 1.2); }
let HGLOW = null, SUNOFF = [60, 140, 45];

