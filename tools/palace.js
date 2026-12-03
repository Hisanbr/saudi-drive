// v0.40: Qasr Hisan al-Mamu + the Grand Mamu Gate (closed gate stops you, MAMU button only when stopped at it, shouts
// escalate and open the gate, it closes behind you), the garage door on the east wing, open ground inside the walls,
// off-road sand on the highway (no reset), highway personalities, hold point, quick look, pause tabs, garage reload.
const puppeteer = require('puppeteer-core');
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--autoplay-policy=no-user-gesture-required']});
  const p = await b.newPage(); await p.setViewport({width: 844, height: 390, isMobile: true, hasTouch: true});
  const errs = []; p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await p.evaluate(()=>{ localStorage.setItem('sdz.settings', JSON.stringify({tex:'low'})); }); await p.reload({waitUntil:'load'}); await sleep(3500);
  const drive = `(sec, kmh, stopAtY) => { let last; for (let t = 0; t < sec; t += 0.1) { const v = SDZ.P.v * 3.6; SDZ.IN.gas = v < kmh ? 0.35 : 0; SDZ.IN.brake = stopAtY !== undefined && Math.abs(SDZ.P.y - stopAtY) < 6 ? 1 : 0; last = SDZ.sim(0.1); } SDZ.IN.gas = SDZ.IN.brake = 0; return last; }`;
  console.log('start on the Diwan lawn (open ground, facing the gate) =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true;
    return JSON.stringify({ road: SDZ.NP.e.name, y: Math.round(SDZ.P.y), open: SDZ.openIn(SDZ.P.x, SDZ.P.y), gate: SDZ.GATE.f }); }));
  console.log('drive into the closed gate from inside (expect stopped before it, no mistake) =>', await p.evaluate((D) => { const drive = eval(D);
    const o = drive(25, 20); return JSON.stringify({ y: +SDZ.P.y.toFixed(1), through: SDZ.P.y < 195, mistakes: o.mistakes }); }, drive));
  console.log('inside: MAMU hidden, a honk opens the gate (v0.41) =>', await p.evaluate((D) => { const drive = eval(D); drive(2, 0); SDZ.sim(0.3);
    const btn = getComputedStyle(document.querySelector('#mamuBtn')).display; SDZ.IN.horn = 1; SDZ.sim(0.2); SDZ.IN.horn = 0; const t = SDZ.GATE.target; for (let i = 0; i < 50; i++) SDZ.sim(0.1);
    return JSON.stringify({ mamuInside: btn, targetAfterHonk: t, f: +SDZ.GATE.f.toFixed(2) }); }, drive));
  console.log('drive out through the open gate, gate closes behind (expect through, closed) =>', await p.evaluate((D) => { const drive = eval(D);
    drive(12, 15, 180); const y = SDZ.P.y; SDZ.IN.brake = 1; for (let i = 0; i < 80; i++) SDZ.sim(0.1); SDZ.IN.brake = 0;
    return JSON.stringify({ y: Math.round(y), outside: y < 195, gateTarget: SDZ.GATE.target, f: +SDZ.GATE.f.toFixed(2), fines: SDZ.RUN.fines.map(f => f.en) }); }, drive));
  const vis = `() => getComputedStyle(document.querySelector('#mamuBtn')).display`;
  await p.evaluate(() => { Object.assign(SDZ.P, { x: 638, y: 182, a: Math.PI, v: 0 }); SDZ.IN.brake = 1; SDZ.sim(0.3); }); await sleep(500); const away = await p.evaluate((v) => eval(v)(), vis);
  await p.evaluate(() => { Object.assign(SDZ.P, { x: 638, y: 182, a: 0, v: 0 }); SDZ.sim(0.3); }); await sleep(500); const facing = await p.evaluate((v) => eval(v)() + ' near ' + SDZ.GATE.near, vis);
  console.log('outside: MAMU only when facing the gate (expect none / flex) =>', away, '/', facing);
  await p.evaluate(() => { SDZ.TUN.mamu.chances = [0, 0, 0, 1]; });
  const presses = [];
  for (let i = 0; i < 4; i++) { await p.evaluate(() => { SDZ.sim(0.05); SDZ.mamuPress(); }); await sleep(4600); presses.push(await p.evaluate(() => SDZ.GATE.target)); }
  await p.evaluate(() => { SDZ.IN.brake = 0; for (let i = 0; i < 60; i++) SDZ.sim(0.1); });
  await p.screenshot({ path: '/tmp/sd/gate_open_outside.png' });
  console.log('4 shouts with chances 0/0/0/1 (expect gate opens only after the 4th) =>', JSON.stringify({ targetAfterEach: presses, f: await p.evaluate(() => +SDZ.GATE.f.toFixed(2)) }));
  console.log('drive in, gate closes behind you (expect inside, closed) =>', await p.evaluate(() => { for (let t = 0; t < 14; t += 0.1) { SDZ.IN.gas = SDZ.P.v * 3.6 < 15 && SDZ.P.y < 215 ? 0.35 : 0; SDZ.IN.brake = SDZ.P.y >= 215 ? 1 : 0; SDZ.sim(0.1); }
    SDZ.IN.gas = SDZ.IN.brake = 0; for (let i = 0; i < 60; i++) SDZ.sim(0.1); return JSON.stringify({ y: Math.round(SDZ.P.y), gateTarget: SDZ.GATE.target, f: +SDZ.GATE.f.toFixed(2) }); }));
  // outside view of the gate
  await p.evaluate(() => { const e = SDZ.NET.edges.find(e => e.name === 'Palace Drive'); const toIn = e.n1.kind === 'end' ? 1 : -1; SDZ.place(e.id, toIn > 0 ? 5 : e.len - 5, 'right', toIn, 0); SDZ.sim(0.3); });
  await sleep(500); await p.screenshot({ path: '/tmp/sd/gate_outside.png' });
  console.log('garage door on the east wing (expect garage) =>', await p.evaluate(() => { SDZ.GATE.f = 1; SDZ.GATE.target = 0;
    Object.assign(SDZ.P, { x: 747.5, y: 330, a: 0, v: 0 }); SDZ.sim(0.1); for (let i = 0; i < 80; i++) { SDZ.IN.gas = SDZ.P.y < 340 ? 0.2 : 0; SDZ.IN.brake = SDZ.P.y >= 340 ? 1 : 0; SDZ.sim(0.1); if (document.body.dataset.state !== 'play') break; }
    SDZ.IN.gas = SDZ.IN.brake = 0; const st = document.body.dataset.state; document.body.dataset.state = 'play'; return st + ' at y ' + Math.round(SDZ.P.y); }));
  console.log('wall at the back of the grounds (expect bounce + wall mistake, stays inside) =>', await p.evaluate(() => { SDZ.start(); Object.assign(SDZ.P, { x: 640, y: 760, a: 0, v: 8 });
    for (let i = 0; i < 40; i++) { SDZ.IN.gas = 0.3; SDZ.sim(0.1); } SDZ.IN.gas = 0; return JSON.stringify({ y: Math.round(SDZ.P.y), mistakes: SDZ.RUN.mistakes.map(m => m.en) }); }));
  console.log('desert highway: off into the sand (expect no reset, chip on, slow) =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Desert Highway');
    SDZ.place(e.id, 3000, 'right', 1, 60); SDZ.P.a += 0.6; let maxJump = 0, px = SDZ.P.x, py = SDZ.P.y, chip = false;
    for (let t = 0; t < 12; t += 0.1) { SDZ.IN.gas = 0.6; SDZ.sim(0.1); maxJump = Math.max(maxJump, Math.hypot(SDZ.P.x - px, SDZ.P.y - py)); px = SDZ.P.x; py = SDZ.P.y; chip = chip || SDZ.OFFR.off; }
    SDZ.IN.gas = 0; const n = SDZ.NET.edges.find(e => e.name === 'Desert Highway');
    return JSON.stringify({ off: Math.round(SDZ.NP.dist > 1e8 ? 999 : SDZ.NP.dl), chip, kmh: Math.round(SDZ.P.v * 3.6), maxJump: +maxJump.toFixed(2), mistakes: SDZ.RUN.mistakes.map(m => m.en) }); }));
  console.log('highway personalities (expect ~15/78/7 %; flash: normal moves, stubborn stays) =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Desert Highway');
    const cnt = { polite: 0, normal: 0, stubborn: 0 }; SDZ.place(e.id, 1500, 'right', 1, 100); for (let t = 0; t < 60; t += 1) { SDZ.TF.cars.forEach(c => c.reset()); SDZ.sim(1); SDZ.TF.cars.forEach(c => { if (c.active && c.pers) cnt[c.pers]++; }); }
    const res = {}; const tot = cnt.polite + cnt.normal + cnt.stubborn; for (const k in cnt) res[k] = Math.round(cnt[k] / tot * 100) + '%';
    for (const pers of ['normal', 'stubborn', 'polite']) { SDZ.TF.cars.forEach(c => c.reset()); const c = SDZ.tfPut(e.id, 1240, 1, 3, pers); c.v = 22; c.v0 = 0.6; SDZ.place(e.id, 1200, e.pts[0].off - 3.75 * 3, 1, 80);
      let k0 = c.k; for (let t = 0; t < 8; t += 0.1) { SDZ.IN.gas = SDZ.P.v < c.v ? 0.3 : 0; SDZ.IN.brake = (c.s - SDZ.NP.s) < 25 ? 0.4 : 0; SDZ.IN.flash = pers !== 'polite' && t > 1 && t < 2 ? 1 : 0; SDZ.sim(0.1); }
      SDZ.IN.flash = SDZ.IN.gas = SDZ.IN.brake = 0; res[pers + 'Lane'] = k0 + '->' + c.k; }
    return JSON.stringify(res); }));
  await p.evaluate(() => { SDZ.start(); SDZ.IN.lookL = 1; }); await sleep(600); const lk1 = await p.evaluate(() => SDZ.LOOK.target.toFixed(2) + ' (yaw ' + SDZ.LOOK.yaw.toFixed(2) + ')');
  await p.evaluate(() => { SDZ.IN.lookL = 0; }); await sleep(600); const lk2 = await p.evaluate(() => SDZ.LOOK.target.toFixed(2));
  console.log('quick look: hold 👀◀ / release (expect -1.40 then 0.00) =>', lk1, '->', lk2);
  await p.evaluate(() => { SDZ.start(); document.querySelector('#pauseBtn').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); document.querySelector('.ptabs [data-tab=ctl]').click(); });
  await sleep(400); await p.screenshot({ path: '/tmp/sd/pause_tabs.png' });
  console.log('pause tabs =>', await p.evaluate(() => [...document.querySelectorAll('.ppane')].map(q => q.dataset.pane + ':' + [...q.children].filter(c => c.getBoundingClientRect().width).length).join(' ') + ' | open: ' + document.querySelector('.ppane.on').dataset.pane));
  // garage: picking a car reloads and you stay in the garage
  await p.evaluate(() => { document.querySelector('#pause #resume').click(); document.body.dataset.state = 'menu'; SDZ.openGarage(); document.querySelectorAll('#gList .mlist')[1].click(); });
  await sleep(4500);
  console.log('garage: tap a car (expect reload back into the garage) =>', await p.evaluate(() => document.body.dataset.state + ' car ' + SDZ.SET.car));
  await p.evaluate(() => { document.body.dataset.state = 'play'; });
  console.log('hold point (pedal % that holds each speed; sedan expect ~10/14/22/29/36) =>', await p.evaluate(() => { SDZ.start(); const e = SDZ.NET.edges.find(e => e.name === 'Desert Highway'); const out = [];
    for (const kmh of [30, 50, 80, 100, 120]) { let lo = 0.02, hi = 1; for (let k = 0; k < 12; k++) { const g = (lo + hi) / 2; SDZ.place(e.id, 1000, 'right', 1, kmh); SDZ.TF.cars.forEach(c => c.reset()); SDZ.IN.gas = g; SDZ.sim(10); const v = SDZ.P.v * 3.6; if (v > kmh) hi = g; else lo = g; } out.push(kmh + ':' + Math.round(lo * 100) + '%'); }
    SDZ.IN.gas = 0; return SDZ.CAR.name + ' ' + out.join(' '); }));
  console.log(errs.join('\n') || 'no page errors'); await b.close();
})();
