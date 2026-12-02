// Every Jeddah mission on autopilot must finish with SAR 0 and no mistakes; plus a wrong turn must re-route (no checkpoint).
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  for (const dt of [1 / 60, 1 / 47]) for (let i = 0; i < 9; i++) {   // two step sizes = two different traffic situations
    await p.goto('about:blank'); await p.goto(`http://localhost:8766/index.html#jm:${i}`, {waitUntil:'load'}); await new Promise(r=>setTimeout(r,2500));
    const r = await p.evaluate((DT) => { if (!window.SDZ || !SDZ.JM) return null; SDZ.start(); SDZ.setAuto(true); let o; for (let t = 0; t < 900; t += 10) { o = SDZ.sim(10, DT); if (o.state !== 'play') break; }
      return { name: SDZ.JM.name, route: Math.round(SDZ.RT.total) + ' m, ' + SDZ.RT.mans.map(m => m.kind === 'turn' ? m.dir : m.kind === 'ring' ? 'ring' + m.exit : 'P').join(' '), state: o.state, fines: o.fines, mistakes: o.mistakes }; }, dt);
    if (!r) break;
    console.log(`mission ${i} (step 1/${Math.round(1 / dt)}):`, JSON.stringify(r));
  }
  // taxi shift and delivery run on autopilot: every job reached, no fines, comfort kept
  for (const m of ['taxi', 'delivery']) {
    await p.goto('about:blank'); await p.goto(`http://localhost:8766/index.html#${m}`, {waitUntil:'load'}); await new Promise(r=>setTimeout(r,2500));
    console.log(m, '(autopilot; jobs must progress, no fines) =>', await p.evaluate(() => { SDZ.start(); SDZ.setAuto(true); let o; for (let t = 0; t < 1500; t += 10) { o = SDZ.sim(10); if (o.state !== 'play') break; }
      return JSON.stringify({ state: o.state, jobs: SDZ.JOB.done, fines: o.fines }); }));
  }
  // wrong turn: in mission 0 drive straight past the first turn -> GPS re-routes, still a mission, no reset
  await p.goto('about:blank'); await p.goto('http://localhost:8766/index.html#jm:0', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,2500));
  console.log('reroute =>', await p.evaluate(() => { SDZ.start(); SDZ.setAuto(false); SDZ.P.belt = true; const t0 = SDZ.RT.total, first = SDZ.RT.mans[0];
    let o; for (let t = 0; t < 40; t += 0.25) { SDZ.IN.gas = SDZ.P.v * 3.6 < 30 ? 1 : 0; o = SDZ.sim(0.25); }
    SDZ.IN.gas = 0; return JSON.stringify({ firstTurn: first.kind + (first.dir || ''), before: Math.round(t0), after: Math.round(SDZ.RT.total), onRoute: SDZ.P.loc.dist.toFixed(1), state: o.state }); }));
  await b.close();
})();
