const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const p = await b.newPage(); await p.emulate({viewport:{width:844,height:390,deviceScaleFactor:1,isMobile:true,hasTouch:true,isLandscape:true},userAgent:'Mozilla/5.0 (Linux; Android 13) Mobile'});
  p.on('pageerror', e => console.log('PAGEERR '+e.message)); p.on('console', m => { if (m.type()==='error') console.log('ERR', m.text().slice(0,200)); });
  await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await p.evaluate(()=>{ localStorage.setItem('sdz.settings', JSON.stringify({cam:'chase', quality: '1', night: true, car: 'suv', color: 3})); });
  await p.goto('about:blank'); await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3500));
  await p.evaluate(()=>{ SDZ.start(); const e = SDZ.NET.edges.find(e => e.name === 'Sari Street'); SDZ.place(e.id, 100, 'right', 1, 0); SDZ.setAuto(true); SDZ.sim(0.5); SDZ.setAuto(false); }); await new Promise(r=>setTimeout(r,7000)); await p.screenshot({path:`/tmp/night.png`});
  await b.close();
})();
