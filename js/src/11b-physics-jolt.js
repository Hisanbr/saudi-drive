// =====================================================================
// JOLT CAR PHYSICS (Update 0): a real vehicle — suspension, tyre grip, weight transfer, gearbox, 4 driven wheels —
// from JoltPhysics.js (MIT, js/vendor/jolt/, bundled for offline play). Setting "Physics" (pause menu): Jolt / Classic.
// Rule: responsive beats realistic. Two small assists keep it feeling instant and keep the autopilot exact:
//  - yaw follows the steering curvature (same turning circle KMAX and speed-sensitive steering as Classic),
//  - most of the sideways slide is taken out (no drifting), rolling + air drag as in Classic.
// Everything else (pull-away, gear changes, braking distance, body pitch/roll) comes from Jolt.
// The world is flat for now: one big ground box. Kerbs, ramps and solid cars can become Jolt bodies later.
// Teleports (respawn, recover, place, crash stop) are noticed by comparing P with what Jolt wrote last step.
// =====================================================================
const JPH = { on: false, J: null, jolt: null, bi: null, body: null, id: null, ctl: null, con: null, L: 2.8, dmax: 0.5,
  last: null, vS: null, tv: null, tq: null, rv: null, restH: 0.5, pitch: 0, roll: 0, err: "" };
