// =====================================================================
// INPUT
// =====================================================================
const IN = { gas: 0, brake: 0, left: 0, right: 0, horn: 0, flash: 0 };   // gas/brake: 0..1 (progressive)
const KB = { gas: 0, brake: 0, g: 0, b: 0 };                  // keyboard pedals: press builds up over about half a second
const WHL = { id: null, v: 0, la: 0, lx: 0 };
// on-screen steering wheel. v0.33: close to a real car — full lock after 1.5 turns (540°) by default, so small finger
// moves make small corrections. Setting "Steering ratio": real 540° · medium 360° · quick 220°.
const WHEEL_DEG = () => +SET.wlock || 540;
const WHEEL_LOCK_RAD = () => WHEEL_DEG() * Math.PI / 180;
let AUTO = false;
const KEYS = { KeyH: "horn", KeyF: "flash", ArrowUp: "gas", KeyW: "gas", ArrowDown: "brake", KeyS: "brake", ArrowLeft: "left", KeyA: "left", ArrowRight: "right", KeyD: "right" };
addEventListener("keydown", (e) => {
  if (e.repeat) return;
  if (KEYS[e.code]) { const k = KEYS[e.code]; if (k === "gas" || k === "brake") KB[k] = 1; else IN[k] = 1; e.preventDefault(); }
  if (e.code === "KeyR") toggleGear();
  if (e.code === "KeyG") toggleHaz();
  if (e.code === "KeyQ" || e.code === "KeyZ") toggleInd(-1);
  if (e.code === "KeyE" || e.code === "KeyX") toggleInd(1);
  if (e.code === "KeyB") toggleBelt();
  if (e.code === "KeyL") toggleLights();
  if (e.code === "KeyC") toggleCam();
  if (e.code === "KeyK" && state === "play") respawn();
  if (e.code === "Escape" || e.code === "KeyP") togglePause();
  if (e.code === "Backquote") TEST.toggle();
});
addEventListener("keyup", (e) => { if (KEYS[e.code]) { const k = KEYS[e.code]; if (k === "gas" || k === "brake") KB[k] = 0; else IN[k] = 0; } });
addEventListener("blur", () => { for (const k in IN) IN[k] = 0; KB.gas = KB.brake = 0; if (typeof ptrs !== "undefined") ptrs.clear(); });
// Touch controls: one invisible layer catches every finger and picks the nearest control,
// with a generous margin, so fingers don't have to land exactly on a button and can slide between buttons.
const CTL = [
  { id: "#tWheel", k: "wheel" }, { id: "#hornBtn", k: "horn" }, { id: "#tLeft", k: "left" }, { id: "#tRight", k: "right" }, { id: "#tGas", k: "gas" }, { id: "#tBrake", k: "brake" },
  { id: "#gearBtn", tap: () => toggleGear() }, { id: "#bL", tap: () => toggleInd(-1) }, { id: "#bR", tap: () => toggleInd(1) },
  { id: "#hazBtn", tap: () => toggleHaz() }, { id: "#flashBtn", k: "flash" },
];
CTL.forEach((c) => (c.node = $(c.id)));
const layer = $("#touchLayer"), ptrs = new Map();
function hitCtl(x, y, holdOnly) {
  let best = null, bd = 1e9;
  for (const c of CTL) {
    if (holdOnly && (c.tap || c.k === "wheel" || c.k === "horn")) continue;
    const r = c.node.getBoundingClientRect(); if (!r.width || !r.height) continue;   // hidden controls have no size
    const d = Math.hypot(Math.max(r.left - x, 0, x - r.right), Math.max(r.top - y, 0, y - r.bottom));
    const pad = c.tap ? 6 : Math.max(34, Math.min(r.width, r.height) * 0.55);   // taps need a real touch; holds are forgiving
    const score = c.tap ? d - 1000 * (d === 0) : d;                                 // a direct hit on a tap button still wins
    if (d < pad && score < bd) { bd = score; best = c; }
  }
  return best;
}
// Progressive pedals: how hard you press = how high your finger is on the pedal
// (bottom edge = gentle 5 %, top part = full). Slide up/down to press harder/softer.
const PY = new Map();
function pedalAmt(c, y) {
  const r = c.node.getBoundingClientRect(); if (!r.height) return 1;
  const t = clamp((r.bottom - y - r.height * 0.06) / (r.height * 0.84), 0, 1);
  return 0.05 + 0.95 * t;   // bottom edge = 5 %, rises evenly, full in the top 10 %
}
function refreshHeld() {
  IN.gas = IN.brake = IN.left = IN.right = IN.horn = 0;
  for (const [id, c] of ptrs) { if (c.k === "wheel") continue; IN[c.k] = c.k === "gas" || c.k === "brake" ? Math.max(IN[c.k], pedalAmt(c, PY.get(id))) : 1; }
  for (const k of ["gas", "brake"]) { const n = k === "gas" ? $("#tGas") : $("#tBrake"); n.style.setProperty("--p", IN[k].toFixed(2)); }
  CTL.forEach((c) => { if (!c.tap && c.k !== "wheel") c.node.classList.toggle("on", !!IN[c.k]); });
}
const EDIT = { drag: null };
// Look around: swipe on any empty part of the screen to turn your head left/right; let go and the view returns.
const LOOK = { id: null, x0: 0, yaw: 0, target: 0 };
const lookStart = (e) => { LOOK.id = e.pointerId; LOOK.x0 = e.clientX; LOOK.base = LOOK.target; };
const lookMove = (e) => { if (LOOK.id !== e.pointerId) return false; LOOK.target = clamp(LOOK.base + ((e.clientX - LOOK.x0) / innerWidth) * 3.4, -1.75, 1.75); return true; };
const lookEnd = (e) => { if (LOOK.id !== e.pointerId) return false; LOOK.id = null; LOOK.target = 0; return true; };
layer.addEventListener("pointerdown", (e) => {
  e.preventDefault();
  if (state === "edit") { const c = hitCtl(e.clientX, e.clientY); if (c) { EDIT.drag = { c, id: e.pointerId }; try { layer.setPointerCapture(e.pointerId); } catch (x) {} } return; }
  const c = hitCtl(e.clientX, e.clientY);
  if (!c) { lookStart(e); try { layer.setPointerCapture(e.pointerId); } catch (x) {} return; }
  if (c.k === "wheel") { const r = c.node.getBoundingClientRect(); WHL.id = e.pointerId; WHL.cx = r.left + r.width / 2; WHL.cy = r.top + r.height / 2; WHL.r = r.width / 2; WHL.lx = e.clientX; WHL.la = Math.atan2(e.clientY - WHL.cy, e.clientX - WHL.cx); try { layer.setPointerCapture(e.pointerId); } catch (x) {} vibrate(6); return; }
  if (c.tap) { c.tap(); vibrate(10); c.node.classList.add("on"); setTimeout(() => c.node.classList.remove("on"), 150); return; }
  ptrs.set(e.pointerId, c); PY.set(e.pointerId, e.clientY); try { layer.setPointerCapture(e.pointerId); } catch (x) {}
  vibrate(8); refreshHeld();
});
layer.addEventListener("pointermove", (e) => {
  if (state === "edit") { if (EDIT.drag && EDIT.drag.id === e.pointerId) placeCtl(EDIT.drag.c, e.clientX / innerWidth, e.clientY / innerHeight); return; }
  if (lookMove(e)) return;
  if (WHL.id === e.pointerId) {
    // turn the wheel: angle around its centre (or sideways drag near the centre), full lock = WHEEL_DEG()
    // turned step by step (each move adds its own small angle), so you can keep turning round for a sharp turn,
    // go past full lock, and the wheel answers at once when you turn back. Near the centre a sideways drag also works.
    const dx = e.clientX - WHL.cx, dy = e.clientY - WHL.cy, a = Math.atan2(dy, dx);
    const step = (Math.hypot(dx, dy) < WHL.r * 0.3 ? (e.clientX - WHL.lx) / (WHL.r * 0.6) : wrapA(a - WHL.la)) / WHEEL_LOCK_RAD();
    WHL.la = a; WHL.lx = e.clientX;
    WHL.v = clamp(WHL.v + step, -1, 1);
    return;
  }
  if (!ptrs.has(e.pointerId)) return;
  { const cur = ptrs.get(e.pointerId); if (cur.k === "horn" || cur.k === "flash") return; }   // horn / flash stay on until you lift the finger
  const c = hitCtl(e.clientX, e.clientY, true);
  PY.set(e.pointerId, e.clientY);
  if (c && c !== ptrs.get(e.pointerId)) { ptrs.set(e.pointerId, c); vibrate(5); refreshHeld(); }
  else if (c && (c.k === "gas" || c.k === "brake")) refreshHeld();
});
const lift = (e) => {
  if (EDIT.drag && EDIT.drag.id === e.pointerId) { const c = EDIT.drag.c; EDIT.drag = null; saveLayout(); return; }
  if (lookEnd(e)) return;
  if (WHL.id === e.pointerId) { WHL.id = null; return; }
  PY.delete(e.pointerId);
  if (ptrs.delete(e.pointerId)) refreshHeld();
};
// mouse on PC: drag on the road to look around
canvas.addEventListener("pointerdown", (e) => { if (e.pointerType === "mouse" && state === "play") { lookStart(e); try { canvas.setPointerCapture(e.pointerId); } catch (x) {} } });
canvas.addEventListener("pointermove", (e) => lookMove(e));
canvas.addEventListener("pointerup", (e) => lookEnd(e)); canvas.addEventListener("pointercancel", (e) => lookEnd(e));
layer.addEventListener("pointerup", lift); layer.addEventListener("pointercancel", lift); layer.addEventListener("lostpointercapture", lift);
layer.addEventListener("contextmenu", (e) => e.preventDefault());

