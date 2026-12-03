// ---- feel state + engine sound (made in code: no sound files) ----
const FEEL = { lat: 0, lon: 0, gas: 0, vibT: 0, fov0: 62 };
let ENG = null;
// recorded sounds (CC0, Kenney "Starter Kit Racing"): engine loop, tyre skid, impact — see docs/CREDITS.md
const SND = {};
function loadSounds() {
  if (SND.loading || !AC) return; SND.loading = true;
  for (const k of ["engine", "skid", "impact"]) fetch("audio/" + k + ".mp3").then((r) => r.arrayBuffer()).then((b) => AC.decodeAudioData(b)).then((buf) => (SND[k] = buf)).catch(() => {});
}
function playOnce(k, vol = 0.5, rate = 1) { if (!SND[k] || SET.snd === false) return; try { const s = AC.createBufferSource(), g = AC.createGain(); s.buffer = SND[k]; s.playbackRate.value = rate; g.gain.value = vol; s.connect(g); g.connect(AC.destination); s.start(); } catch (e) {} }
function engineAudio(dt) {
  const on = SET.snd !== false && state === "play" && !document.hidden;
  if (!on) { if (ENG) { const t = AC.currentTime; ENG.g.gain.setTargetAtTime(0, t, 0.05); ENG.sq.gain.setTargetAtTime(0, t, 0.05); if (ENG.smp) ENG.smp.sg.gain.setTargetAtTime(0, t, 0.05); if (ENG.skid) ENG.skid.sg.gain.setTargetAtTime(0, t, 0.05); } return; }
  try {
    AC = AC || new (window.AudioContext || window.webkitAudioContext)();
    if (AC.state === "suspended") AC.resume();
    loadSounds();
    if (ENG && !ENG.smp && SND.engine) {   // the recorded engine arrived: loop it, pitch follows rpm
      const s = AC.createBufferSource(), sg = AC.createGain(); s.buffer = SND.engine; s.loop = true; s.loopStart = 0.06; s.loopEnd = SND.engine.duration - 0.06;
      sg.gain.value = 0; s.connect(sg); sg.connect(AC.destination); s.start(); ENG.smp = { s, sg };
    }
    if (ENG && !ENG.skid && SND.skid) {
      const s = AC.createBufferSource(), sg = AC.createGain(); s.buffer = SND.skid; s.loop = true; sg.gain.value = 0; s.connect(sg); sg.connect(AC.destination); s.start(); ENG.skid = { s, sg };
    }
    if (!ENG) {
      const g = AC.createGain(); g.gain.value = 0;
      const lp = AC.createBiquadFilter(); lp.type = "lowpass"; lp.frequency.value = 700; lp.Q.value = 2;
      const o1 = AC.createOscillator(), o2 = AC.createOscillator(); o1.type = "sawtooth"; o2.type = "square";
      const g2 = AC.createGain(); g2.gain.value = 0.35;
      o1.connect(lp); o2.connect(g2); g2.connect(lp); lp.connect(g); g.connect(AC.destination); o1.start(); o2.start();
      // tyre squeal: filtered noise, only heard when you turn too hard for the speed
      const nb = AC.createBuffer(1, AC.sampleRate, AC.sampleRate), d = nb.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
      const ns = AC.createBufferSource(); ns.buffer = nb; ns.loop = true;
      const bp = AC.createBiquadFilter(); bp.type = "bandpass"; bp.frequency.value = 2300; bp.Q.value = 6;
      const sq = AC.createGain(); sq.gain.value = 0; ns.connect(bp); bp.connect(sq); sq.connect(AC.destination); ns.start();
      ENG = { g, o1, o2, lp, sq, g2 };
    }
    // a simple automatic gearbox: rpm climbs inside each gear, drops at the shift
    const SD = CAR.sound, kmh = Math.abs(P.v) * 3.6, tops = SD.gears;
    let gi = 1; while (kmh > tops[gi] && gi < tops.length - 1) gi++;
    const frac = clamp((kmh - tops[gi - 1]) / (tops[gi] - tops[gi - 1]), 0, 1), span = SD.redline - 850;
    const rpm = 850 + frac * span * (gi === 1 ? 0.75 : 0.6) + (gi > 1 ? span * 0.22 : 0) * (1 - frac * 0.3) + FEEL.gas * 450, f0 = (rpm / 60) * 2 * SD.base;
    if (ENG.rough !== SD.rough) { ENG.rough = SD.rough; ENG.g2.gain.value = 0.2 + SD.rough * 0.6; }
    const t = AC.currentTime;
    ENG.o1.frequency.setTargetAtTime(f0, t, 0.05); ENG.o2.frequency.setTargetAtTime(f0 * 0.5, t, 0.05);
    ENG.lp.frequency.setTargetAtTime(400 + FEEL.gas * 900 + rpm * 0.12, t, 0.08);
    const loud = 0.035 + FEEL.gas * 0.05 + Math.min(kmh, 120) * 0.0002;
    if (ENG.smp) {   // recorded engine carries the sound; the made-up one adds this car's character underneath
      const rate = clamp((0.42 + ((rpm - 850) / (SD.redline - 850)) * 1.25) * Math.sqrt(SD.base), 0.35, 2.1);
      ENG.smp.s.playbackRate.setTargetAtTime(rate, t, 0.06); ENG.smp.sg.gain.setTargetAtTime(loud * 3.2, t, 0.08);
      ENG.g.gain.setTargetAtTime(loud * 0.35 * (0.4 + SD.rough), t, 0.08);
    } else ENG.g.gain.setTargetAtTime(loud, t, 0.08);
    const slip = clamp((Math.abs(FEEL.lat) - 5.5) / 4, 0, 1) * (kmh > 15 ? 1 : 0);
    if (ENG.skid) { ENG.skid.sg.gain.setTargetAtTime(slip * 0.45, t, 0.05); ENG.sq.gain.setTargetAtTime(0, t, 0.05); }
    else ENG.sq.gain.setTargetAtTime(slip * 0.07, t, 0.05);
  } catch (e) {}
}
// a traffic car honks: short two-tone beep, quieter when further away; a hint the first time
let honkHintT = -99;
function honkAt(x, y) {
  const d = Math.hypot(x - P.x, y - P.y); if (d > 60) return;
  TF.honks = (TF.honks || 0) + 1;
  if (RUN.t - honkHintT > 60) { honkHintT = RUN.t; HUD.banner("📯 The car behind you is honking: go when it is safe.", 2.5); }
  if (SET.snd === false || !AC) return;
  try {
    const g = AC.createGain(), t = AC.currentTime, vol = 0.12 * clamp(1 - d / 60, 0.15, 1);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.02); g.gain.setValueAtTime(vol, t + 0.28); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.36);
    g.connect(AC.destination);
    for (const fq of [370, 465]) { const o = AC.createOscillator(); o.type = "square"; o.frequency.value = fq; o.connect(g); o.start(t); o.stop(t + 0.4); }
  } catch (e) {}
}
function vibrate(p) { if (SET.vib && navigator.vibrate) try { navigator.vibrate(p); } catch (e) {} }

