// v0.39: engine starts off in P; brake + key starts it; brake needed to leave P; creep in D; pedal -> speed (sedan);
// rpm realistic (Camry ~1,900 at 100 km/h in top); engine off only in P.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); const errs = []; p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('http://localhost:8766/index.html#practice', {waitUntil:'load'});
  await p.evaluate(() => localStorage.setItem('sdz.settings', JSON.stringify({ car: 'sedan', tex: 'low' }))); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
  const r = await p.evaluate(() => {
    const o = {}, st = () => `${SDZ.P.engine ? 'on' : 'off'} ${SDZ.P.sel} ${(SDZ.P.v * 3.6).toFixed(1)} km/h`;
    SDZ.startCold(); o.atStart = st();
    SDZ.IN.gas = 1; SDZ.sim(2); SDZ.IN.gas = 0; o.gasWithEngineOff = st();
    SDZ.ignition(); SDZ.sim(1.2); o.keyWithoutBrake = st();
    SDZ.IN.brake = 1; SDZ.ignition(); SDZ.sim(1.2); o.keyWithBrake = st();
    SDZ.IN.brake = 0; SDZ.selectGear('D'); o.dWithoutBrake = st();
    SDZ.IN.brake = 1; SDZ.selectGear('D'); SDZ.sim(0.3); o.dWithBrake = st();
    SDZ.IN.brake = 0; SDZ.sim(6); o.creepNoGas = st();
    SDZ.IN.brake = 1; SDZ.sim(2); SDZ.IN.brake = 0;
    // pedal -> speed after 15 s (sedan)
    o.pedal = [0.15, 0.3, 0.5, 1].map(x => { SDZ.practiceStart(); Object.assign(SDZ.P, { engine: true, park: false, gear: 1, sel: 'D' }); SDZ.IN.gas = x; SDZ.sim(10); const v = Math.round(SDZ.P.v * 3.6); SDZ.IN.gas = 0; return `${x * 100}%→${v}`; }).join(' ');
    o.rpm100 = (() => { SDZ.practiceStart(); Object.assign(SDZ.P, { engine: true, park: false, gear: 1, sel: 'D' }); SDZ.P.v = 100 / 3.6; SDZ.IN.gas = 0.25; SDZ.sim(3); const r = Math.round(SDZ.SG.rpm); const g = SDZ.SG.gi; SDZ.IN.gas = 0; return `${Math.round(SDZ.P.v * 3.6)} km/h ${r} rpm gear ${g}`; })();
    SDZ.IN.brake = 1; SDZ.sim(4); SDZ.ignition(); o.offInD = st(); SDZ.selectGear('P'); SDZ.ignition(); o.offInP = st(); SDZ.IN.brake = 0;
    return o; });
  console.log(JSON.stringify(r, null, 1)); console.log(errs.length ? errs.join('\n') : 'no page errors'); await b.close();
})();
