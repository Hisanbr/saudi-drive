const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage();
  await p.emulate({viewport:{width:844,height:390,deviceScaleFactor:1,isMobile:true,hasTouch:true,isLandscape:true},userAgent:'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Mobile Safari/537.36'});
  p.on('console', m=>{ if(m.text().startsWith('DBG')) console.log(m.text()); }); p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await p.evaluate(()=>{localStorage.clear(); localStorage.setItem('sdz.settings', JSON.stringify({ctl:'buttons'}));}); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  await p.evaluate(()=>{SDZ.start(); SDZ.P.belt=true;});
  const rect = async id => p.evaluate(id=>{const r=document.querySelector(id).getBoundingClientRect(); return {x:r.left,y:r.top,w:r.width,h:r.height};}, id);
  const g = await rect('#tGas'), br = await rect('#tBrake'), L = await rect('#tLeft'), R = await rect('#tRight');
  // touch just OUTSIDE the gas button (20px to the left)
  const cdp = await p.target().createCDPSession();
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', {type, touchPoints: pts});
  await touch('touchStart', [{x:g.x+g.w/2, y:g.y+g.h/2, id:1}]);
  await new Promise(r=>setTimeout(r,1500));
  const v1 = await p.evaluate(()=>[SDZ.IN.gas, SDZ.P.v*3.6]);
  // progressive gas: bottom of the pedal = gentle, slide to the top = full
  await touch('touchMove', [{x:g.x+g.w/2, y:g.y+g.h-3, id:1}]); await new Promise(r=>setTimeout(r,150));
  const pg1 = await p.evaluate(()=>SDZ.IN.gas.toFixed(2));
  await touch('touchMove', [{x:g.x+g.w/2, y:g.y+3, id:1}]); await new Promise(r=>setTimeout(r,150));
  const pg2 = await p.evaluate(()=>SDZ.IN.gas.toFixed(2));
  console.log('progressive gas bottom -> top:', pg1, '->', pg2);
  // slide down to brake without lifting
  await touch('touchMove', [{x:br.x+br.w/2, y:br.y+br.h/2, id:1}]);
  await new Promise(r=>setTimeout(r,400));
  const v2 = await p.evaluate(()=>[SDZ.IN.gas, SDZ.IN.brake, SDZ.P.v*3.6]);
  await touch('touchEnd', []);
  // second finger steering: touch between L and R, slide right
  await touch('touchStart', [{x:L.x-15, y:L.y+L.h/2, id:2}]);
  await new Promise(r=>setTimeout(r,200));
  const s1 = await p.evaluate(()=>[SDZ.IN.left, SDZ.IN.right]);
  await touch('touchMove', [{x:R.x+R.w/2, y:R.y+R.h/2, id:2}]);
  await new Promise(r=>setTimeout(r,200));
  const s2 = await p.evaluate(()=>[SDZ.IN.left, SDZ.IN.right]);
  await touch('touchEnd', []);
  console.log('gas from outside edge:', v1, ' slide onto brake (v0.38 expect gas still held, brake 0 — pedals stay under the finger):', v2, ' steer L below button:', s1, ' slide to R:', s2);
  // edit mode
  await p.keyboard.press('Escape'); await new Promise(r=>setTimeout(r,300)); console.log('state', await p.evaluate(()=>document.body.dataset.state));
  await p.evaluate(()=>{ window.SDZ; });
  await p.evaluate(()=>document.getElementById('editCtl').click());
  console.log('state2', await p.evaluate(()=>document.body.dataset.state+' layer '+getComputedStyle(document.getElementById('touchLayer')).display));
  await new Promise(r=>setTimeout(r,500));
  const g2 = await rect('#tGas'); console.log('top element', await p.evaluate((x,y)=>{const e=document.elementFromPoint(x,y); return e.id+'.'+e.className+' '+e.tagName;}, g2.x+g2.w/2, g2.y+g2.h/2)); console.log('gas rect in edit', JSON.stringify(g2));
  await touch('touchStart', [{x:g2.x+g2.w/2, y:g2.y+g2.h/2, id:3}]); await new Promise(r=>setTimeout(r,150));
  await touch('touchMove', [{x:420, y:200, id:3}]); await new Promise(r=>setTimeout(r,150));
  await touch('touchEnd', []); await new Promise(r=>setTimeout(r,150));
  await p.evaluate(()=>{ const r=document.getElementById('szR'); r.value=1.4; r.dispatchEvent(new Event('input')); const o=document.getElementById('opR'); o.value=0.4; o.dispatchEvent(new Event('input'));});
  await new Promise(r=>setTimeout(r,800));
  await p.screenshot({path:'/tmp/sdz_ph_edit.png'});
  console.log('saved layout', await p.evaluate(()=>localStorage.getItem('sdz.settings')));
  await b.close();
})();
