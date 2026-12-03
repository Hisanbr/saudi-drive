const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage();
  await p.emulate({viewport:{width:844,height:390,deviceScaleFactor:1,isMobile:true,hasTouch:true,isLandscape:true},userAgent:'Mozilla/5.0 (Linux; Android 13) Mobile'});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await p.evaluate(()=>localStorage.clear()); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  await p.evaluate(()=>{SDZ.start(); SDZ.P.belt=true;});
  const r = await p.evaluate(()=>{const q=document.getElementById('tWheel').getBoundingClientRect(); return {x:q.left+q.width/2,y:q.top+q.height/2,R:q.width/2};});
  const cdp = await p.target().createCDPSession(); const t=(type,pts)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:pts});
  // grab top of wheel and rotate clockwise ~90 deg
  await t('touchStart',[{x:r.x,y:r.y-r.R*0.8,id:1}]);
  for (let a=-90;a<=0;a+=15){ const rad=a*Math.PI/180; await t('touchMove',[{x:r.x+Math.cos(rad)*r.R*0.8,y:r.y+Math.sin(rad)*r.R*0.8,id:1}]); await new Promise(z=>setTimeout(z,40)); }
  await new Promise(z=>setTimeout(z,500));
  const held = await p.evaluate(()=>[SDZ.P.steer.toFixed(2), document.querySelector('#tWheel svg').style.transform]);
  await t('touchEnd',[]); await new Promise(z=>setTimeout(z,800));
  const rel = await p.evaluate(()=>[SDZ.P.steer.toFixed(2), document.querySelector('#tWheel svg').style.transform]);
  // sharp turn: keep turning round 1.75 turns (past full lock at 1.5) -> full lock; then turn back 45 deg -> eases at once
  await t('touchStart',[{x:r.x,y:r.y-r.R*0.8,id:2}]);
  for (let a=-90;a<=540;a+=15){ const rad=a*Math.PI/180; await t('touchMove',[{x:r.x+Math.cos(rad)*r.R*0.8,y:r.y+Math.sin(rad)*r.R*0.8,id:2}]); await new Promise(z=>setTimeout(z,30)); }
  const lock = await p.evaluate(()=>(+document.querySelector('#tWheel svg').style.transform.match(/-?[\d.]+/)[0]/SDZ.wheelDeg()).toFixed(2));
  for (let a=540;a>=495;a-=15){ const rad=a*Math.PI/180; await t('touchMove',[{x:r.x+Math.cos(rad)*r.R*0.8,y:r.y+Math.sin(rad)*r.R*0.8,id:2}]); await new Promise(z=>setTimeout(z,30)); }
  await new Promise(z=>setTimeout(z,100));
  const back = await p.evaluate(()=>(+document.querySelector('#tWheel svg').style.transform.match(/-?[\d.]+/)[0]/SDZ.wheelDeg()).toFixed(2));
  await t('touchEnd',[]); await new Promise(z=>setTimeout(z,300));
  console.log('sharp turn: full lock', lock, '-> turned back 45deg', back, '(expect 1.00 -> ~0.83 with the 270 deg phone default)');
  // horn: hold it and wiggle the finger around (towards the flash button too) -> keeps sounding until lifted
  const h = await p.evaluate(()=>{const q=document.getElementById('hornBtn').getBoundingClientRect(); return {x:q.left+q.width/2,y:q.top+q.height/2,w:q.width};});
  await t('touchStart',[{x:h.x,y:h.y,id:3}]); const hs=[];
  for (let k=0;k<12;k++){ await t('touchMove',[{x:h.x+Math.sin(k)*h.w*0.6,y:h.y-k*4,id:3}]); await new Promise(z=>setTimeout(z,60)); hs.push(await p.evaluate(()=>SDZ.IN.horn)); }
  await t('touchEnd',[]); await new Promise(z=>setTimeout(z,100)); const hAfter = await p.evaluate(()=>SDZ.IN.horn);
  // v0.38: flash on, lift -> off (it used to stay on)
  const fl = await p.evaluate(()=>{const q=document.getElementById('flashBtn').getBoundingClientRect(); return {x:q.left+q.width/2,y:q.top+q.height/2};});
  await t('touchStart',[{x:fl.x,y:fl.y,id:5}]); await new Promise(z=>setTimeout(z,100)); const fOn = await p.evaluate(()=>SDZ.IN.flash);
  await t('touchEnd',[]); await new Promise(z=>setTimeout(z,100)); const fOff = await p.evaluate(()=>SDZ.IN.flash);
  console.log('flash while held / after lift (expect 1 / 0):', fOn, '/', fOff);
  console.log('horn held while finger moves (expect all 1):', hs.join(''), ' after lift (expect 0):', hAfter);
  // horn in no-horn zone
  const hz = await p.evaluate(()=>{ SDZ.start(); SDZ.P.belt=true; const z=SDZ.RT.zones.find(z=>z.z==='nohorn'); const ci=SDZ.RT.cps.filter(c=>c<=z.s0).length-1; SDZ.respawn(ci); SDZ.setAuto(true); for(let i=0;i<60 && SDZ.P.s<z.s0+5;i++) SDZ.sim(1); SDZ.IN.horn=1; const o=SDZ.sim(0.5); SDZ.IN.horn=0; SDZ.setAuto(false); return o.fines; });
  console.log('wheel held:', held, ' released:', rel, ' horn in zone:', hz);
  await p.screenshot({path:'/tmp/sdz_wheel.png'});
  await b.close();
})();
