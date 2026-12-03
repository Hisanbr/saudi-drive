let CAMA = null, CAMB = null;
// =====================================================================
// CAMERA
// =====================================================================
const camPos = new THREE.Vector3(), camLook = new THREE.Vector3();
// the view angle is set across the screen (horizontal), so wide phones don't get a fish-eye that makes roads look narrow
const vFov = (h) => clamp((2 * Math.atan(Math.tan((h * D2R) / 2) / (innerWidth / innerHeight))) / D2R, 40, 80);
function applyCam() {
  const drv = SET.cam === "driver", bon = SET.cam === "bonnet";
  if (!PM) return;
  PM.userData.cab.visible = !(drv || bon); PM.userData.roof.visible = !(drv || bon); DASH.visible = drv;
  FEEL.hfov = drv ? 92 : bon ? 86 : 78; FEEL.fov0 = vFov(FEEL.hfov); camera.fov = FEEL.fov0; camera.near = drv || bon ? 0.05 : 0.3; camera.updateProjectionMatrix();
  $("#camBtn").textContent = drv ? "👁 Driver" : bon ? "🎮 Cockpit" : "🚗 Chase";
  document.body.classList.toggle("cockpit", bon);
  if (bon && MYCAR.cv && !$("#cockpit").contains(MYCAR.cv)) $("#cockpit").appendChild(MYCAR.cv);   // v0.37: the live gauges sit in a dashboard strip at the bottom
  camPos.set(0, 0, 0);
}
// v0.39 garage preview: the camera circles your car slowly (the list covers the left half, so the car sits right of centre)
function garageCam(dt) {
  GAR.t = (GAR.t || 0) + dt * 0.35;
  const a = P.a + 2.2 + GAR.t, R = CAR.len * 1.35 + 2.2, cx = P.x, cy = P.y, off = CAR.len * 0.32;
  camera.position.copy(V3(cx + Math.sin(a) * R, cy + Math.cos(a) * R, 1.6 + CAR.seat * 0.35));
  camera.lookAt(V3(cx + Math.cos(a) * off, cy - Math.sin(a) * off, 0.7));   // look a little left of the car -> the car sits right
}
function updateCamera(dt) {
  place(PM, P.x, P.y, P.a);
  if (SKY) SKY.position.set(P.x, 0, -P.y);
  sun.position.set(P.x + SUNOFF[0], SUNOFF[1], -P.y + SUNOFF[2]); sun.target.position.set(P.x, 0, -P.y);   // shadows follow you
  const blinkOn = Math.floor(performance.now() / 380) % 2 === 0;
  INDL.forEach((m) => { const lit = ((P.ind && m.userData.side === P.ind) || P.haz) && blinkOn; m.material.color.setHex(lit ? 0xffa000 : 0x5a3a10); if (PM.userData.hero) m.userData.lit = lit; });
  if ((P.ind || P.haz) && state === "play" && blinkOn !== AIDS.blink) tick(blinkOn);
  AIDS.blink = blinkOn;
  if (AIDS.lightKey !== (P.lights || IN.flash > 0 ? 1 : 0) + (P.beam === 2 || IN.flash > 0 ? 2 : 0)) applyLights();
  BL[0].color.setHex(P.braking ? 0xff2020 : 0x7a0f14); REV.color.setHex(P.gear < 0 ? 0xffffff : 0x555555); REV.visible = P.gear < 0;
  if (WHEEL) WHEEL.rotation.z = -P.steer * 1.6;
  if (PM.userData.wheels) { const U = PM.userData; U.spin = ((U.spin || 0) + (P.v * dt) / U.wr) % (Math.PI * 2); for (const w of U.wheels) { w.o.rotation.x = U.spin * w.sg; if (w.front) w.o.rotation.y = w.y0 + P.steer * 0.45; } }
  // v0.40 quick-look buttons: hold = head turned ~80° left / right (look both ways at a STOP), release = back
  { const q = (IN.lookR ? 1 : 0) - (IN.lookL ? 1 : 0); if (q) { LOOK.target = 1.4 * q; LOOK.q = true; if (state === "play") LOOK[q < 0 ? "lastL" : "lastR"] = RUN.t; } else if (LOOK.q) { LOOK.q = false; if (LOOK.id === null) LOOK.target = 0; } }
  LOOK.yaw += (LOOK.target - LOOK.yaw) * (1 - Math.exp(-(LOOK.id === null ? 5 : 14) * dt));
  const f = F(P.a), fl = F(P.a + LOOK.yaw); if (SET.cam !== "chase") CAMA = null; if (SET.cam !== "bonnet") CAMB = null;
  let sh = 0;
  if (shake > 0) { shake -= dt; sh = shake * 0.4; }
  if (bump > 0) bump -= dt;
  const bob = bump > 0 ? Math.sin(bump * 30) * 0.07 * bumpAmp : 0;
  // feel: the body leans out of turns and dips its nose under braking; the camera sways a little and widens with speed
  PM.rotation.z = clamp(FEEL.lat * 0.009 * CAR.roll, -0.09, 0.09); PM.rotation.x = clamp(FEEL.lon * 0.006 * CAR.roll, -0.06, 0.05);
  FEEL.fov0 = vFov(FEEL.hfov || 78); const fovW = FEEL.fov0 + clamp(Math.abs(P.v) * 0.26, 0, 11);   // v0.37: the view widens more with speed (sense of speed)
  if (Math.abs(camera.fov - fovW) > 0.05) { camera.fov += (fovW - camera.fov) * (1 - Math.exp(-3 * dt)); camera.updateProjectionMatrix(); }
  if (SET.cam === "bonnet") {
    const r = RT(P.a);
    // v0.38: calmer cockpit — the view follows a lightly smoothed heading and only a little of the body's lean/dip,
    // so small steering corrections don't shake the picture
    CAMB = CAMB === null ? P.a : CAMB + wrapA(P.a - CAMB) * (1 - Math.exp(-16 * dt));
    const f = F(P.a), fl = F(CAMB + LOOK.yaw), h = CAR.seat + 0.06 + bob + clamp(FEEL.lon * 0.0025, -0.03, 0.03);
    const cx = P.x + f[0] * 0.25 - r[0] * 0.12, cy = P.y + f[1] * 0.25 - r[1] * 0.12;
    camera.position.copy(V3(cx, cy, h));
    camera.lookAt(V3(cx + fl[0] * 20, cy + fl[1] * 20, 0.35 + (h - CAR.seat - 0.06)));
  } else if (SET.cam === "driver") {
    // the eye sits in the car (moves with its lean), looks over the bonnet; swipe turns the head
    PM.updateMatrixWorld(true);
    camera.position.copy(PM.localToWorld(SEAT.clone())); camera.position.y += bob;
    camera.lookAt(PM.localToWorld(new THREE.Vector3(SEAT.x + Math.sin(LOOK.yaw) * 20, 0.85, SEAT.z - Math.cos(LOOK.yaw) * 20)));
  } else {
    const back = P.gear < 0 ? -1 : 1;
    // v0.35: the chase camera follows a smoothed heading (small steering wobbles no longer swing the view)
    CAMA = CAMA === null ? P.a : CAMA + wrapA(P.a - CAMA) * (1 - Math.exp(-7 * dt));
    const fs = F(CAMA + LOOK.yaw), fb = fs;
    const want = V3(P.x - fb[0] * (4.9 + CAR.len * 0.42) * back, P.y - fb[1] * (4.9 + CAR.len * 0.42) * back, 2.55 + CAR.seat * 0.38);   // v0.37: a little lower and closer = more sense of speed
    if (camPos.lengthSq() === 0) camPos.copy(want);
    camPos.lerp(want, 1 - Math.exp(-11 * dt));
    camera.position.copy(camPos);
    camLook.copy(V3(P.x + fb[0] * 7 * back, P.y + fb[1] * 7 * back, 0.2 + bob));   // look a bit ahead: the car sits low in the middle, the road ahead is open
    camera.lookAt(camLook);
  }
  if (sh) { camera.position.x += (Math.random() - 0.5) * sh; camera.position.y += (Math.random() - 0.5) * sh; }
  { const rv = Math.min(1, Math.abs(P.v) / 35) * (SET.cam === "chase" ? 0.006 : 0.004), tt = performance.now() / 1000; camera.position.y += Math.sin(tt * 37) * rv + Math.sin(tt * 23.7) * rv * 0.6; }   // road vibration grows with speed
  camera.rotateZ(clamp(FEEL.lat * (SET.cam === "chase" ? 0.004 : 0.0025), -0.04, 0.04));
  engineAudio(dt);
}

