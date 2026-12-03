// v0.36 city: free drive starts at the palace; landmarks built; map opens; GPS to a place + arrival; food delivery
// (pickup -> address -> stars); hitchhiker (signal + stop next to them -> ride -> drop-off); garage opens at home.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const p = await b.newPage();
  await p.emulate({viewport:{width:844,height:390,deviceScaleFactor:1,isMobile:true,hasTouch:true,isLandscape:true},userAgent:'Mozilla/5.0 (Linux; Android 13) Mobile'});
  const errs = []; p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'});
  await p.evaluate(()=>{ localStorage.setItem('sdz.settings', JSON.stringify({tex:'low', quality:'1'})); localStorage.setItem('sdz.mode','free'); });
  await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
  // helper: put the car just before a spot on its road, then roll to it and stop
  const arrive = `(t, ind = 0) => { const e = SDZ.NET.edges[t.e]; SDZ.place(t.e, t.s - t.dir * 10, 'right', t.dir, 15); SDZ.P.ind = ind; for (let i = 0; i < 80; i++) { const d = (t.s - SDZ.NP.s) * t.dir; SDZ.IN.gas = d > 6 && SDZ.P.v < 4 ? 0.3 : 0; SDZ.IN.brake = d <= 6 ? 0.6 : 0; SDZ.sim(0.1); } SDZ.IN.brake = 0; SDZ.sim(0.5); }`;
  console.log('start at the palace =>', await p.evaluate(() => { SDZ.start(); SDZ.P.belt = true; return JSON.stringify({ road: SDZ.NP.e && SDZ.NP.e.name, landmarks: SDZ.city.LANDMARKS.map(L => L.pl.id + (L.mesh ? ':built' : ':-')) }); }));
  console.log('GPS to Al-Habib Press + arrival =>', await p.evaluate((A) => { const arrive = eval(A); const pl = SDZ.places().find(q => q.id === 'alhabib'); const t = SDZ.spot(pl.road);
    SDZ.city.navGo({ e: SDZ.NET.edges[t.e], dir: t.dir, s: t.s }, 'Go to ' + pl.name); const len = Math.round(SDZ.RT.total); arrive(t); return JSON.stringify({ route: len, gps: document.getElementById('gpsT').textContent, navOn: SDZ.city.NAV.on }); }, arrive));
  console.log('food delivery =>', await p.evaluate((A) => { const arrive = eval(A); const C = SDZ.city; C.startDelivery(); const t0 = C.NAV.t;
    arrive({ e: t0.e.id, dir: t0.dir, s: t0.s }); const d = C.JOBS.del, a = d.addr, addr = C.addrOf(a);
    arrive({ e: a.e.id, dir: a.dir, s: a.s }); const out = { stage1: d.stage, addr, done: C.JOBS.count, stars: C.JOBS.stars, next: C.JOBS.del && C.JOBS.del.stage }; C.stopJobs(); return JSON.stringify(out); }, arrive));
  console.log('hitchhiker (signal right, stop next to them) =>', await p.evaluate((A) => { const arrive = eval(A); const C = SDZ.city; const e = SDZ.NET.edges.find(e => e.name === 'Hira Street');
    SDZ.place(e.id, 40, 'right', 1, 30); SDZ.sim(0.5); C.hitchSpawn(); const h = C.JOBS.hp; if (!h) return 'no spawn';
    arrive({ e: h.e.id, dir: h.dir, s: h.s }, 1); SDZ.P.ind = 0; const ride = h.stage, a = h.addr; const m0 = SDZ.RUN.mistakes.length;
    arrive({ e: a.e.id, dir: a.dir, s: a.s }); return JSON.stringify({ ride, mistakesAtPickup: SDZ.RUN.mistakes.filter(m => /signalling/.test(m.en)).length, done: C.JOBS.count, hp: !!C.JOBS.hp }); }, arrive));
  console.log('garage at home =>', await p.evaluate(() => { const e = SDZ.NET.edges.find(e => e.name === 'Palace Drive'); const toEnd = e.n1.kind === 'end' ? 1 : -1;
    SDZ.place(e.id, toEnd > 0 ? e.len - 40 : 40, 'right', toEnd, 10); for (let i = 0; i < 60; i++) { SDZ.IN.brake = 0; SDZ.IN.gas = SDZ.P.v < 6 ? 0.4 : 0; const st = SDZ.sim(0.1); if (st.state !== 'play') break; const left = toEnd > 0 ? e.len - SDZ.NP.s : SDZ.NP.s; if (left < 20) { SDZ.IN.gas = 0; SDZ.IN.brake = 1; } }
    SDZ.sim(2); return document.body.dataset.state; }));
  await p.evaluate(() => { document.body.dataset.state = 'play'; SDZ.start(); SDZ.city.openMap(); });
  await new Promise(r => setTimeout(r, 600)); await p.screenshot({ path: '/tmp/city_map.png' });
  console.log(errs.join('\n') || 'no page errors'); await b.close();
})();
