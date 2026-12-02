// Network traffic (Jeddah): cars drive around for 3 minutes without getting stuck; numbers stay sane.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  console.log(await p.evaluate(() => {
    SDZ.start(); SDZ.P.belt = true;
    const active = () => SDZ.TF.cars.filter(c => c.active);
    const out = [];
    let moved = 0, samples = 0, stuck = 0, nan = 0;
    const last = new Map();
    for (let t = 0; t < 180; t += 1) {
      SDZ.sim(1);
      for (const c of active()) {
        if (!isFinite(c.x) || !isFinite(c.v)) nan++;
        samples++; if (c.v > 2) moved++;
        const L = last.get(c) || { x: c.x, y: c.y, t: 0 };
        if (Math.hypot(c.x - L.x, c.y - L.y) < 1) L.t++; else { L.x = c.x; L.y = c.y; L.t = 0; }
        last.set(c, L); if (L.t === 60 && Math.hypot(c.x - SDZ.P.x, c.y - SDZ.P.y) > 120) stuck++;   // queues behind the parked player don't count
      }
    }
    return `cars ${active().length}/${SDZ.TF.max}, moving ${(100 * moved / samples).toFixed(0)}% of the time, stuck >60 s: ${stuck}, NaN: ${nan}, player fines ${JSON.stringify(SDZ.RUN.fines.map(f => f.en))}`;
  }));
  // blocking a green light: the car behind honks; at red it waits quietly
  console.log('honk test =>', await p.evaluate(() => {
    SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Sari Street' && e.n1.cycle);
    SDZ.place(e.id, e.len - 14, 'right', 1, 0);
    SDZ.TF.cars.forEach(c => c.reset()); const c = SDZ.TF.cars[0];
    Object.assign(c, { active: true, e, dir: 1, k: 0, s: e.len - 40, mode: 'edge', nx: null, v: 0, v0: 0.85, stopped: false, stopT: 0 }); c.mesh.visible = true;
    SDZ.TF.honks = 0; SDZ.IN.brake = 1; let green = 0, red = 0;
    const st = () => { const n = e.n1; const ns = Math.abs(Math.sin(e.pts[e.pts.length - 1].a)) < 0.7, t = (SDZ.RUN.t + n.nid * 7 + (ns ? 0 : 16)) % 32; return t < 12 ? 'g' : t < 15 ? 'a' : 'r'; };
    for (let t = 0; t < 40; t += 0.25) { const h0 = SDZ.TF.honks; SDZ.sim(0.25); if (SDZ.TF.honks > h0) { if (st() === 'g') green++; else red++; } }
    SDZ.IN.brake = 0; return `honks on green: ${green}, on red: ${red}, gap kept: ${(Math.hypot(c.x - SDZ.P.x, c.y - SDZ.P.y)).toFixed(1)} m`; }));
  await b.close();
})();
