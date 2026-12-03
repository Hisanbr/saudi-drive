// ---- feel state + engine sound ----
const FEEL = { lat: 0, lon: 0, gas: 0, vibT: 0, fov0: 62 };
let ENG = null;
// recorded sounds (CC0, Kenney "Starter Kit Racing"): engine loop, tyre skid, impact — see docs/CREDITS.md
const SND = {};
function loadSounds() {
  if (SND.loading || !AC) return; SND.loading = true;
  for (const [k, f] of [["skid", "skid.mp3"], ["impact", "impact.mp3"], ["englo", "eng-low-v1.ogg"], ["enghi", "eng-high-v1.ogg"], ["mamu1", "mamu-1.ogg"], ["mamu2", "mamu-2.ogg"], ["mamu3", "mamu-3.ogg"], ["mamu4", "mamu-4.ogg"]]) fetch("audio/" + f).then((r) => r.arrayBuffer()).then((b) => AC.decodeAudioData(b)).then((buf) => (SND[k] = buf)).catch(() => {});
}
function playOnce(k, vol = 0.5, rate = 1) { if (!SND[k] || SET.snd === false) return; try { const s = AC.createBufferSource(), g = AC.createGain(); s.buffer = SND[k]; s.playbackRate.value = rate; g.gain.value = vol; s.connect(g); g.connect(AC.destination); s.start(); } catch (e) {} }
// ---- SOUND v2 (v0.34): real V8 recordings (muted.io "Performance Cars", CC0) — an idle loop and a high-rev loop,
// crossfaded and pitched by rpm; louder and brighter on the gas, muffled on the overrun; gear changes (cut + drop),
// rev limiter, crackles on lift-off, turbo whistle + blow-off, wind, road rumble, bump thumps, tyre squeal.
// Each car's character is data in cars.js -> sound {base, rough, gears, redline, pops, turbo}.
const SG = { rpm: 0, gi: 1, cut: 0, boost: 0, popT: 0, lim: 0, lastGas: 0, upShift: false, startT: 0 };
// ---- v0.39 automatic gearbox + rev counter (runs every physics step; the needle, the sound and the shifts all use it).
// cars.js sound.kpr[g] = km/h per 1000 rpm in gear g (real-car-like: tall top gears, e.g. Camry ≈ 1,900 rpm at 100 km/h).
// Gentle gas shifts up early (~1,700 rpm), flat out near the redline; kickdown when you floor it; converter slip in 1st;
// P / N: the engine revs freely; engine off: 0 rpm.
function gearboxStep(dt) {
  const SD = CAR.sound, kpr = SD.kpr, kmh = Math.abs(P.v) * 3.6, gas = FEEL.gas || 0, idle = SD.idle || 780, red = SD.redline, nG = kpr.length - 1;
  SG.startT = Math.max(0, SG.startT - dt);
  if (P.cranking && SG.startT <= 0) { P.cranking = false; P.engine = true; SG.rpm = idle * 1.6; HUD.banner("Engine on ✓ Hold the brake and shift to D", 2.6); }
  let target;
  if (!P.engine) target = SG.startT > 0 ? 250 + 150 * Math.sin(SG.startT * 40) : 0;
  else if (P.gear === 0) target = idle + gas * (red * 0.9 - idle);
  else {
    const rpmAt = (g) => (kmh / kpr[g]) * 1000;
    let gi = clamp(SG.gi || 1, 1, nG);
    const upAt = 1700 + (red * 0.92 - 1700) * Math.pow(gas, 1.4);
    if (P.gear < 0 || kmh < 2) gi = 1;
    else {
      while (gi < nG && rpmAt(gi) > upAt && rpmAt(gi + 1) > 1150) gi++;
      while (gi > 1 && (rpmAt(gi) < 1050 || (gas > 0.8 && rpmAt(gi - 1) < red * 0.85 && rpmAt(gi) < red * 0.5))) gi--;
    }
    if (gi !== SG.gi) { if (gi > SG.gi) { SG.cut = 0.13; SG.upShift = true; } else if (P.braking) SG.rpm += (red - idle) * 0.12; SG.gi = gi; }
    target = Math.max(rpmAt(gi), idle, gi === 1 ? idle + gas * 1700 * clamp(1 - kmh / 20, 0, 1) : 0);
    if (gas > 0.9 && kmh > CAR.top * 0.97) target = red * 1.02;   // top speed: on the limiter
  }
  SG.rpm += (target - SG.rpm) * (1 - Math.exp(-(target > SG.rpm ? 7 + gas * 6 : 5) * dt));
  SG.lim = P.engine && SG.rpm > red * 0.995 ? SG.lim + dt : 0;
}
function noiseBuf() { if (SG.nb) return SG.nb; const b = AC.createBuffer(1, AC.sampleRate * 2, AC.sampleRate), d = b.getChannelData(0); for (let i = 0; i < d.length; i++) { d[i] = Math.random() * 2 - 1; } return (SG.nb = b); }
function loopSrc(buf, out) { const s = AC.createBufferSource(), g = AC.createGain(); s.buffer = buf; s.loop = true; g.gain.value = 0; s.connect(g); g.connect(out); s.start(); return { s, g }; }
function burst(fq, q, dur, vol, out) {   // a short filtered noise burst (crackle, blow-off, thump body)
  try { const t = AC.currentTime, s = AC.createBufferSource(), f = AC.createBiquadFilter(), g = AC.createGain();
    s.buffer = noiseBuf(); f.type = "bandpass"; f.frequency.value = fq; f.Q.value = q; g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    s.connect(f); f.connect(g); g.connect(out || ENG.bus); s.start(t, Math.random()); s.stop(t + dur + 0.05); } catch (e) {}
}
function soundBump(amp) {   // speed bump / kerb: a low thump
  if (!ENG || SET.snd === false) return;
  try { const t = AC.currentTime, o = AC.createOscillator(), g = AC.createGain(); o.frequency.setValueAtTime(70, t); o.frequency.exponentialRampToValueAtTime(38, t + 0.18);
    g.gain.setValueAtTime(0.35 * clamp(amp, 0.2, 1.4), t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.22); o.connect(g); g.connect(ENG.bus); o.start(t); o.stop(t + 0.25);
    burst(180, 1.2, 0.12, 0.25 * clamp(amp, 0.2, 1.4)); } catch (e) {}
}
function engineAudio(dt) {
  const on = SET.snd !== false && state === "play" && !document.hidden;
  if (!on) { if (ENG) ENG.bus.gain.setTargetAtTime(0, AC.currentTime, 0.05); return; }
  try {
    AC = AC || new (window.AudioContext || window.webkitAudioContext)();
    if (AC.state === "suspended") AC.resume();
    loadSounds();
    if (!ENG) {
      const bus = AC.createGain(); bus.gain.value = 0;
      const cabin = AC.createBiquadFilter(); cabin.type = "lowpass"; cabin.frequency.value = 9000;   // inside the car: duller
      bus.connect(cabin); cabin.connect(AC.destination);
      const eng = AC.createGain(); const tone = AC.createBiquadFilter(); tone.type = "lowpass"; tone.frequency.value = 3000; tone.Q.value = 0.7;
      eng.connect(tone); tone.connect(bus);
      // synth layer: this car's own roughness underneath the recordings (and the whole engine until they load)
      const o1 = AC.createOscillator(), o2 = AC.createOscillator(); o1.type = "sawtooth"; o2.type = "square";
      const sg = AC.createGain(); sg.gain.value = 0; const lp = AC.createBiquadFilter(); lp.type = "lowpass"; lp.frequency.value = 600;
      o1.connect(lp); o2.connect(lp); lp.connect(sg); sg.connect(eng); o1.start(); o2.start();
      // turbo whistle
      const tw = AC.createOscillator(), twg = AC.createGain(); tw.type = "sine"; tw.frequency.value = 2400; twg.gain.value = 0; tw.connect(twg); twg.connect(bus); tw.start();
      // wind + road rumble (noise)
      const wn = AC.createBufferSource(); wn.buffer = noiseBuf(); wn.loop = true;
      const wf = AC.createBiquadFilter(); wf.type = "bandpass"; wf.frequency.value = 900; wf.Q.value = 0.5; const wg = AC.createGain(); wg.gain.value = 0;
      const rf = AC.createBiquadFilter(); rf.type = "lowpass"; rf.frequency.value = 160; const rg = AC.createGain(); rg.gain.value = 0;
      wn.connect(wf); wf.connect(wg); wg.connect(bus); wn.connect(rf); rf.connect(rg); rg.connect(bus); wn.start();
      // tyre squeal fallback (filtered noise) until the recorded skid loads
      const bp = AC.createBiquadFilter(); bp.type = "bandpass"; bp.frequency.value = 2300; bp.Q.value = 6; const sq = AC.createGain(); sq.gain.value = 0; wn.connect(bp); bp.connect(sq); sq.connect(bus);
      ENG = { bus, cabin, eng, tone, o1, o2, sg, lp, tw, twg, wg, rg, rf, sq };
    }
    if (!ENG.lo && SND.englo && SND.enghi) { ENG.lo = loopSrc(SND.englo, ENG.eng); ENG.hi = loopSrc(SND.enghi, ENG.eng); }
    if (!ENG.skid && SND.skid) ENG.skid = loopSrc(SND.skid, ENG.bus);
    const t = AC.currentTime, SD = CAR.sound, kmh = Math.abs(P.v) * 3.6, gas = FEEL.gas || 0;
    if (P.engine) ENG.bus.gain.setTargetAtTime(1, t, 0.05);
    ENG.cabin.frequency.setTargetAtTime(SET.cam === "chase" ? 9000 : 2600, t, 0.1);
    // v0.39: gear + rpm come from gearboxStep() (runs with the physics, sound on or off); here only the sound reacts
    const gi = SG.gi; let rpm = SG.rpm;
    if (SG.upShift) { SG.upShift = false; if (gas > 0.3) burst(220, 2, 0.06, 0.12); }
    if (SG.startT > 0 && Math.random() < dt * 14) burst(120 + Math.random() * 70, 3, 0.07, 0.22);   // starter motor
    if (!P.engine) { ENG.bus.gain.setTargetAtTime(SG.startT > 0 ? 1 : 0.0001, t, 0.08); }
    const limCut = SG.lim > 0 && Math.floor(SG.lim / 0.07) % 2 === 1;   // bouncing off the limiter
    SG.cut = Math.max(0, SG.cut - dt);
    // load: on the gas = louder + brighter; off the gas = quieter + muffled (overrun)
    const load = SG.cut > 0 || limCut ? 0.15 : 0.35 + gas * 0.65;
    ENG.tone.frequency.setTargetAtTime(700 + load * 4200 + rpm * 0.25, t, 0.05);
    ENG.eng.gain.setTargetAtTime((0.22 + load * 0.55) * (0.75 + Math.min(kmh, 140) / 400), t, 0.03);
    // recordings: idle loop = ~930 rpm, high loop = ~4830 rpm (V8 firing frequency); crossfade 1600 -> 3800 rpm
    const pitch = Math.sqrt(SD.base || 1);
    if (ENG.lo) {
      const x = clamp((rpm - 1600) / 2200, 0, 1), wl = Math.cos(x * Math.PI / 2), wh = Math.sin(x * Math.PI / 2);
      ENG.lo.s.playbackRate.setTargetAtTime(clamp((rpm / 930) * pitch, 0.5, 4), t, 0.03);
      ENG.hi.s.playbackRate.setTargetAtTime(clamp((rpm / 4830) * pitch, 0.25, 2), t, 0.03);
      ENG.lo.g.gain.setTargetAtTime(wl * 0.9, t, 0.04); ENG.hi.g.gain.setTargetAtTime(wh * 0.8, t, 0.04);
    }
    // synth layer: the car's own grit
    const f0 = (rpm / 60) * 2 * (SD.base || 1);
    ENG.o1.frequency.setTargetAtTime(f0, t, 0.03); ENG.o2.frequency.setTargetAtTime(f0 * 0.5, t, 0.03);
    ENG.lp.frequency.setTargetAtTime(300 + gas * 700 + rpm * 0.1, t, 0.05);
    ENG.sg.gain.setTargetAtTime(ENG.lo ? 0.05 + (SD.rough || 0.3) * 0.12 : 0.18, t, 0.05);
    // crackles on lift-off from high revs (more on sporty cars)
    if (SG.lastGas > 0.6 && gas < 0.2 && rpm > 3000 && (SD.pops || 0) > 0) SG.popT = 0.5 + SD.pops * 0.6;
    if (SG.popT > 0) { SG.popT -= dt; if (Math.random() < dt * 14 * (SD.pops || 0)) burst(500 + Math.random() * 900, 3, 0.03 + Math.random() * 0.04, 0.22 * SD.pops); }
    // turbo: boost builds with gas + revs; whistle while on boost, "pssh" when you lift
    const tb = SD.turbo || 0;
    if (tb) {
      SG.boost += ((gas > 0.4 ? clamp((rpm - 1800) / 2500, 0, 1) * gas : 0) - SG.boost) * (1 - Math.exp(-(gas > 0.4 ? 2.5 : 8) * dt));
      ENG.tw.frequency.setTargetAtTime(1800 + SG.boost * 2600, t, 0.05); ENG.twg.gain.setTargetAtTime(SG.boost * 0.018 * tb, t, 0.05);
      if (SG.lastGas > 0.6 && gas < 0.2 && SG.boost > 0.5) burst(3200, 0.8, 0.45, 0.16 * tb);
    }
    SG.lastGas = gas;
    // wind (grows with speed²) and road rumble (with speed; much more on sand)
    const sand = FREE ? !NP.node && NP.dist > (NP.p ? NP.p.hw + 5 : 99) && !openIn(P.x, P.y) : P.loc && P.loc.dist > 14;
    ENG.wg.gain.setTargetAtTime(Math.min(0.22, Math.pow(kmh / 130, 2) * 0.16), t, 0.2);
    ENG.rg.gain.setTargetAtTime(Math.min(0.5, kmh / 120 * 0.12) * (sand ? 3 : 1), t, 0.1);
    // tyres
    const slip = clamp((Math.abs(FEEL.lat) - 5.5) / 4, 0, 1) * (kmh > 15 ? 1 : 0);
    if (ENG.skid) { ENG.skid.g.gain.setTargetAtTime(slip * 0.45, t, 0.05); ENG.sq.gain.setTargetAtTime(0, t, 0.05); }
    else ENG.sq.gain.setTargetAtTime(slip * 0.07, t, 0.05);
    SG.out = { rpm: Math.round(rpm), gi, boost: +SG.boost.toFixed(2), lim: SG.lim > 0, rec: !!ENG.lo };
  } catch (e) {}
}
// a traffic car honks: short two-tone beep, quieter when further away; a hint the first time
let honkHintT = -99;
function honkAt(x, y, quiet) {
  const d = Math.hypot(x - P.x, y - P.y); if (d > 60) return;
  TF.honks = (TF.honks || 0) + 1;
  if (!quiet && RUN.t - honkHintT > 60) { honkHintT = RUN.t; HUD.banner("📯 The car behind you is honking: go when it is safe.", 2.5); }
  if (SET.snd === false || !AC) return;
  try {
    const g = AC.createGain(), t = AC.currentTime, vol = 0.12 * clamp(1 - d / 60, 0.15, 1);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.02); g.gain.setValueAtTime(vol, t + 0.28); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.36);
    g.connect(AC.destination);
    for (const fq of [370, 465]) { const o = AC.createOscillator(); o.type = "square"; o.frequency.value = fq; o.connect(g); o.start(t); o.stop(t + 0.4); }
  } catch (e) {}
}
// v0.38 vibration levels: off · light (default: only fines, crashes, kerb hits — short and soft) · strong (as before)
function vibrate(p) {
  const lvl = SET.vib === false ? "off" : SET.vib === "strong" ? "strong" : "light";
  if (lvl === "off" || !navigator.vibrate) return;
  let q = Array.isArray(p) ? p : [p];
  if (lvl === "light") { if (q.reduce((a, b) => a + b, 0) < 40) return; q = q.map((d, i) => (i % 2 ? d : Math.max(12, Math.round(d * 0.35)))); }
  try { navigator.vibrate(q.length === 1 ? q[0] : q); } catch (e) {}
}

