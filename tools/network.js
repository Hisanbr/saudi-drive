// Road-network checks: rules work on any road and in either direction (not only along the mission route).
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  console.log('network', await p.evaluate(() => { const N = SDZ.NET; return `${N.nodes.length} nodes, ${N.edges.length} roads (${N.edges.filter(e=>e.route).length} on the route), ${N.juncs.length} junctions, ${N.rings.length} roundabouts`; }));
  // drive on a road: find it, place the car, hold a speed, optional steering; report fines/mistakes
  const drive = (name, find, dl, dir, kmh, sec, steer=0) => p.evaluate((find, dl, dir, kmh, sec, steer) => {
    SDZ.start(); SDZ.setAuto(false); SDZ.P.belt = true;
    const e = eval(find); if (!e) return 'road not found';
    const at = SDZ.place(e.id, e.len / 2 + (e.at || 0), dl, dir, kmh);
    let o; for (let t = 0; t < sec; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < kmh ? 1 : 0; SDZ.IN.left = steer < 0 ? 1 : 0; SDZ.IN.right = steer > 0 ? 1 : 0; o = SDZ.sim(0.25); }
    SDZ.IN.gas = SDZ.IN.left = SDZ.IN.right = 0;
    return JSON.stringify({ road: at, fines: o.fines, mistakes: o.mistakes.map(m => m.split(' @')[0]) });
  }, find, dl, dir, kmh, sec, steer).then(r => console.log(name, '=>', r));
  const side = "SDZ.NET.edges.find(e => e.rule === 'legal')";
  const oneway = "SDZ.NET.edges.find(e => e.rule === 'noentry')";
  const routeCity = "SDZ.NET.edges.find(e => e.route && e.pts.some(q => q.name === 'Destination street'))";
  const hwy = "SDZ.NET.edges.find(e => e.route && e.pts.some(q => q.name === 'Camel country'))";
  await drive('side road, right lane, both ways (expect nothing)', side, 1.75, 1, 25, 3);
  await drive('side road, right lane, other way (expect nothing)', side, 1.75, -1, 25, 3);
  await drive('side road, too fast (expect speeding)', side, 1.75, 1, 75, 3);
  await drive('two-way road on the wrong side (expect keep right + wrong way)', routeCity, -1.75, 1, 25, 7);
  await drive('route road driven backwards in its right lane (expect nothing)', routeCity, 1.75, -1, 25, 4);
  await drive('highway, opposite carriageway (expect wrong way)', hwy, -5.25, 1, 60, 3);
  await drive('one-way side road against the flow (expect wrong way)', oneway, 1.75, 1, 20, 2);
  // U-turn in the no-U-turn zone on the Avenue
  console.log('U-turn in no-U-turn zone (expect the U-turn ban; a pavement fine too is fine: a real turning circle does not fit this street in one go) =>', await p.evaluate(() => {
    SDZ.start(); SDZ.setAuto(false); SDZ.P.belt = true;
    const e = SDZ.NET.edges.find(e => e.route && e.pts.some(q => q.name === 'Avenue'));
    const q = e.pts.find(q => q.name === 'Avenue'); SDZ.place(e.id, q.s + 60, 1.75, 1, 12);
    let o; for (let t = 0; t < 8; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 12 ? 1 : 0; SDZ.IN.left = 1; o = SDZ.sim(0.25); }
    SDZ.IN.gas = SDZ.IN.left = 0; return JSON.stringify(o.fines);
  }));
  await b.close();
})();
