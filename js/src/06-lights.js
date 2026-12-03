// =====================================================================
// LIGHTS (traffic signals)
// =====================================================================
// free drive: every light junction runs a fixed cycle; north-south and east-west roads take turns
// 34 s cycle: green 12, amber 3, then 2 s all-red before the other road gets green
function cyclePhase(n, e) { const ns = Math.abs(Math.sin(edgeEnd(e, n).hIn)) < 0.7; return (RUN.t + n.nid * 7 + (ns ? 0 : 17)) % 34; }
function cycleSt(n, e) { const t = cyclePhase(n, e); return t < 12 ? "green" : t < 15 ? "amber" : "red"; }
// seconds since the light turned amber (for judging whether you could have stopped)
function amberAge(n, e) { return n.cycle ? cyclePhase(n, e) - 12 : n.light && n.light.st === "amber" ? n.light.t : 0; }
function updateLights(dt) {
  WORLD.lights.forEach((L) => {
    const J = L.J;
    if (J.cycle) { const on = { green: 2, amber: 1, red: 0 }[cycleSt(J, L.e)]; [L.lamps, L.lamps2].forEach((arr) => arr && arr.forEach((m, i) => m.color.setHex(i === on ? m.userData.on : 0x333333))); return; }
    if (!J.light) J.light = { st: "green", t: 0, armed: false };
    const S = J.light;
    if (!S.armed && P.s > J.s0 - 110 && P.s < J.s0 - 20) { S.armed = true; S.t = 0; }
    if (S.armed) {
      S.t += dt;
      if (S.st === "green" && S.t > 1.5) { S.st = "amber"; S.t = 0; }
      else if (S.st === "amber" && S.t > 3) { S.st = "red"; S.t = 0; }
      else if (S.st === "red" && S.t > 10) { S.st = "green"; S.t = 0; S.armed = "done"; }
    }
    const on = { green: 2, amber: 1, red: 0 }[S.st];
    [L.lamps, L.lamps2].forEach((arr) => arr && arr.forEach((m, i) => m.color.setHex(i === on ? m.userData.on : 0x333333)));
  });
}

