// Assets + places: textures and sky light load (medium + high), sunset/night switch the sky, every place is on a road and reachable.
const puppeteer = require('puppeteer-core');
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
  const logs=[];
  for (const tex of ['med', 'high', 'low']) {
    const p = await b.newPage(); await p.setViewport({width: 844, height: 390});
    p.on('pageerror', e => logs.push('PAGEERR '+e.message)); p.on('console', m => { if (m.type()==='error') logs.push('ERR '+m.text()); });
    await p.goto('http://localhost:8766/index.html#free', {waitUntil:'load'});
    await p.evaluate((t)=>{ localStorage.setItem('sdz.settings', JSON.stringify({tex:t, time:'day'})); localStorage.setItem('sdz.mode','free'); }, tex);
    await p.reload({waitUntil:'load'}); await p.waitForFunction(()=>window.SDZ && SDZ.assets().tex !== 'none', {timeout: 60000}).catch(()=>{});
    const r = await p.evaluate(async ()=>{ const a = SDZ.assets(); const until = async (k) => { for (let i = 0; i < 60 && SDZ.assets().sky !== k && SDZ.assets().q !== 'low'; i++) await new Promise(r=>setTimeout(r,500)); }; document.querySelector('#mTime').click(); await until('sunset'); const s = SDZ.assets().sky; document.querySelector('#mTime').click(); await until('night'); return Object.assign(a, {sunset: s, night: SDZ.assets().sky, nightFlag: document.body.classList.contains('night')}); });
    console.log('textures', tex, '=>', JSON.stringify(r));
    if (tex === 'med') {
      const pl = await p.evaluate(()=>{ SDZ.start(); const out=[]; const s0 = SDZ.spot(SDZ.places()[0].road);
        for (const q of SDZ.places()) { try { const s = SDZ.spot(q.road); out.push(q.id+':'+(SDZ.NET.edges[s.e].name||s.e)); } catch(e) { out.push(q.id+': NO ROAD'); } } return out.join(' · '); });
      console.log('places =>', pl);
    }
    await p.close();
  }
  console.log(logs.join('\n')); await b.close();
})();
