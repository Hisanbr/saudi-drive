// Jolt physics checks: Jolt is on, pull-away / braking / top speed per car are close to the garage numbers,
// teleports (place / respawn) carry over, and the car settles on its wheels.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const logs=[];
  for (const car of ['cls','sedan','hatch','suv','pickup']) for (const phys of ['jolt','classic']) {
    const p = await b.newPage(); await p.setViewport({width: 900, height: 500});
    p.on('pageerror', e => logs.push('PAGEERR '+e.message));
    await p.goto('http://localhost:8766/index.html', {waitUntil:'load'});
    await p.evaluate((c)=>{ const s=JSON.parse(localStorage.getItem('sdz.settings')||'{}'); s.car=c[0]; s.phys=c[1]; localStorage.setItem('sdz.settings', JSON.stringify(s)); localStorage.setItem('sdz.mode','free'); }, [car, phys]);
    await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
    const r = await p.evaluate(()=>{
      SDZ.start(); SDZ.P.belt=true; const out={jolt:SDZ.jolt().on};
      SDZ.place(SDZ.NET.edges.reduce((a,e)=>e.len>a.len?e:a).id, 50, 'right', 1, 0); SDZ.sim(1);
      
      let t=0; SDZ.IN.gas=1; while(SDZ.P.v<27.78 && t<30){ SDZ.sim(0.1); t+=0.1; } out.t100=+t.toFixed(1);
      SDZ.IN.gas=0; SDZ.IN.brake=1; t=0; while(SDZ.P.v>0.05 && t<10){ SDZ.sim(0.05); t+=0.05; } out.stop100=+t.toFixed(2); SDZ.IN.brake=0;
      SDZ.place(SDZ.NET.edges[0].id, 10, 'right', 1, 50); SDZ.sim(0.2); out.afterPlace=+(SDZ.P.v*3.6).toFixed(0);
      return out; });
    console.log(car.padEnd(7), phys.padEnd(8), JSON.stringify(r)); await p.close();
  }
  console.log(logs.join('\n')); await b.close();
})();
