// v0.34: hero car (detailed model, 4 wheel pivots) for the CLS and the Colorado; engine sound v2 follows the car
// (recordings loaded, rpm rises with speed and drops at gear changes, turbo boost builds, limiter when stuck).
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist','--autoplay-policy=no-user-gesture-required']});
  const logs = [];
  for (const car of ['cls', 'pickup', 'sedan']) {
    const p = await b.newPage(); await p.setViewport({width: 844, height: 390});
    p.on('pageerror', e => logs.push('PAGEERR ' + e.message));
    await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'});
    await p.evaluate((c)=>{ localStorage.setItem('sdz.settings', JSON.stringify({car:c, tex:'low'})); localStorage.setItem('sdz.mode','free'); }, car);
    await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
    const r = await p.evaluate(async ()=>{
      SDZ.start(); SDZ.P.belt = true; const e = SDZ.NET.edges.reduce((a,e)=>e.len>a.len?e:a); SDZ.place(e.id, 50, 'right', 1, 0);
      const out = { hero: SDZ.hero() }; const wait = (ms) => new Promise(r=>setTimeout(r,ms));
      const frames = async (n) => { for (let i=0;i<n;i++) await new Promise(r=>requestAnimationFrame(r)); };
      await frames(20); await wait(1500); await frames(10); out.idle = SDZ.sound();
      SDZ.IN.gas = 1; const rpms = []; for (let i=0;i<14;i++){ SDZ.sim(0.5); await frames(8); const s = SDZ.sound(); rpms.push(s ? s.rpm + '/' + s.gi : '-'); }
      out.accel = rpms.join(' '); out.boost = (SDZ.sound()||{}).boost;
      SDZ.IN.gas = 0; SDZ.IN.brake = 1; SDZ.sim(4); SDZ.IN.brake = 0;
      SDZ.IN.gas = 1; SDZ.IN.brake = 1; SDZ.sim(1); await frames(40); out.limiterWithBrake = (SDZ.sound()||{}).lim; // v0.38: brake beats gas, so expect false SDZ.IN.gas = 0; SDZ.IN.brake = 0;
      return out; });
    console.log(car, JSON.stringify(r)); await p.close();
  }
  console.log(logs.join('\n')); await b.close();
})();
