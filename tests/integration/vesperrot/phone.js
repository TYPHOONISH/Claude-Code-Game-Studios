// A phone like the player's own: node phone.js <address/> <folder for pictures>
// The game starts upright, is laid down, and goes through the first scene, the map and the cards into a fight. Checks that the
// picture always fills the screen and lies the right way, that it is no finer than the quality allows, and that the
// loading ring comes before the fight.
const { chromium } = require('playwright'); const [, , url, out] = process.argv;
let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'ru-RU', viewport: { width: 402, height: 874 }, hasTouch: true, isMobile: true, deviceScaleFactor: 3 }), p = await c.newPage();
  const errs = [], files = []; p.on('pageerror', e => errs.push(e.message));
  p.on('response', r => { if (/game\.|data_/.test(r.url())) files.push(r.url().split('/').pop()); });
  await p.route(/\/api\//, r => r.abort()); await p.goto(url);
  await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 40000 }); await p.waitForTimeout(3000);
  await p.tap('[data-do=guest]'); await p.waitForTimeout(1500);
  const look = async (n, w, h) => {
    // a slow machine lowers the lines on its own; the canvas follows some frames later, but it has to follow
    await p.waitForFunction(() => Math.min(canvas.width, canvas.height) <= window.__lines + 1, null, { timeout: 5000 }).catch(() => {});
    const i = await p.evaluate(() => ({ turned: window.__turned, lines: window.__lines, c: [canvas.width, canvas.height], r: canvas.getBoundingClientRect().toJSON(), text: !!(window.__GD_PCK && window.__GD_PCK.length) }));
    ok(Math.round(i.r.width) >= w && Math.round(i.r.height) >= h && i.r.x <= 0 && i.r.y <= 0, `${n}: the picture fills ${w}x${h}`);
    ok(i.turned === h > w && i.c[0] > i.c[1], `${n}: the picture lies along the long side, ${i.c}`);
    ok(Math.min(...i.c) <= i.lines + 1, `${n}: no more than ${i.lines} lines`);
    ok(!i.text, `${n}: no copy of the game stays in memory as text`);
    await p.screenshot({ path: `${out}/phone_${n}.png` });
  };
  await look('up', 402, 874);
  await p.setViewportSize({ width: 874, height: 402 }); await p.waitForTimeout(1500); await look('lying', 874, 402);
  const k = 402 / 720, at = (x, y) => [437 + (x - 640) * k, y * k];
  const tap = async (x, y, t = 1200) => { await p.touchscreen.tap(...at(x, y)); await p.waitForTimeout(t); };
  await tap(640, 626, 2500);
  await p.screenshot({ path: `${out}/phone_1.png` }); await p.touchscreen.tap(840, 38); await p.waitForTimeout(1500);
  await p.screenshot({ path: `${out}/phone_2.png` }); await tap(1139, 657);
  await p.screenshot({ path: `${out}/phone_3.png` }); await tap(1100, 590);
  await p.screenshot({ path: `${out}/phone_4.png` });
  await tap(640, 635); await p.touchscreen.tap(840, 38); await p.waitForTimeout(1200);
  await p.screenshot({ path: `${out}/phone_5.png` }); await p.touchscreen.tap(...at(640, 640));
  for (let q = 0; q < 4; q++) await p.screenshot({ path: `${out}/phone_f${q}.png` });
  await p.waitForTimeout(5000); await look('fight', 874, 402);
  console.log('files', files.join(' ')); console.log('errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
