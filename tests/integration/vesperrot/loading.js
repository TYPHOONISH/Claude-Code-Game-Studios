// The loading picture of the page: node loading.js <address/> <folder for pictures> [upright]
// Up at once, in our own style, grows with what has arrived, no engine's logo or bar, gone once the game has drawn.
const { chromium } = require('playwright'); const [, , url, out, up] = process.argv;
let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'ru-RU', hasTouch: true, isMobile: true, viewport: up ? { width: 402, height: 874 } : { width: 874, height: 402 } }), p = await c.newPage();
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.route(/\/api\//, r => r.abort());
  const s = await c.newCDPSession(p); await s.send('Network.enable'); await s.send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: 11e6, uploadThroughput: 1e6 });
  const t0 = Date.now(); await p.goto(url, { waitUntil: 'commit' });
  await p.waitForSelector('#ring'); await p.click('[data-do=guest]', { timeout: 40000 }); await p.waitForTimeout(700); console.log('up after', Date.now() - t0 - 700, 'ms with the door closed');
  const share = () => p.evaluate(() => { const e = document.querySelector('#share span'); return e ? parseInt(e.textContent) : -1; });
  const seen = [], tag = up ? 'up' : 'side';
  for (let i = 0; i < 90; i++) { const n = await share(); if (n < 0) break; if (n !== seen[seen.length - 1]) seen.push(n); if (i === 1 || i === 8) await p.screenshot({ path: `${out}/loading_${tag}_${i}.png` }); await p.waitForTimeout(500); }
  ok(seen.length > 6 && seen.every((n, i) => !i || n >= seen[i - 1]), 'it only grows: ' + seen.join(' '));
  ok(await p.evaluate(() => !document.getElementById('status') && document.getElementById('canvas').width > 400), 'gone, the game is there');
  await p.waitForTimeout(500); await p.screenshot({ path: `${out}/loading_${tag}_end.png` });
  console.log('errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
