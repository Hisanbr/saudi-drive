// Free drive (Jeddah): loads, places the car, rules work, no checkpoint resets, lights cycle.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const p = await b.newPage(); await p.setViewport({width: 844, height: 390, isMobile: true, hasTouch: true});
  p.on('pageerror', e => console.log('PAGEERR '+e.message)); p.on('console', m => { if (m.type()==='error') console.log('ERR', m.text()); });
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,4000));
  console.log('boot', await p.evaluate(() => `free ${SDZ.NET.free} · ${SDZ.NET.nodes.length} nodes · ${SDZ.NET.edges.length} roads · ${Math.round(SDZ.NET.edges.reduce((a,e)=>a+e.len,0))} m`));
  const drive = (name, find, dl, dir, kmh, sec, at) => p.evaluate((find, dl, dir, kmh, sec, at) => {
    SDZ.start(); SDZ.setAuto(false); SDZ.P.belt = true;
    const e = eval(find); if (!e) return 'road not found';
    SDZ.place(e.id, at ?? e.len / 2, dl, dir, kmh);
    let o; for (let t = 0; t < sec; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < kmh ? 1 : 0; o = SDZ.sim(0.25); }
    SDZ.IN.gas = 0;
    return JSON.stringify({ road: e.name, lim: SDZ.NP.lim, fines: o.fines, mistakes: o.mistakes.map(m => m.split(' @')[0]), state: o.state });
  }, find, dl, dir, kmh, sec, at).then(r => console.log(name, '=>', r));
  const E = (name) => `SDZ.NET.edges.find(e => e.name === '${name}')`;
  await drive('avenue right lane at 60 (expect nothing)', E('Sari Street'), 'right', 1, 60, 4);
  await drive('avenue at 95 (expect speeding)', E('Sari Street'), 'right', 1, 95, 4);
  await drive('avenue across the median (expect line + wrong way)', E('Prince Sultan Road'), -3.5, 1, 50, 4);
  await drive('one-way Al-Rawdah St against the flow (expect wrong way)', "SDZ.NET.edges.find(e => e.oneway)", 1.75, -1, 25, 3);
  await drive('school zone at 45 (expect speeding in 30)', "SDZ.NET.edges.find(e => (e.def.zones||[]).some(z=>z.z==='school'))", 1.75, 1, 45, 4, 160);
  // run a STOP sign: Hira St into Prince Sultan Rd, straight across at 30, no checkpoint reset
  console.log('run STOP, straight across =>', await p.evaluate(() => {
    SDZ.start(); SDZ.setAuto(false); SDZ.P.belt = true;
    const e = SDZ.NET.edges.find(e => e.name === 'Hira Street' && e.n1.x === 160 && e.n1.y === 160);
    SDZ.place(e.id, e.len - 60, 1.75, 1, 30);
    let o; for (let t = 0; t < 12; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 30 ? 1 : 0; o = SDZ.sim(0.25); }
    return JSON.stringify({ fines: o.fines, on: SDZ.NP.e && SDZ.NP.e.name, x: Math.round(SDZ.P.x), state: o.state });
  }));
  const uturn = (at) => p.evaluate((at) => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'King Abdulaziz Road' && e.n0.def.id === 'n-800_-160');
    SDZ.place(e.id, at, 'inner', 1, 22); SDZ.P.ind = -1; let o, after = 0; for (let t = 0; t < 9 && after < 1.5; t += 0.1) { SDZ.IN.gas = SDZ.P.v*3.6 < 22 ? 1 : 0; SDZ.IN.left = Math.cos(SDZ.P.a - e.pts[0].a) > -0.97 ? 1 : 0; if (!SDZ.IN.left) after += 0.1; o = SDZ.sim(0.1); } SDZ.IN.left = 0; SDZ.IN.gas = 0;
    return JSON.stringify({fines: o.fines, mistakes: o.mistakes}); }, at);
  console.log('U-turn at a median opening (expect nothing) =>', await uturn(302));
  console.log('U-turn across the median (expect median fine) =>', await uturn(240));
  // lane discipline (Sari Street, 2 lanes each way): move one lane left with / without signal, and on the solid lines
  const lane = (at, sig) => p.evaluate((at, sig) => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Sari Street' && e.len > 250 && e.oneway === 0);
    SDZ.place(e.id, at, 'right', 1, 40); let o; for (let t = 0; t < 1; t += 0.25) { SDZ.IN.gas = 1; o = SDZ.sim(0.25); }
    if (sig) SDZ.P.ind = -1; o = SDZ.sim(0.5);
    const r = [Math.cos(SDZ.P.a), -Math.sin(SDZ.P.a)]; SDZ.P.x -= r[0] * 3.75; SDZ.P.y -= r[1] * 3.75;   // one lane to the left
    for (let t = 0; t < 1.5; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 40 ? 1 : 0; o = SDZ.sim(0.25); } SDZ.IN.gas = 0; SDZ.P.ind = 0;
    return JSON.stringify({ fines: o.fines, mistakes: o.mistakes.map(m => m.split(' @')[0]) }); }, at, sig);
  console.log('lane change, no signal (expect signal fine) =>', await lane(60, false));
  console.log('lane change with signal (expect nothing) =>', await lane(60, true));
  console.log('lane change on the solid lines (expect solid-line mistake) =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Sari Street' && e.len > 250 && e.oneway === 0);
    SDZ.place(e.id, e.len - 26, 'right', 1, 20); SDZ.P.ind = -1; let o = SDZ.sim(0.6); const r = [Math.cos(SDZ.P.a), -Math.sin(SDZ.P.a)]; SDZ.P.x -= r[0] * 3.75; SDZ.P.y -= r[1] * 3.75; o = SDZ.sim(0.5); SDZ.P.ind = 0;
    return JSON.stringify({ fines: o.fines, mistakes: o.mistakes.map(m => m.split(' @')[0]) }); }));
  // lights: high beam towards oncoming traffic at night = mistake; low beam = fine; hazard + flash don't count as turn signals
  const beam = (b) => p.evaluate((b) => { SDZ.start(); SDZ.P.belt = true; for (let k = 0; k < 3 && !document.body.classList.contains('night'); k++) document.querySelector('#mTime').click();
    const e = SDZ.NET.edges.find(e => e.name === 'Sari Street' && e.len > 250 && e.oneway === 0); SDZ.place(e.id, 20, 'right', 1, 40); SDZ.P.beam = b - 1; SDZ.toggleLights(); SDZ.tfPut(e.id, 170, -1, 0); SDZ.tfPut(e.id, 230, -1, 1);
    let o; for (let t = 0; t < 60; t += 0.5) { SDZ.IN.gas = SDZ.P.v * 3.6 < 45 ? 1 : 0; o = SDZ.sim(0.5); if (o.mistakes.some(m => /High beam/.test(m))) break; } SDZ.IN.gas = 0;
    const r = JSON.stringify({ beam: SDZ.P.beam, mistakes: o.mistakes.map(m => m.split(' @')[0]) }); document.querySelector('#mTime').click(); return r; }, b);
  console.log('night, high beam with oncoming cars (expect high-beam mistake) =>', await beam(2));
  console.log('night, low beam (expect nothing) =>', await beam(1));
  console.log('out of bounds -> back on the road =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.find(e => e.name === 'Sari Street');
    SDZ.place(e.id, 100, 'right', 1, 40); for (let t = 0; t < 3; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 60 ? 1 : 0; SDZ.sim(0.25); } SDZ.IN.gas = 0;
    SDZ.P.x = 9000; SDZ.P.y = 9000; SDZ.sim(0.1); return JSON.stringify({ x: Math.round(SDZ.P.x), y: Math.round(SDZ.P.y), road: SDZ.NP.e && SDZ.NP.e.name, fines: SDZ.RUN.fines.length }); }));
  console.log('turnaround route (Makkah Road east -> back west) =>', await p.evaluate(() => { const e = SDZ.NET.edges.find(e => e.name === 'Makkah Road');
    const items = SDZ.findRoute({ e, dir: 1, s: 300 }, { e, dir: -1, s: 1500 }); return items ? items.map(i => i.e ? i.e.name + (i.dir > 0 ? '→' : '←') : i.n.name).join(' | ') : 'none'; }));
  console.log('lights cycle =>', await p.evaluate(() => { const L = SDZ.NET.juncs.find(j => j.cycle); return L ? 'light junction ' + L.name : 'none'; }));
  // screenshot near the roundabout and the light junction
  await p.evaluate(() => { SDZ.start(); const e = SDZ.NET.edges.find(e => e.name === 'Prince Sultan Road' && e.n1.kind === 'ring'); SDZ.place(e.id, e.len - 45, 'right', 1, 0); SDZ.sim(0.1); });
  await new Promise(r=>setTimeout(r,2500)); await p.screenshot({path:'/tmp/free_ring.png'});
  await p.evaluate(() => { const e = SDZ.NET.edges.find(e => e.name === 'Sari Street' && e.n1.cycle); SDZ.place(e.id, e.len - 40, 'right', 1, 0); SDZ.sim(0.1); });
  await new Promise(r=>setTimeout(r,2500)); await p.screenshot({path:'/tmp/free_light.png'});
  await b.close();
})();
