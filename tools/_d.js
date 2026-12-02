const puppeteer = require('puppeteer-core');
const [mi, DTs] = [process.argv[2], process.argv[3]];
(async () => {
  const b = await puppeteer.launch({executablePath: '/usr/bin/google-chrome', headless: 'new', args: ['--no-sandbox','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const p = await b.newPage(); p.on('pageerror', e => console.log('PAGEERR '+e.message));
  await p.goto(`http://localhost:8766/index.html#jm:${mi}`, {waitUntil:'load'}); await new Promise(r=>setTimeout(r,3000));
  console.log(await p.evaluate((DT) => { SDZ.start(); SDZ.setAuto(true); const log = []; let n0 = 0, hist = [];
    for (let t = 0; t < 900; t += 0.1) { const o = SDZ.sim(0.1, DT);
      const ap = SDZ.NP; hist.push(`${t.toFixed(1)} v${(SDZ.P.v*3.6).toFixed(0)} ind${SDZ.P.ind} ${ap.node ? 'N'+ap.node.nid : 'e'+(ap.e&&ap.e.id)} dl${ap.dl.toFixed(1)} li${ap.li} pd${SDZ.P.d.toFixed(1)} cars:${SDZ.TF.cars.filter(c=>c.active&&Math.hypot(c.x-SDZ.P.x,c.y-SDZ.P.y)<14).map(c=>`[${(c.x-SDZ.P.x).toFixed(1)},${(c.y-SDZ.P.y).toFixed(1)} v${c.v.toFixed(1)} ${c.mode}]`).join('')}`); if (hist.length > 30) hist.shift();
      const n = o.fines.length + o.mistakes.length; if (n > n0) { n0 = n; log.push('EVENT ' + o.fines.concat(o.mistakes).slice(-1) + '\n' + hist.join('\n')); }
      if (o.state !== 'play') break; }
    return log.join('\n----\n'); }, +DTs));
  await b.close();
})();
