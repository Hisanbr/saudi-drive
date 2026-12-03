// =====================================================================
// PHYSICS
// =====================================================================
let shake = 0, bump = 0, bumpAmp = 1; const STB = { t: 0, d: 0 };
// how fast the car turns at a given speed (m/s): strong at low speed, calmer on the highway
// tightest turn: radius ~4.6 m for the sedan (nimble cars less, big SUV / pickup more) — a little tighter than real, for playability
const KMAX = (CAR.steer || 1) / 4.6;
// where the car will go with the wheel as it is now: curvature (1/m), same maths as the physics, also when standing still
const previewK = () => { const av = Math.max(Math.abs(P.v), 1.5); return clamp((P.steer * STEER_GAIN(av) * CAR.steer) / av, -KMAX, KMAX); };
// v0.38 gas pedal: the bottom 20 % creeps (0–8 % power: walking pace up to ~7 km/h, for parking and traffic), then power builds evenly to full.
const GAS_CURVE = (x) => (x <= 0 ? 0 : x < 0.2 ? x * 0.4 : 0.08 + 0.92 * Math.pow((x - 0.2) / 0.8, 1.1));
const STEER_GAIN = (av) => 2.3 * clamp(av / 1.5, 0, 1) / (1 + av * 0.065);
function physics(dt) {
  // v0.38: let go and the wheel unwinds like a real car's — slowly when parking, quicker at speed (setting: Wheel return)
  if (SET.ctl === "tilt") WHL.v = TILT.v;
  else if (WHL.id === null && WHL.v !== 0) { const k = (1.6 + Math.abs(P.v) * 0.2) * (+SET.ret || 1); WHL.v *= Math.exp(-k * dt); if (Math.abs(WHL.v) < 0.004) WHL.v = 0; }
  const digital = (IN.right - IN.left) * SET.steer;
  const ramp = (on, v) => (on ? Math.min(1, Math.max(0.05, v + 1.2 * dt)) : 0);
  KB.g = ramp(KB.gas, KB.g); KB.b = ramp(KB.brake, KB.b);
  // wheel (v0.33): straight 1:1 like a real car — no dead spot; fine control comes from the long 540° turn to full lock
  const shape = (x) => x;
  // buttons: steer builds up the longer you hold (a tap = a small correction), faster when slow (parking)
  STB.t = digital ? (Math.sign(digital) === STB.d ? STB.t + dt : 0) : 0; STB.d = Math.sign(digital);
  const dGain = digital ? Math.min(1, 0.35 + STB.t * (Math.abs(P.v) < 6 ? 3.2 : 1.6)) : 0;
  const ctl = AUTO ? autopilot(dt) : { gas: GAS_CURVE(Math.max(IN.gas, KB.g)),
    brake: Math.max(IN.brake, KB.b), steer: digital ? digital * dGain : shape(WHL.v) * SET.steer };
  const target = clamp(ctl.steer, -1, 1);
  // v0.38: the car follows the wheel smoothly — eased and rate-limited (no jitter from a shaky thumb), slower at speed.
  // The wheel picture itself follows your thumb with no delay.
  { const want = (target - P.steer) * (1 - Math.exp(-9 * dt)), mx = (3.4 / (1 + Math.abs(P.v) * 0.035)) * dt; P.steer += clamp(want, -mx, mx); }
  let v = P.v;
  const br = clamp(+ctl.brake || 0, 0, 1), g = br > 0.08 && !AUTO ? 0 : clamp(+ctl.gas || 0, 0, 1);   // v0.38: brake beats gas (like a real car's brake override)
  const Vt = CAR.top / 3.6, av0 = Math.abs(v);
  const sand = FREE ? !NP.node && NP.dist > (NP.p ? NP.p.hw + 5 : 99) && !practiceIn(P.x, P.y) : P.loc && P.loc.dist > 14;
  const resist = 0.16 + 0.00034 * av0 * av0 + (sand ? 2.2 + 0.006 * av0 * av0 : 0);
  let yawRate = null;
  if (JPH.on) { const r = joltStep(dt, g, br, resist, Vt); v = r.v; yawRate = r.yaw; }   // Jolt car physics (js/src/11b-physics-jolt.js)
  else {
  // car physics: engine pull fades with speed, air drag grows with speed², rolling resistance and engine braking;
  // sand off the road holds the car back hard. Top speed comes out of these forces (no hidden limiter).
  if (br) { const b = (CAR.brake * br + resist) * dt; v = Math.abs(v) <= b ? 0 : v - Math.sign(v) * b; }
  else if (g) {
    if (P.gear > 0) {
      if (v < 0) v = Math.min(0, v + 7 * g * dt);
      else { const pull = CAR.accel * g * Math.max(0, 1 - Math.pow(v / (Vt * 1.12), 2.2)); v += (pull - resist - (1 - g) * 0.5 * Math.min(1, v / 10)) * dt; v = Math.max(0, v); }
    } else { if (v > 0) v = Math.max(0, v - 7 * g * dt); else v = Math.max(-5, v - 2.2 * g * dt); }
  } else {
    const drag = (resist + 0.75) * dt; v = Math.abs(v) <= drag ? 0 : v - Math.sign(v) * drag;   // coasting: engine braking + rolling + air
  }
  }
  // feel: smoothed sideways and forward acceleration (for lean, camera sway, tyre squeal, vibration)
  const lonA = (v - P.v) / dt;
  FEEL.lon += (lonA - FEEL.lon) * (1 - Math.exp(-6 * dt));
  if (lonA < -11 && Math.abs(v) > 6 && FEEL.vibT <= 0) { vibrate(35); FEEL.vibT = 1.2; }
  FEEL.vibT -= dt; FEEL.gas = g;   // v0.38: after brake override
  P.v = v; P.braking = !!ctl.brake;
  const av = Math.abs(v);
  if (yawRate === null) {
    yawRate = P.steer * STEER_GAIN(av) * CAR.steer * Math.sign(v || 1);
    yawRate = clamp(yawRate, -av * KMAX, av * KMAX);   // a real turning circle (no spinning on the spot at walking pace)
    if (av > 3) yawRate = clamp(yawRate, -8.5 / av, 8.5 / av);   // tyres can only hold ~0.85 g sideways
    P.a = wrapA(P.a + yawRate * dt);
    const f = F(P.a); P.x += f[0] * v * dt; P.y += f[1] * v * dt;
  }
  FEEL.lat += (v * yawRate - FEEL.lat) * (1 - Math.exp(-8 * dt));
  if (P.push) { P.x += P.push[0] * dt; P.y += P.push[1] * dt; const k = Math.exp(-3.5 * dt); P.push[0] *= k; P.push[1] *= k; if (Math.hypot(P.push[0], P.push[1]) < 0.05) P.push = null; }   // v0.35 crash slide
  if (P.spin) { P.a = wrapA(P.a + P.spin * dt); P.spin *= Math.exp(-2.2 * dt); if (Math.abs(P.spin) < 0.02) P.spin = 0; }                                                      // v0.35 crash spin
  P.loc = locate(P.x, P.y, P.idx); P.idx = P.loc.i;
  const prevS = P.s; P.s = P.loc.s; P.d = P.loc.d;
  P.dot = Math.cos(P.a - R[P.loc.i].ta);
  return prevS;
}


