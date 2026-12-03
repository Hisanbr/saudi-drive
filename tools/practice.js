// v0.38 practice ground + controls: start in the lot, no traffic, no sand drag on the lot, braking box, cones,
// side panel; gas curve; brake beats gas; gentle gas shifts early (quiet engine at low speed).
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--autoplay-policy=no-user-gesture-required']});
  const p = await b.newPage(); await p.setViewport({width: 844, height: 390});
  const errs = []; p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('http://localhost:8766/index.html#practice', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
  const r = await p.evaluate(async () => {
    const out = {}; SDZ.start();
    out.start = { x: Math.round(SDZ.P.x), y: Math.round(SDZ.P.y), inLot: SDZ.practiceIn(SDZ.P.x, SDZ.P.y), traffic: SDZ.TF.cars.filter(c => c.active).length };
    // gas curve: bottom 20 % gentle
    out.gasCurve = [0.1, 0.2, 0.5, 0.75, 1].map(x => SDZ.GAS_CURVE(x).toFixed(2)).join(' ');
    // drive the straight at ~60, brake to stop near the box
    SDZ.IN.gas = 0.7; for (let i = 0; i < 60 && SDZ.P.v * 3.6 < 60; i++) SDZ.sim(0.25);
    out.v60 = Math.round(SDZ.P.v * 3.6) + ' km/h at x ' + Math.round(SDZ.P.x);
    SDZ.IN.gas = 0.6; SDZ.IN.brake = 1; SDZ.sim(0.5); out.brakeBeatsGas = (SDZ.P.v * 3.6).toFixed(0) + ' km/h after 0.5 s gas+brake';
    SDZ.IN.gas = 0; for (let i = 0; i < 40 && SDZ.P.v > 0.05; i++) SDZ.sim(0.25); SDZ.IN.brake = 0; SDZ.sim(0.5);
    out.stopped = { x: Math.round(SDZ.P.x), fines: SDZ.RUN.fines.length, toasts: [...document.querySelectorAll('.toast b')].map(t => t.textContent).slice(-3) };
    // braking box: put the car so it stops in the box
    SDZ.practiceStart(); SDZ.P.x = 2400; SDZ.P.v = 70 / 3.6; SDZ.sim(0.1); const bx = 2443 - SDZ.CAR.len / 2;
    for (let i = 0; i < 400 && SDZ.P.v > 0.05; i++) { const front = SDZ.P.x + SDZ.CAR.len / 2, need = SDZ.P.v * SDZ.P.v / (2 * Math.max(0.5, 2443 - front)); SDZ.IN.brake = Math.min(1, need / 9); SDZ.IN.gas = 0; SDZ.sim(0.05); }
    SDZ.IN.brake = 0; SDZ.sim(0.3); out.box = { front: (SDZ.P.x + SDZ.CAR.len / 2).toFixed(1), toasts: [...document.querySelectorAll('.toast b')].map(t => t.textContent).slice(-2), good: SDZ.RUN.good };
    // slalom: drive straight through the cone line -> cones go down
    SDZ.practiceStart(); SDZ.P.x = 2070; SDZ.P.y = -1135; SDZ.P.v = 20 / 3.6; SDZ.IN.gas = 0.3; SDZ.sim(6); SDZ.IN.gas = 0;
    out.cones = SDZ.PRACT.cones.filter(c => c.down).length;
    out.panel = ['pkWheel', 'pkRad', 'pkSpd'].map(id => document.getElementById(id).textContent).join(' | ');
    // steering on the lot: full lock at walking pace -> turn radius shown
    SDZ.practiceStart(); SDZ.WHL.id = 99; SDZ.WHL.v = 1; SDZ.IN.gas = 0.15; SDZ.sim(3); SDZ.IN.gas = 0; SDZ.WHL.id = null; out.lockRadius = document.getElementById('pkRad').textContent + ' at ' + Math.round(SDZ.P.v * 3.6) + ' km/h, still in lot: ' + SDZ.practiceIn(SDZ.P.x, SDZ.P.y);
    SDZ.WHL.v = 0;
    return out; });
  console.log(JSON.stringify(r, null, 1));
  // engine: gentle gas at ~16 km/h should be a quiet low rpm (v0.38 early shifts); flat out climbs high
  const e = await p.evaluate(async () => { SDZ.practiceStart(); const fr = async (n) => { for (let i = 0; i < n; i++) await new Promise(r => requestAnimationFrame(r)); };
    SDZ.IN.gas = 0.3; for (let i = 0; i < 40 && SDZ.P.v * 3.6 < 16; i++) { SDZ.sim(0.25); await fr(2); } await fr(30); const gentle = Object.assign({ kmh: Math.round(SDZ.P.v * 3.6) }, SDZ.sound()); SDZ.IN.gas = 0;
    SDZ.practiceStart(); SDZ.IN.gas = 1; for (let i = 0; i < 40 && SDZ.P.v * 3.6 < 16; i++) { SDZ.sim(0.1); await fr(2); } await fr(10); const hard = SDZ.sound(); SDZ.IN.gas = 0;
    return { gentle16: gentle && gentle.rpm + ' rpm gear ' + gentle.gi + ' at ' + gentle.kmh, flatOut16: hard && hard.rpm + ' rpm gear ' + hard.gi }; });
  console.log('engine at 16 km/h (expect gentle < 2600 rpm, flat out higher):', JSON.stringify(e));
  await p.evaluate(() => { SDZ.practiceStart(); SDZ.WHL.v = 0.4; SDZ.IN.gas = 0.4; SDZ.sim(4); SDZ.IN.gas = 0; });
  await new Promise(r=>setTimeout(r,600)); await p.screenshot({path: '/tmp/practice.png'});
  console.log(errs.length ? errs.join('\n') : 'no page errors');
  await b.close();
})();