// ---- control layout: position, size, transparency (saved on this device)
function placeCtl(c, fx, fy) {
  c.node.classList.add("free");
  c.node.style.left = (clamp(fx, 0.03, 0.97) * 100).toFixed(2) + "vw";
  c.node.style.top = (clamp(fy, 0.05, 0.97) * 100).toFixed(2) + "vh";
}
function freeAll() {   // only visible controls: hidden ones (e.g. ◀ ▶ in wheel mode) keep their default place
  const pos = CTL.map((c) => { const r = c.node.getBoundingClientRect(); return r.width ? [(r.left + r.width / 2) / innerWidth, (r.top + r.height / 2) / innerHeight] : null; });
  CTL.forEach((c, i) => pos[i] && placeCtl(c, pos[i][0], pos[i][1]));
}
function saveLayout() {
  SET.layout = {};
  CTL.forEach((c) => { if (c.node.classList.contains("free")) SET.layout[c.id] = [parseFloat(c.node.style.left) / 100, parseFloat(c.node.style.top) / 100]; });
  saveSet();
}
function applyCtlMode() { document.body.classList.toggle("wheelmode", (SET.ctl || "wheel") === "wheel"); }
function applyLayout() {
  applyCtlMode();
  document.documentElement.style.setProperty("--tbs", SET.btnSize ?? 1);
  document.documentElement.style.setProperty("--tbo", SET.btnAlpha ?? 0.9);
  CTL.forEach((c) => { const p = SET.layout && SET.layout[c.id]; if (p) placeCtl(c, p[0], p[1]); else { c.node.classList.remove("free"); c.node.style.left = c.node.style.top = ""; } });
  $("#szR").value = SET.btnSize ?? 1; $("#opR").value = SET.btnAlpha ?? 0.9;
}
$("#editCtl").onclick = () => { state = "edit"; document.body.dataset.state = "edit"; for (const k in IN) IN[k] = 0; ptrs.clear(); refreshHeld(); freeAll(); };
$("#editDone").onclick = () => { saveLayout(); state = "pause"; document.body.dataset.state = "pause"; };
$("#editReset").onclick = () => { SET.layout = {}; SET.btnSize = 1; SET.btnAlpha = 0.9; saveSet(); applyLayout(); requestAnimationFrame(freeAll); };
$("#szR").oninput = (e) => { SET.btnSize = +e.target.value; document.documentElement.style.setProperty("--tbs", SET.btnSize); saveSet(); };
$("#opR").oninput = (e) => { SET.btnAlpha = +e.target.value; document.documentElement.style.setProperty("--tbo", SET.btnAlpha); saveSet(); };
applyLayout();
const tap = (id, fn) => $(id).addEventListener("pointerdown", (e) => { e.preventDefault(); e.stopPropagation(); fn(); vibrate(8); });
tap("#beltBtn", () => toggleBelt()); tap("#lightBtn", () => toggleLights()); tap("#camBtn", () => toggleCam()); tap("#pauseBtn", () => togglePause());
function toggleGear() {
  if (Math.abs(P.v) > 0.6) { HUD.banner("Stop first, then change gear", 1.6); return; }
  P.gear = -P.gear;
}
function toggleInd(d) { P.ind = P.ind === d ? 0 : d; P.indT = 0; }
function toggleBelt() { P.belt = !P.belt; HUD.banner(P.belt ? "Seat belt on ✓" : "Seat belt off", 1.4); }
const CAMS = ["chase", "driver", "bonnet"];
function toggleCam() { SET.cam = CAMS[(CAMS.indexOf(SET.cam) + 1) % CAMS.length]; saveSet(); applyCam(); }

