// v0.37 desert highway: limits step one at a time (incl. no limit), autopilot cruises the no-limit stretch without fines,
// traffic fills the highway and changes lanes, and the highway rules: overtaking on the right (fine), dawdling in the
// left lanes (mistake), tailgating (mistake).
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR ' + e.message));
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await p.evaluate(()=>{ localStorage.setItem('sdz.settings', JSON.stringify({tex:'low'})); }); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
  const H = `SDZ.NET.edges.find(e => e.name === 'Desert Highway')`;
  console.log('limits along the highway =>', await p.evaluate((H) => { const e = eval(H); const seq = []; e.lim.forEach((l) => { if (seq[seq.length - 1] !== l) seq.push(l); }); return JSON.stringify({ km: (e.len / 1000).toFixed(1), seq }); }, H));
  console.log('autopilot on the no-limit stretch (expect no fines, ~130 km/h) =>', await p.evaluate((H) => { SDZ.start(); SDZ.P.belt = true; const e = eval(H); SDZ.place(e.id, 4600, 'right', 1, 120);
    SDZ.TF.cars.forEach(c => c.reset()); SDZ.city.navGo({ e, dir: 1, s: 11800 }, 'Highway test', 'place'); SDZ.setAuto(true); let o, vmax = 0; for (let t = 0; t < 40; t += 1) { o = SDZ.sim(1); vmax = Math.max(vmax, SDZ.P.v * 3.6); } SDZ.setAuto(false);
    return JSON.stringify({ fines: o.fines, vmax: Math.round(vmax), lim: SDZ.NP.lim }); }, H));
  console.log('highway traffic (cars around you, lane changes) =>', await p.evaluate((H) => { SDZ.start(); SDZ.P.belt = true; const e = eval(H); SDZ.place(e.id, 1500, 'right', 1, 100);
    let ch = 0; const kPrev = new Map(); for (let t = 0; t < 60; t += 0.5) { SDZ.IN.gas = SDZ.P.v * 3.6 < 110 ? 0.6 : 0; SDZ.sim(0.5); SDZ.TF.cars.forEach(c => { if (c.active && c.e === e) { if (kPrev.has(c) && kPrev.get(c) !== c.k) ch++; kPrev.set(c, c.k); } }); }
    SDZ.IN.gas = 0; return JSON.stringify({ onHighway: SDZ.TF.cars.filter(c => c.active && c.e === e).length, laneChanges: ch }); }, H));
  const lane = (k) => `(e) => e.pts[0].off - 3.75 * ${k}`;
  console.log('overtake on the right (expect fine) =>', await p.evaluate((H) => { SDZ.start(); SDZ.P.belt = true; const e = eval(H); SDZ.TF.cars.forEach(c => c.reset());
    const c = SDZ.tfPut(e.id, 1340, 1, 2); c.v = 16; c.v0 = 0.45; SDZ.place(e.id, 1300, e.pts[0].off, 1, 100);
    for (let t = 0; t < 8; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 100 ? 0.5 : 0; SDZ.sim(0.25); } SDZ.IN.gas = 0; return JSON.stringify(SDZ.RUN.fines.map(f => f.en)); }, H));
  console.log('left lane, right lanes free (expect keep-right mistake) =>', await p.evaluate((H) => { SDZ.start(); SDZ.P.belt = true; const e = eval(H); SDZ.TF.cars.forEach(c => c.reset());
    SDZ.place(e.id, 1200, e.pts[0].off - 3.75 * 3, 1, 100); let o; for (let t = 0; t < 26; t += 0.5) { SDZ.TF.cars.forEach(c => c.reset()); SDZ.IN.gas = SDZ.P.v * 3.6 < 100 ? 0.5 : 0; o = SDZ.sim(0.5); } SDZ.IN.gas = 0; return JSON.stringify(o.mistakes.map(m => m.split(' @')[0])); }, H));
  console.log('tailgating (expect too-close mistake) =>', await p.evaluate((H) => { SDZ.start(); SDZ.P.belt = true; const e = eval(H); SDZ.TF.cars.forEach(c => c.reset());
    const c = SDZ.tfPut(e.id, 1214, 1, 0); c.v = 25; c.v0 = 0.75; SDZ.place(e.id, 1200, e.pts[0].off, 1, 90); let o; const all = new Set(); SDZ.T.tail = 0; [...SDZ.RUN.done].forEach(k => /^tg/.test(k) && SDZ.RUN.done.delete(k));
    for (let t = 0; t < 10; t += 0.1) { const d = (c.s - SDZ.NP.s), dv = SDZ.P.v - c.v; SDZ.IN.gas = d > 10 && dv < 2 ? 0.5 : 0; SDZ.IN.brake = d < 9 && dv > -1 ? 0.3 : 0; o = SDZ.sim(0.1); o.mistakes.forEach(m => all.add(m.split(' @')[0])); } SDZ.IN.gas = SDZ.IN.brake = 0; return JSON.stringify([...all]); }, H));
  await b.close();
})();
