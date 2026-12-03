// v0.35: crashes are physical. Drive into a stopped traffic car: no teleport (you stay near the hit), you are pushed out
// (not overlapping), your speed drops, the other car stops with hazards; a slow tap = "Bumped another car" mistake.
// A wall: you bounce back a little, no reset.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  const run = (kmh, s0) => p.evaluate((kmh, s0) => {
    SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Sari Street');
    const c = SDZ.tfPut(e.id, 160, 1, 0); c.v = 0; c.crashT = 0; c.v0 = 0.0001;   // a car standing in the right lane
    SDZ.place(e.id, s0, 'right', 1, kmh); let o, hitAt = null, minD = 99, maxJump = 0, px = SDZ.P.x, py = SDZ.P.y;
    for (let t = 0; t < 4; t += 0.05) { SDZ.IN.gas = kmh < 10 ? (SDZ.P.v * 3.6 < kmh ? 0.3 : 0) : 0.4; o = SDZ.sim(0.05); const j = Math.hypot(SDZ.P.x - px, SDZ.P.y - py); maxJump = Math.max(maxJump, j); px = SDZ.P.x; py = SDZ.P.y;
      const d = Math.hypot(c.x - SDZ.P.x, c.y - SDZ.P.y); minD = Math.min(minD, d); if (!hitAt && (c.crashT > 0)) hitAt = { t: +t.toFixed(2), v: Math.round(SDZ.P.v * 3.6) }; }
    SDZ.IN.gas = 0;
    return JSON.stringify({ hit: hitAt, otherStopped: c.v < 0.5, hazards: c.crashT > 0, minDist: +minD.toFixed(2), maxStep: +maxJump.toFixed(2), mistakes: o.mistakes.map(m => m.split(' @')[0]) });
  }, kmh, s0);
  console.log('tap at 5 km/h (expect bump mistake, no teleport: maxStep < 1) =>', await run(5, 152));
  console.log('crash at 50 km/h (expect accident mistake, other car stops with hazards, no teleport) =>', await run(50, 120));
  console.log('wall (expect bounce, stays close, no reset) =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Hira Street');
    SDZ.place(e.id, 100, 'right', 1, 0); const x0 = SDZ.P.x, y0 = SDZ.P.y; SDZ.P.a += 1.2; let o; for (let t = 0; t < 3; t += 0.05) { SDZ.IN.gas = 0.6; o = SDZ.sim(0.05); } SDZ.IN.gas = 0;
    return JSON.stringify({ moved: +Math.hypot(SDZ.P.x - x0, SDZ.P.y - y0).toFixed(1), mistakes: o.mistakes.map(m => m.split(' @')[0]), state: o.state }); }));
  await b.close();
})();
