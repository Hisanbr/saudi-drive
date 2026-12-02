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
  await b.close();
})();
