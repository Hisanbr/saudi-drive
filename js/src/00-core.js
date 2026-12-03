/* =====================================================================
   SAUDI DRIVE — engine.  Data lives in level.js (map), rules.js (fines), signs.js (signs).
   Sections: utils · settings · route builder · world · agents · player · rules · HUD · input ·
             camera · loop & auto-quality · test mode & autopilot
   ===================================================================== */
import * as THREE from "three";
import { GLTFLoader } from "./GLTFLoader.js";

const LV = window.LEVEL, FINES = window.FINES, MIST = window.MISTAKES, SIGNS = window.SIGNS, SNAMES = window.SIGN_NAMES;
const $ = (s) => document.querySelector(s);
import { D2R, F, RT, clamp, wrapA, TYPES, RING, ZB, URBAN, MEDIAN, LANE, lanesOfPt, edgeOf, cornerR, levelToNet, mapToNet, freeRoute, buildRouteLine, findRoute, buildNetRoute, indexNet, nodeAt, nearestEdge, edgeEnd, junctionPath, ringPath } from "./net.js";
const V3 = (x, y, h = 0) => new THREE.Vector3(x, h, -y);
const fmt = (n) => n.toLocaleString("en-US");

// ---------------- settings (remembered on this device) ----------------
const SET = Object.assign({ ctl: "wheel", cam: "chase", vib: true, cards: true, quality: "auto", steer: 1 }, (() => {
  try { return JSON.parse(localStorage.getItem("sdz.settings") || "{}"); } catch (e) { return {}; }
})());
const saveSet = () => { try { localStorage.setItem("sdz.settings", JSON.stringify(SET)); } catch (e) {} };
const TOUCH = matchMedia("(pointer: coarse)").matches || "ontouchstart" in window;

// =====================================================================
// NETWORK + MISSION ROUTE  (built in net.js)
// =====================================================================
// Game mode: "mission" (level.js route, checkpoints) or "free" (Jeddah district, drive anywhere, fines but no checkpoints).
// Chosen in the menu; the page reloads into the other mode. #free in the address also opens free drive.
// MODE: "mission" = Training route (level.js), "free" = Jeddah free drive, "jm:N" = Jeddah mission N (map-jeddah.js).
// Chosen in the menu; changing it reloads the page (#<mode>-go starts straight away). #free / #jm:0 in the address work too.
const MODE = (() => {
  const h = decodeURIComponent(location.hash); const m = h.match(/(free|jm:\d+|mission|taxi|delivery|practice)/); if (m) return m[1]; if (/go/.test(h)) return "mission";
  try { return localStorage.getItem("sdz.mode") || "mission"; } catch (e) { return "mission"; }
})();
const PRACTICE = MODE === "practice" && !!window.JEDDAH;   // v0.38 practice ground (16c-practice.js)
const PRACT_LOT = [2030, 2530, -1330, -1030];   // x0, x1, y0, y1 of the practice lot (south of Makkah Road)
const FREE = (MODE === "free" || PRACTICE || MODE === "taxi" || MODE === "delivery" || MODE.startsWith("jm:")) && !!window.JEDDAH;   // Jeddah world: no checkpoints
const JOBK = FREE && (MODE === "taxi" || MODE === "delivery") ? MODE : null;   // taxi shift / delivery run: chained random jobs
const JM = FREE && MODE.startsWith("jm:") ? (window.JEDDAH.missions || [])[+MODE.slice(3)] || null
  : JOBK === "taxi" ? { name: "Taxi shift", brief: "Pick up 3 passengers and drive them smoothly: no hard braking, no sharp turns.", job: true }
  : JOBK === "delivery" ? { name: "Delivery run", brief: "4 fragile parcels across Jeddah, then back to the depot. Smooth and legal.", job: true } : null;
