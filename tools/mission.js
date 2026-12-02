const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const p = await b.newPage(); await p.setViewport({width: 1100, height: 620});
  const logs=[]; p.on('console', m => { if (m.type()==='error'||m.type()==='warning') logs.push(m.type()+': '+m.text()); }); p.on('pageerror', e => logs.push('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,4000));
  console.log('boot', await p.evaluate(()=>document.getElementById('bootMsg').textContent+' | state '+document.body.dataset.state+' | R '+(window.SDZ? SDZ.RT.R.length+' total '+SDZ.RT.total.toFixed(0):'none')));
  await p.screenshot({path:'/tmp/sdz_g_menu.png'});
  const mode=process.argv[2];
  if (mode==='run') {
    await p.evaluate(()=>{SDZ.start(); SDZ.setAuto(true);});
    for (let k=0;k<60;k++){ const r = await p.evaluate(()=>SDZ.sim(10)); console.log(k, JSON.stringify(r)); if (r.state!=='play') break; }
  }
  if (mode==='shots') {
    await p.evaluate(()=>{SDZ.start(); SDZ.setAuto(true);});
    const pts = JSON.parse(process.argv[3]||'[0]'); const cam=process.argv[4];
    if (cam) await p.evaluate(()=>document.getElementById('camBtn').dispatchEvent(new PointerEvent('pointerdown')));
    let t0=0;
    for (const t of pts) { await p.evaluate((d)=>SDZ.sim(d), t-t0); t0=t; await new Promise(r=>setTimeout(r,1800)); await p.screenshot({path:`/tmp/sdz_g_${cam||''}${t}.png`}); }
  }
  console.log(logs.slice(0,20).join('\n'));
  await b.close();
})();
