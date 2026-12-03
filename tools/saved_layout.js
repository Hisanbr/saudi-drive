const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage();
  await p.emulate({viewport:{width:844,height:390,deviceScaleFactor:1,isMobile:true,hasTouch:true,isLandscape:true},userAgent:'Mozilla/5.0 (Linux; Android 13) Mobile'});
  p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto('http://localhost:8766/index.html', {waitUntil:'load'}); await p.evaluate(()=>{localStorage.clear(); localStorage.setItem('sdz.settings', JSON.stringify({cam:'driver',vib:true,cards:true,quality:'auto',steer:1,layout:{'#tLeft':[0.0652,0.8641],'#tRight':[0.1718,0.8641],'#tGas':[0.92,0.62],'#tBrake':[0.80,0.88],'#gearBtn':[0.65,0.88],'#bL':[0.0581,0.6872],'#bR':[0.1505,0.6872]},btnSize:1.2,btnAlpha:0.5}));}); await p.reload({waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  await p.evaluate(()=>{ document.getElementById('startBtn').click(); [...document.querySelectorAll('#mList button')].find(b=>/Training route/.test(b.textContent)).click(); });
  await new Promise(r=>setTimeout(r,800));
  await p.evaluate(()=>Object.assign(SDZ.P,{engine:true,park:false,gear:1,sel:'D'}));   // v0.39: drives start with the engine off
  const g = await p.evaluate(()=>{const q=document.getElementById('tGas').getBoundingClientRect(); return {x:q.left+q.width/2,y:q.top+q.height/2, w:q.width,h:q.height};});
  const cdp = await p.target().createCDPSession(); const t=(type,pts)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:pts});
  console.log('top', await p.evaluate((x,y)=>{const e=document.elementFromPoint(x,y); return e.id+'|'+e.className+'|'+e.tagName+'|'+getComputedStyle(e).pointerEvents;}, g.x, g.y));
  await t('touchStart',[{x:g.x,y:g.y,id:1}]); await new Promise(r=>setTimeout(r,2000));
  console.log('gas rect', JSON.stringify(g), 'IN', await p.evaluate(()=>JSON.stringify(SDZ.IN)), 'v', await p.evaluate(()=>SDZ.P.v), 'gear', await p.evaluate(()=>SDZ.P.gear), 'state', await p.evaluate(()=>document.body.dataset.state));
  await t('touchEnd',[]);
  await p.screenshot({path:'/tmp/sdz_bug.png'});
  await b.close();
})();
