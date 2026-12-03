// =====================================================================
// HUD
// =====================================================================
const HUD = {
  fineBox: $("#fineTotal"), fineList: [], cardT: 0,
  update() {
    const mn = RUN.fines.reduce((a, f) => a + f.min, 0), mx = RUN.fines.reduce((a, f) => a + f.max, 0);
    $("#fineSum").textContent = mn === 0 ? "SAR 0" : `SAR ${fmt(mn)}${mx > mn ? "–" + fmt(mx) : ""}`;
    $("#mistakeN").textContent = RUN.mistakes.length ? `${RUN.mistakes.length} mistake${RUN.mistakes.length > 1 ? "s" : ""}` : "No mistakes";
    $("#fineTotal").classList.toggle("bad", RUN.fines.length > 0);
  },
  // v0.33: every pop-up (fines, mistakes, hints, sign cards) goes into one slim column on the LEFT side,
  // away from the road: at most 2 at a time, fines/mistakes are never pushed out by hints, each fades by itself.
  toast(html, cls, ms) {
    const box = $("#toasts"), el = document.createElement("div");
    el.className = "toast " + cls; el.innerHTML = html; box.prepend(el);
    const maxN = innerHeight < 430 ? 1 : 2;   // short phone screens: one at a time (the column ends above the steering wheel)
    while (box.children.length > maxN) { const kids = [...box.children].reverse(); (kids.find((k) => /\b(info|sign)\b/.test(k.className) && k !== el) || kids[0]).remove(); }
    setTimeout(() => { el.classList.add("out"); setTimeout(() => el.remove(), 300); }, ms);
    return el;
  },
  fine(f) {
    const svg = f.sign && f.sign.startsWith("speed:") ? window.speedSvg(+f.sign.split(":")[1]) : f.sign ? SIGNS[f.sign] : "";
    const esc = (t) => String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    this.toast(`${svg ? `<span class="ti">${svg}</span>` : ""}<span class="tt"><b>${esc(f.en)}</b><small dir="rtl" lang="ar">${esc(f.ar)}</small></span><span class="tm">SAR ${fmt(f.min)}${f.max > f.min ? "–" + fmt(f.max) : ""}</span>`, "fine", 2600);
    document.body.classList.remove("flash"); void document.body.offsetWidth; document.body.classList.add("flash");
    this.update();
  },
  mistake(m, big) {
    const esc = (t) => String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    this.toast(`<span class="tt"><b>${esc(m.en)}</b><small>${esc(m.tip || "")}</small></span>`, big ? "acc" : "mis", big ? 2200 : 1800);
    this.update();
  },
  good(t) {   // v0.38: you did something right — a small green tick in the side column
    const esc = String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    this.toast(`<span class="tt"><b>✓ ${esc}</b></span>`, "good", 1600);
  },
  banner(t, dur = 4) {   // hints: a small text card in the side column
    const esc = String(t).replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
    if (this.lastB === t && performance.now() - this.lastBT < dur * 1000) return;   // same hint again: don't stack it
    this.lastB = t; this.lastBT = performance.now();
    this.toast(`<span class="tt"><b>${esc}</b></span>`, "info", Math.min(dur, 4) * 1000);
  },
  signCard(id, speed) {   // the sign you just passed: picture + English + Arabic, in the side column
    if (!SET.cards) return;
    const n = speed >= 999 ? { en: "End of speed limit: no limit here, drive safely", ar: "نهاية تحديد السرعة" } : speed ? { en: `Speed limit ${speed} km/h`, ar: "الحد الأقصى للسرعة", tr: "al-hadd al-aqsa lis-sur'a" } : SNAMES[id];
    if (!n) return;
    const el = this.toast(`<span class="ti">${speed ? window.speedSvg(speed) : SIGNS[id]}</span><span class="tt"><b></b><small dir="rtl" lang="ar"></small></span>`, "sign", 3200);
    el.querySelector("b").textContent = n.en; el.querySelector("small").textContent = n.ar;
  },
  frame() {
    const kmh = Math.abs(P.v) * 3.6, p = { limit: NP.lim };
    $("#spd").textContent = Math.round(kmh);
    $("#gear").textContent = P.engine ? P.sel : "OFF";
    { const sh = $("#shifter"), k = (P.engine ? "on" : P.cranking ? "crank" : "off") + P.sel; if (sh.dataset.k !== k) { sh.dataset.k = k; sh.classList.toggle("keyoff", !P.engine); for (const c of sh.children) c.classList.toggle("cur", P.engine && c.dataset.g === P.sel); sh.children[0].textContent = P.cranking ? "…" : P.engine ? "OFF" : "🔑"; } }
    if (!P.engine && !P.cranking && state === "play" && (IN.gas > 0.2 || KB.gas)) HUD.banner("The engine is off: hold the brake and tap 🔑 START", 3);
    else if (P.engine && P.park && state === "play" && (IN.gas > 0.2 || KB.gas)) HUD.banner("You are in P: hold the brake and tap D on the gear shifter", 3);
    if (this.lim !== p.limit) { this.lim = p.limit; $("#limit").innerHTML = window.speedSvg(p.limit); }
    $("#spdBox").classList.toggle("over", kmh > p.limit + 2);
    // v0.37: over-the-limit chime (like real cars): a soft ding, repeated every 2 s while you stay over. Setting "Speed chime".
    if (kmh > p.limit + 2 && p.limit < 999 && SET.chime !== false && state === "play") { if (performance.now() - (this.chT || 0) > 2000) { this.chT = performance.now(); chime(); } } else this.chT = 0;
    const blink = Math.floor(performance.now() / 380) % 2 === 0;
    $("#indL").classList.toggle("on", P.ind === -1 && blink); $("#indR").classList.toggle("on", P.ind === 1 && blink);
    $("#bL").classList.toggle("on", P.ind === -1); $("#bR").classList.toggle("on", P.ind === 1);
    $("#beltBtn").classList.toggle("need", !P.belt);
    $("#tWheel svg").style.transform = `rotate(${(WHL.v * WHEEL_DEG()).toFixed(1)}deg)`;
    // GPS
    const m = RT_.mans.find((q) => q.s > P.s - 4);
    let t = "Follow the road", ic = "↑", dist = "";
    if (PRACTICE) { t = practiceIn(P.x, P.y) ? "Practice ground" : pieceName() || "Practice loop"; ic = "🅿"; dist = "No traffic · no fines"; }
    else if (FREE && !JM && !NAV.on) { t = pieceName() || "Free drive"; ic = "🧭"; dist = "Free drive"; }
    else if (P.dot < -0.3 && P.gear > 0) { t = "Turn around"; ic = "↺"; }
    else if (m) {
      const dd = m.s - P.s; dist = dd > 5 ? `${Math.max(10, Math.round(dd / 10) * 10)} m` : "now";
      if (m.kind === "turn") { t = m.dir === "R" ? "Turn right" : m.dir === "L" ? "Turn left" : "Go straight across"; ic = m.dir === "R" ? "↱" : m.dir === "L" ? "↰" : "↑"; }
      if (m.kind === "ring") { t = `Roundabout: take exit ${m.exit}`; ic = "⟲"; }
      if (m.kind === "finish") { t = "Stop in the green box"; ic = "P"; }
      if (dd > 400) { t = "Follow the road"; ic = "↑"; dist = ""; }
    }
    if (t !== this.gt || dist !== this.gd) { this.gt = t; this.gd = dist; $("#gpsT").textContent = t; $("#gpsI").textContent = ic; $("#gpsD").textContent = dist; }
    // sign learning cards
    const ns = WORLD.signs.find((g) => g.ev && !g.shown && g.ev.s - P.s < 30 && g.ev.s - P.s > 0);
    if (ns) { ns.shown = true; HUD.signCard(ns.id, ns.speed); }
    WORLD.signs.forEach((g) => { if (g.ev && g.shown && g.ev.s - P.s > 60) g.shown = false; });
    if (FREE) WORLD.signs.forEach((g) => {   // free drive: card for a sign ~30 m ahead on your road, in your direction
      if (!g.fe) return;
      const dd = NP.e === g.fe.e && NP.dir === g.fe.dir && !NP.node ? (g.fe.s - NP.s) * NP.dir : 999;
      if (!g.shown && dd > 0 && dd < 30) { g.shown = true; HUD.signCard(g.id, g.speed); }
      else if (g.shown && (dd < -5 || dd > 60)) g.shown = false;
    });
    // messages
    RT_.EV.forEach((e) => { if (e.k === "msg" && !e.shown && P.s > e.s) { e.shown = true; HUD.banner(e.text, 5); } });
    drawMinimap(); cityHud(); mamuHud();
    { const oc = $("#offChip"), on = state === "play" && OFFR.off; if (oc && oc.classList.contains("on") !== on) oc.classList.toggle("on", on); }
    // progress
    if (!FREE || JM) $("#prog").style.width = (clamp(P.s / (WORLD.finish ? WORLD.finish.s : RT_.total), 0, 1) * 100).toFixed(1) + "%";
  },
};
const mm = $("#mini"), mctx = mm.getContext("2d");
function drawMinimap() {
  const W = mm.width, H = mm.height, sc = W / 220;
  mctx.clearRect(0, 0, W, H);
  mctx.save(); mctx.beginPath(); mctx.arc(W / 2, H / 2, W / 2 - 2, 0, 7); mctx.clip();
  mctx.fillStyle = "rgba(20,26,22,.78)"; mctx.fillRect(0, 0, W, H);
  mctx.translate(W / 2, H / 2 + W * 0.18); mctx.rotate(-P.a); mctx.scale(sc, sc);
  const tr = (x, y) => [x - P.x, -(y - P.y)];
  mctx.lineCap = "round"; mctx.lineJoin = "round";
  mctx.strokeStyle = "#8d949a"; mctx.lineWidth = 9;
  const drawPts = (pts) => { mctx.beginPath(); let st = false; for (let i = 0; i < pts.length; i += 3) { const p = pts[i]; if (Math.abs(p.x - P.x) > 150 || Math.abs(p.y - P.y) > 150) { st = false; continue; } const [a, b] = tr(p.x, p.y); if (!st) { mctx.moveTo(a, b); st = true; } else mctx.lineTo(a, b); } mctx.stroke(); };
  NET.edges.forEach((e) => drawPts(e.pts.length % 3 === 1 ? e.pts : e.pts.concat([e.pts[e.pts.length - 1], e.pts[e.pts.length - 1]])));
  NET.nodes.forEach((n) => {
    if (n.kind === "junction") n.edges.forEach((e) => { const p = edgeEnd(e, n).p; drawPts([{ x: n.cx, y: n.cy }, 0, 0, p].map((q) => q || p)); });
    if (n.kind === "ring") { const [a, b] = tr(n.cx, n.cy); mctx.beginPath(); mctx.arc(a, b, RING.Rl, 0, 7); mctx.stroke(); n.edges.forEach((e) => { const p = edgeEnd(e, n).p, q = { x: n.cx + (p.x - n.cx) * 0.6, y: n.cy + (p.y - n.cy) * 0.6 }; drawPts([q, 0, 0, p].map((z) => z || p)); }); }
  });
  if (FREE && !JM && !NAV.on) { mctx.restore(); mctx.fillStyle = "#fff"; mctx.beginPath(); const cx0 = W / 2, cy0 = H / 2 + W * 0.18; mctx.moveTo(cx0, cy0 - 8); mctx.lineTo(cx0 + 6, cy0 + 6); mctx.lineTo(cx0 - 6, cy0 + 6); mctx.closePath(); mctx.fill(); return; }
  mctx.strokeStyle = "#3fa9f5"; mctx.lineWidth = 3.5; mctx.beginPath();
  let started = false;
  for (let i = Math.max(0, P.loc.i); i < R.length; i += 2) { const p = R[i]; if (p.s > P.s + 180) break; const [a, b] = tr(p.x, p.y); if (!started) { mctx.moveTo(a, b); started = true; } else mctx.lineTo(a, b); }
  mctx.stroke();
  mctx.restore();
  mctx.fillStyle = "#fff"; mctx.beginPath(); const cx = W / 2, cy = H / 2 + W * 0.18; mctx.moveTo(cx, cy - 8); mctx.lineTo(cx + 6, cy + 6); mctx.lineTo(cx - 6, cy + 6); mctx.closePath(); mctx.fill();
}
// v0.38 "good job": two soft rising notes with a little shimmer — quiet, but you notice it
function goodChime() {
  if (SET.snd === false || SET.good === false) return;
  try { AC = AC || new (window.AudioContext || window.webkitAudioContext)(); const t = AC.currentTime;
    for (const [fq, dl, v] of [[784, 0, 0.06], [1175, 0.085, 0.07], [2350, 0.085, 0.012]]) {
      const o = AC.createOscillator(), g = AC.createGain(); o.type = "sine"; o.frequency.value = fq;
      g.gain.setValueAtTime(0.0001, t + dl); g.gain.exponentialRampToValueAtTime(v, t + dl + 0.012); g.gain.exponentialRampToValueAtTime(0.0001, t + dl + 0.55);
      o.connect(g); g.connect(AC.destination); o.start(t + dl); o.stop(t + dl + 0.6);
    }
  } catch (e) {}
}
function chime() {
  if (SET.snd === false) return;
  try { AC = AC || new (window.AudioContext || window.webkitAudioContext)(); const t = AC.currentTime;
    for (const [fq, dl] of [[1318, 0], [1046, 0.16]]) { const o = AC.createOscillator(), g = AC.createGain(); o.type = "sine"; o.frequency.value = fq; g.gain.setValueAtTime(0.0001, t + dl); g.gain.exponentialRampToValueAtTime(0.09, t + dl + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + dl + 0.35); o.connect(g); g.connect(AC.destination); o.start(t + dl); o.stop(t + dl + 0.4); } } catch (e) {}
}
// simple two-tone car horn made with Web Audio (no sound files needed)
let AC = null, HN = null;
function hornAudio(on) {
  if (on && !HN) {
    try {
      AC = AC || new (window.AudioContext || window.webkitAudioContext)();
      const g = AC.createGain(); g.gain.value = 0.0001; g.connect(AC.destination);
      const o1 = AC.createOscillator(), o2 = AC.createOscillator(); o1.type = o2.type = "square"; o1.frequency.value = 415; o2.frequency.value = 523;
      const f = AC.createBiquadFilter(); f.type = "lowpass"; f.frequency.value = 1800; o1.connect(f); o2.connect(f); f.connect(g);
      o1.start(); o2.start(); g.gain.exponentialRampToValueAtTime(0.18, AC.currentTime + 0.03);
      HN = { g, o1, o2 };
    } catch (e) {}
  } else if (!on && HN) {
    const h = HN; HN = null;
    try { h.g.gain.exponentialRampToValueAtTime(0.0001, AC.currentTime + 0.06); setTimeout(() => { h.o1.stop(); h.o2.stop(); }, 120); } catch (e) {}
  }
}
