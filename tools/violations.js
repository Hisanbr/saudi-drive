const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); await p.setViewport({width: 800, height: 450});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  const run = async (name, skips, belt=true, sec=500) => {
    const r = await p.evaluate((skips,belt,sec)=>{ SDZ.start(); SDZ.AP.skip=new Set(skips); SDZ.setAuto(true); if(!belt) SDZ.P.belt=false; let out; for(let t=0;t<sec;t+=20){ out=SDZ.sim(20); if(out.state!=='play') break;} return out; }, skips, belt, sec);
    console.log(name, '=>', JSON.stringify({fines:r.fines, mistakes:r.mistakes, state:r.state}));
  };
  await run('no belt', [], false, 40);
  await run('skip stop+light+ring+ped+sig', ['stop','light','ring','ped','sig'], true, 120);
  await run('speeding', ['speed'], true, 200);
  // wrong turn tests: jump to checkpoint before no-left junction and steer left manually
  const wt = await p.evaluate(()=>{ SDZ.start(); SDZ.setAuto(false); SDZ.P.belt=true;
     const J=SDZ.RT.juncs[2]; const cpi=SDZ.RT.cps.findIndex(c=>c>=J.s0-50); SDZ.respawn(cpi-0); 
     SDZ.IN.gas=1; let o, a0=null, done=false; for(let t=0;t<12;t+=0.25){ o=SDZ.sim(0.25); if(SDZ.P.s>J.s0-1 && a0===null) a0=SDZ.P.a; if (a0!==null && Math.cos(SDZ.P.a-a0) < 0.15) done=true; SDZ.IN.left = a0!==null && !done ? 1 : 0; if (SDZ.P.v*3.6>30) SDZ.IN.gas=0; else SDZ.IN.gas=1; }
     SDZ.IN.left=0; SDZ.IN.gas=0; return o; });
  console.log('left at no-left junction =>', JSON.stringify(wt));
  const ne = await p.evaluate(()=>{ SDZ.start(); SDZ.setAuto(false); SDZ.P.belt=true;
     const J=SDZ.RT.juncs[1]; const cpi=SDZ.RT.cps.findIndex(c=>c>=J.s0-50); SDZ.respawn(cpi);
     let o; for(let t=0;t<30;t+=0.5){ SDZ.IN.gas = SDZ.P.v*3.6<25?1:0; o=SDZ.sim(0.5);} SDZ.IN.gas=0; return o; });
  console.log('straight into no-entry at lights =>', JSON.stringify(ne));
  // give way at the STOP junction (turn right): a car from the RIGHT is in the far lane -> no fine; from the LEFT -> fine
  const gw = (dir) => p.evaluate((dir) => { SDZ.start(); SDZ.AP.skip = new Set(['gw']); SDZ.setAuto(true);
     const J = SDZ.RT.juncs[0]; let o;
     for (let t = 0; t < 60 && !(SDZ.P.s > J.stopS - 8 && SDZ.P.s < J.s0 && SDZ.P.v < 0.3); t += 0.02) o = SDZ.sim(0.02);   // autopilot stops at the line
     SDZ.setAuto(false); SDZ.IN.brake = 1; for (let t = 0; t < 1; t += 0.1) o = SDZ.sim(0.1); SDZ.IN.brake = 0; SDZ.setAuto(true);
     const c = SDZ.AG.find(a => a.role === 'cross' && a.J === J); SDZ.AG.filter(a => a.role === 'cross').forEach(a => { a.active = false; });
     J.spawnT = 99; c.active = true; c.dir = dir; c.p = -14; c.v = 10;
     for (let t = 0; t < 6; t += 0.1) o = SDZ.sim(0.1);
     SDZ.AP.skip = new Set(); return JSON.stringify(o.fines.filter(f => /give way/.test(f))) + ' cars ' + SDZ.AG.filter(a => a.role === 'cross' && a.active).map(a => a.dir + '@' + a.p.toFixed(0)).join(','); }, dir);
  console.log('STOP, turn right, car from the right (expect none) =>', await gw(-1));
  console.log('STOP, turn right, car from the left (expect give-way fine) =>', await gw(1));
  await b.close();
})();