const JOLT_MASS = { sedan: 1450, hatch: 1100, suv: 2600, pickup: 2100 };
async function initJolt() {
  if ((SET.phys || "jolt") !== "jolt" || typeof WebAssembly !== "object") return;
  try {
    const J = (JPH.J = await (await import("./vendor/jolt/jolt-physics.wasm.js")).default());
    const s = new J.JoltSettings();
    const of = new J.ObjectLayerPairFilterTable(2); of.EnableCollision(0, 1); of.EnableCollision(1, 1);
    const bp = new J.BroadPhaseLayerInterfaceTable(2, 2);
    bp.MapObjectToBroadPhaseLayer(0, new J.BroadPhaseLayer(0)); bp.MapObjectToBroadPhaseLayer(1, new J.BroadPhaseLayer(1));
    s.mObjectLayerPairFilter = of; s.mBroadPhaseLayerInterface = bp;
    s.mObjectVsBroadPhaseLayerFilter = new J.ObjectVsBroadPhaseLayerFilterTable(bp, 2, of, 2);
    JPH.jolt = new J.JoltInterface(s); J.destroy(s);
    const ps = JPH.jolt.GetPhysicsSystem(), bi = (JPH.bi = ps.GetBodyInterface());
    // ground: a flat box 40 km wide, top at height 0, full grip (Jolt's default 0.2 would halve tyre grip)
    const gcs = new J.BodyCreationSettings(new J.BoxShape(new J.Vec3(20000, 1, 20000), 0.05, null), new J.RVec3(0, -1, 0), new J.Quat(0, 0, 0, 1), J.EMotionType_Static, 0);
    gcs.mFriction = 1; const g = bi.CreateBody(gcs); bi.AddBody(g.GetID(), J.EActivation_DontActivate);
    // the car, sized from the garage data (cars.js)
    const hw = CAR.width / 2, hl = CAR.len / 2, r = CAR.wr, fz = -CAR.wheels[0], rz = -CAR.wheels[1];
    const mass = CAR.mass || JOLT_MASS[SET.car] || 1450;
    JPH.L = CAR.wheels[1] - CAR.wheels[0]; JPH.dmax = Math.atan(JPH.L * KMAX) * 1.02; JPH.restH = r + 0.19;
    const cs = new J.OffsetCenterOfMassShapeSettings(new J.Vec3(0, -0.25, 0), new J.BoxShapeSettings(new J.Vec3(hw, 0.32, hl))).Create().Get();
    const bcs = new J.BodyCreationSettings(cs, new J.RVec3(0, JPH.restH, 0), J.Quat.prototype.sRotation(new J.Vec3(0, 1, 0), Math.PI), J.EMotionType_Dynamic, 1);
    bcs.mLinearDamping = 0; bcs.mOverrideMassProperties = J.EOverrideMassProperties_CalculateInertia; bcs.mMassPropertiesOverride.mMass = mass;
    JPH.body = bi.CreateBody(bcs); JPH.id = JPH.body.GetID(); bi.AddBody(JPH.id, J.EActivation_Activate);
    const vs = new J.VehicleConstraintSettings(); vs.mWheels.clear(); vs.mMaxPitchRollAngle = 0.6;
    const bt = mass * CAR.brake * r / 4 * 1.9;
    [[-hw + 0.12, fz], [hw - 0.12, fz], [-hw + 0.12, rz], [hw - 0.12, rz]].forEach(([x, z], i) => {
      const w = new J.WheelSettingsWV(); w.mPosition = new J.Vec3(x, 0, z); w.mWheelRadius = r; w.mWheelWidth = 0.22;
      w.mSuspensionMinLength = 0.12; w.mSuspensionMaxLength = 0.32; w.mSuspensionSpring.mFrequency = 1.6 / Math.sqrt(CAR.roll || 1); w.mSuspensionSpring.mDamping = 0.6;
      w.mMaxSteerAngle = i < 2 ? JPH.dmax : 0; w.mMaxBrakeTorque = bt; w.mMaxHandBrakeTorque = i < 2 ? 0 : bt; vs.mWheels.push_back(w);
    });
    const c = new J.WheeledVehicleControllerSettings();
    const diff = 3.42 * 0.34 / r;   // same road speed per engine rpm for every wheel size
    c.mEngine.mMaxTorque = mass * CAR.accel * r / (2.66 * diff) * 1.15; c.mEngine.mMaxRPM = 6500; c.mEngine.mInertia = 0.5 * mass / 1450; c.mEngine.mMinRPM = 900;
    c.mTransmission.mClutchStrength = 10; c.mTransmission.mSwitchTime = 0.15; c.mTransmission.mShiftUpRPM = 5000; c.mTransmission.mShiftDownRPM = 2000;
    c.mDifferentials.clear();
    [[0, 1], [2, 3]].forEach(([l, rr]) => { const d = new J.VehicleDifferentialSettings(); d.mLeftWheel = l; d.mRightWheel = rr; d.mEngineTorqueRatio = 0.5; d.mDifferentialRatio = diff; c.mDifferentials.push_back(d); });
    vs.mController = c;
    vs.mAntiRollBars.clear(); [[0, 1], [2, 3]].forEach(([l, rr]) => { const a = new J.VehicleAntiRollBar(); a.mLeftWheel = l; a.mRightWheel = rr; vs.mAntiRollBars.push_back(a); });
    JPH.con = new J.VehicleConstraint(JPH.body, vs); JPH.con.SetVehicleCollisionTester(new J.VehicleCollisionTesterCastCylinder(1, 0.05));
    ps.AddConstraint(JPH.con); ps.AddStepListener(new J.VehicleConstraintStepListener(JPH.con));
    JPH.ctl = J.castObject(JPH.con.GetController(), J.WheeledVehicleController);
    JPH.tv = new J.Vec3(0, 0, 0); JPH.rv = new J.RVec3(0, 0, 0); JPH.up = new J.Vec3(0, 1, 0);
    JPH.on = true;
  } catch (e) { JPH.on = false; JPH.err = String(e && e.message || e); console.warn("Jolt physics not available, using Classic:", e); }
}
// read the Jolt car in game terms: x, y, heading a (0 = north, + clockwise), forward speed v, side speed lat, yaw rate w
function joltRead() {
  const b = JPH.body, p = b.GetPosition(), q = b.GetRotation(), f = q.RotateAxisZ(), lv = b.GetLinearVelocity(), av = b.GetAngularVelocity();
  const a = Math.atan2(f.GetX(), -f.GetZ()), fx = Math.sin(a), fy = Math.cos(a), vx = lv.GetX(), vy = -lv.GetZ();
  const u = q.RotateAxisY(), rgt = q.RotateAxisX();
  return { x: p.GetX(), y: -p.GetZ(), h: p.GetY(), a, v: vx * fx + vy * fy, lat: vx * fy - vy * fx, w: -av.GetY(), vh: lv.GetY(),
    pitch: f.GetY(), roll: rgt.GetY(), up: u.GetY() };
}
// put the Jolt car where the game says it is (start, respawn, recover, place, crash)
function joltTeleport() {
  const J = JPH.J, bi = JPH.bi, f = F(P.a);
  JPH.rv.Set(P.x, JPH.restH, -P.y);
  bi.SetPositionAndRotation(JPH.id, JPH.rv, J.Quat.prototype.sRotation(JPH.up, Math.PI - P.a), J.EActivation_Activate);
  JPH.tv.Set(f[0] * P.v, 0, -f[1] * P.v); bi.SetLinearVelocity(JPH.id, JPH.tv);
  JPH.tv.Set(0, 0, 0); bi.SetAngularVelocity(JPH.id, JPH.tv); JPH.aRef = P.a;
  for (let i = 0; i < 4; i++) JPH.con.GetWheel(i).SetAngularVelocity(P.v / CAR.wr);
}
// one physics step with Jolt; returns forward speed and yaw rate; writes P.x, P.y, P.a
function joltStep(dt, g, br, resist, Vt) {
  const l = JPH.last;
  if (!l || Math.abs(l.x - P.x) > 1e-6 || Math.abs(l.y - P.y) > 1e-6 || Math.abs(l.a - P.a) > 1e-6 || Math.abs(l.v - P.v) > 1e-6) joltTeleport();
  const s0 = joltRead(), v0 = s0.v, av0 = Math.abs(v0);
  if (JPH.vS === null || JPH.vS === undefined) JPH.vS = v0;
  // pedals -> Jolt driver input. Gear D/R is the player's choice: gas against the motion brakes first (as in Classic).
  let fwd = 0, brake = br;
  if (g) {
    if (P.gear > 0) { if (v0 < -0.4) brake = Math.max(brake, g); else fwd = g * Math.max(0, 1 - Math.pow(Math.max(v0, 0) / (Vt * 1.12), 2.2)); }
    else { if (v0 > 0.4) brake = Math.max(brake, g); else fwd = v0 > -5 ? -g : 0; }
  }
  if (!g && !br && av0 < 0.25) brake = 1;   // standing still: hold the car (no creeping)
  const k = previewK();   // the curvature the steering asks for (same as Classic and the wheel-path lines)
  JPH.ctl.SetDriverInput(fwd, clamp(Math.atan(JPH.L * k) / JPH.dmax, -1, 1), brake, 0);
  JPH.bi.ActivateBody(JPH.id);
  JPH.jolt.Step(dt, 1);
  // assists (responsive beats realistic) + rolling / air drag (+ engine braking when coasting)
  const s = joltRead(), as = Math.abs(s.v);
  let wt = s.v * k; if (as > 3) wt = clamp(wt, -8.5 / as, 8.5 / as);
  // v0.37: hold the steering's yaw firmly (Jolt's tyres made the car pull slowly to one side at speed with the wheel straight)
  const w = s.w + (wt - s.w) * (1 - Math.exp(-12 * dt));
  const lat = s.lat * Math.exp(-(as < 6 ? 10 : 5) * dt);
  const dr = (resist + (!g && !br ? 0.45 : 0)) * dt; let v = as <= dr ? 0 : s.v - Math.sign(s.v) * dr;
  // under gas / brake the speed is pulled towards the garage numbers (Classic pull curve, CAR.brake), so every car keeps its
  // character (0–100 km/h, top speed) whatever Jolt's gearbox does; gear changes still show as small dips.
  // a shadow speed runs the Classic model; Jolt's speed is pulled towards it (gaps from gear changes still show)
  if (fwd > 0) { const sv = JPH.vS; JPH.vS = sv + (CAR.accel * fwd - (resist - 0.00034 * (av0 * av0 - sv * sv)) - (P.gPed ? HOLD_LOSS(sv, g) : 0)) * dt; }   // v0.40 hold point   // v0.39: no part-throttle drag (a light foot pulls away like a real car)
  else if (brake && as > 0.3) { const b = (CAR.brake * brake + resist) * dt; JPH.vS = Math.abs(JPH.vS) <= b ? 0 : JPH.vS - Math.sign(JPH.vS) * b; }
  else JPH.vS = null;
  if (JPH.vS !== null) { JPH.vS = clamp(JPH.vS, s.v - 2, s.v + 2); v = s.v + (JPH.vS - s.v) * (1 - Math.exp(-10 * dt)); }
  if (brake && as < 0.25) v = 0;
  const fx = Math.sin(s.a), fy = Math.cos(s.a);
  JPH.tv.Set(fx * v + fy * lat, s.vh, -(fy * v - fx * lat)); JPH.bi.SetLinearVelocity(JPH.id, JPH.tv);
  const avv = JPH.body.GetAngularVelocity(); JPH.tv.Set(avv.GetX(), -w, avv.GetZ()); JPH.bi.SetAngularVelocity(JPH.id, JPH.tv);
  if (v !== s.v) for (let i = 0; i < 4; i++) { const wh = JPH.con.GetWheel(i); wh.SetAngularVelocity(wh.GetAngularVelocity() + (v - s.v) / CAR.wr); }   // wheels keep rolling with the corrected speed
  // v0.37: the heading follows the steering exactly (yaw from the steering model, like the wheel-path lines); Jolt keeps
  // pitch, roll, suspension and grip. Without this the tyres made the car creep sideways off a straight line at speed.
  JPH.aRef = wrapA((JPH.aRef ?? s.a) + wt * dt);
  const dA = wrapA(JPH.aRef - s.a);
  if (Math.abs(dA) > 1e-6) { const q = JPH.body.GetRotation(), J = JPH.J, qn = J.Quat.prototype.sRotation(JPH.up, -dA).MulQuat(q).Normalized(); JPH.bi.SetRotation(JPH.id, qn, J.EActivation_Activate); }
  P.x = s.x; P.y = s.y; P.a = JPH.aRef; JPH.pitch = s.pitch; JPH.roll = s.roll;
  JPH.last = { x: P.x, y: P.y, a: P.a, v };
  return { v, yaw: w };
}
function joltInfo() { if (!JPH.on) return { on: false, err: JPH.err }; const s = joltRead(); return { on: true, gear: JPH.ctl.GetTransmission().GetCurrentGear(), rpm: Math.round(JPH.ctl.GetEngine().GetCurrentRPM()), h: +s.h.toFixed(3), pitch: +s.pitch.toFixed(3), roll: +s.roll.toFixed(3) }; }