const NET = FREE ? mapToNet(window.JEDDAH) : levelToNet(LV);   // the map as a road network (see net.js)
// a place on a hand-made map: {from: node id, to: node id, at: metres from 'from'} -> {e, dir, s}
const spot = (d) => {
  for (const e of NET.edges) {
    if (e.n0.def.id === d.from && e.n1.def.id === d.to) return { e, dir: 1, s: clamp(d.at, 2, e.len - 2) };
    if (e.n1.def.id === d.from && e.n0.def.id === d.to) return { e, dir: -1, s: clamp(e.len - d.at, 2, e.len - 2) };
  }
  throw new Error("map-jeddah.js: no road from " + d.from + " to " + d.to);
};
// random place on a city street or avenue, 450-1500 m (straight line) from a point
let jobSeed = 12345; const jobRnd = () => ((jobSeed = (jobSeed * 16807) % 2147483647) / 2147483647);   // jobs: own random sequence (tests can repeat it)
const randomSpot = (x, y, min = 450, max = 1500) => {
  for (let t = 0; t < 400; t++) {
    const e = NET.edges[(jobRnd() * NET.edges.length) | 0]; if (!URBAN(e.pts[0].type) || e.len < 90 || (e.def && e.def.private)) continue;
    let dir = jobRnd() < 0.5 ? 1 : -1; if (e.oneway) dir = e.oneway;
    const s = 35 + jobRnd() * (e.len - 70), p = e.pts[Math.round(s / e.len * (e.pts.length - 1))], d = Math.hypot(p.x - x, p.y - y);
    if (d >= min && d <= max) return { e, dir, s };
  }
  return { e: NET.spawn ? NET.spawn.e : NET.edges[0], dir: 1, s: 20 };
};
let TARGET = JM && !JM.job ? spot(JM.to) : null;
if (FREE && !JM && !PRACTICE) try { NET.spawn = spot({ from: "n640_335", to: "n640_160", at: 60 }); } catch (e) {}   // v0.40: on the Diwan lawn, facing the Grand Mamu Gate
if (PRACTICE) NET.spawn = spot({ from: "n2000_-1000", to: "n2560_-1000", at: 60 });   // v0.38: the practice ground
if (JM && !JM.job) NET.spawn = spot(JM.from);
if (JM && JM.job) { NET.spawn = randomSpot(0, 0, 0, 700); TARGET = randomSpot(NET.spawn.e.pts[0].x, NET.spawn.e.pts[0].y); }
const RT_ = JM ? buildNetRoute(NET, findRoute(NET, NET.spawn, TARGET), NET.spawn, TARGET)   // Jeddah mission: GPS route
  : FREE ? freeRoute(NET) : buildRouteLine(NET, LV);                                          // free drive / Training route
indexNet(NET);
const { R } = RT_;
const zoneAt = (s, z) => RT_.zones.some((q) => q.z === z && s >= q.s0 && s <= q.s1);
const sampleAt = (s) => {
  let lo = 0, hi = R.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (R[m].s <= s) lo = m; else hi = m; }
  return R[lo];
};
const pointAt = (s, d = 0) => {
  const p = sampleAt(s), q = R[Math.min(R.length - 1, p.i + 1)];
  const t = q.s > p.s ? clamp((s - p.s) / (q.s - p.s), 0, 1) : 0;
  const x = p.x + (q.x - p.x) * t, y = p.y + (q.y - p.y) * t, r = RT(p.ta);
  return { x: x + r[0] * d, y: y + r[1] * d, a: p.ta, p };
};
function locate(px, py, hint) {
  let lo = 0, hi = R.length - 2, best = null;
  if (hint != null) { lo = Math.max(0, hint - 50); hi = Math.min(R.length - 2, hint + 50); }
  for (let i = lo; i <= hi; i++) {
    const A = R[i], B = R[i + 1], dx = B.x - A.x, dy = B.y - A.y, L2 = dx * dx + dy * dy || 1;
    const t = clamp(((px - A.x) * dx + (py - A.y) * dy) / L2, 0, 1);
    const qx = A.x + dx * t, qy = A.y + dy * t, dist = Math.hypot(px - qx, py - qy);
    if (!best || dist < best.dist) best = { i, t, dist, qx, qy };
  }
  if (hint != null && best.dist > 30) return locate(px, py, null);
  const A = R[best.i], B = R[best.i + 1], r = RT(A.ta);
  best.s = A.s + (B.s - A.s) * best.t;
  best.d = (px - best.qx) * r[0] + (py - best.qy) * r[1];
  best.p = best.t < 0.5 ? A : B;
  return best;
}

