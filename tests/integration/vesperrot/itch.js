// The archive for itch.io as it runs there: node itch.js <folder with the unpacked archive> <folder for pictures>
// The page and its frame are answered from the disk under the names of itch.io; the accounts and rooms are the real server's.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const [, , dir, out] = process.argv, SITE = 'https://vesperrot.romabraslavsk.workers.dev';
let bad = 0; const errs = [], ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
const TYPE = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.webmanifest': 'application/json' };
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: process.env.LANG2 || 'ru-RU', viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true }), p = await c.newPage();
  p.on('pageerror', (e) => errs.push(e.message)); p.on('console', (m) => { if (m.type() === 'error' && !/GL|bindBuffer/.test(m.text())) errs.push(m.text().slice(0, 200)); });
  const socks = []; p.on('websocket', (w) => { const s = { url: w.url(), got: [] }; socks.push(s); w.on('framereceived', (f) => s.got.push(String(f.payload))); });
  await c.route('https://vesperrot-test.itch.io/', (r) => r.fulfill({ contentType: 'text/html', body: '<body style="margin:0"><iframe src="https://html-classic.itch.zone/html/1/index.html" allow="autoplay; fullscreen *; geolocation; microphone; camera; midi; monetization; xr-spatial-tracking; gamepad; gyroscope; accelerometer; xr; cross-origin-isolated; web-share" style="border:0;width:100vw;height:100vh"></iframe>' }));
  await c.route('https://html-classic.itch.zone/**', (r) => { const f = path.join(dir, path.basename(new URL(r.request().url()).pathname)); fs.existsSync(f) ? r.fulfill({ path: f, contentType: TYPE[path.extname(f)] }) : r.fulfill({ status: 404, body: '' }); });
  await p.goto('https://vesperrot-test.itch.io/');
  let f; while (!(f = p.frames().find((x) => x.url().includes('itch.zone')))) await p.waitForTimeout(100);
  await f.waitForSelector('#gate.on'); ok(/^https:.*privacy\.html(#en)?$/.test(await f.getAttribute('.note a', 'href')) && (await f.getAttribute('.note a', 'href')).startsWith(SITE), 'the privacy link leads to our site');
  const tag = Math.random().toString(36).slice(2, 8), pass = 'itch-' + tag;
  await f.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(6000);
  await p.screenshot({ path: out + '/itch_door.png' });
  await f.fill('[name=nick]', 'Итч ' + tag); await f.fill('[name=mail]', `itch.${tag}@example.com`); await f.fill('[name=pass]', pass); await f.tap('.go');
  await f.waitForFunction(() => !document.querySelector('#gate.on'), null, { timeout: 20000 }); ok(true, 'signed up from itch.io'); await p.waitForTimeout(6000);
  const a = await f.evaluate(() => JSON.parse(localStorage.getItem('vesperrot.account'))); ok(a.rev >= 1 && !a.dirty, 'the progress is on our server');
  for (const [x, y] of [[422, 340], [422, 340], [799, 38], [169, 361], [264, 253]]) { await p.touchscreen.tap(x, y); await p.waitForTimeout(3000); }
  await p.screenshot({ path: out + '/itch_room.png' });
  ok(socks.some((s) => s.url.startsWith(SITE.replace('https', 'wss')) && s.got.some((t) => /"in"/.test(t))), 'a room for two opens');
  ok(await f.evaluate(async ([s, w]) => { const a = JSON.parse(localStorage.getItem('vesperrot.account')); return (await fetch(s + '/api/forget', { method: 'POST', headers: { Authorization: 'Bearer ' + a.token, 'Content-Type': 'application/json' }, body: JSON.stringify({ pass: w }) })).status; }, [SITE, pass]) === 200, 'the test player is deleted');
  console.log('errors', errs.length, errs.slice(0, 4), 'failed', bad); await b.close(); process.exit(bad ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message, errs.slice(0, 4)); process.exit(1); });
