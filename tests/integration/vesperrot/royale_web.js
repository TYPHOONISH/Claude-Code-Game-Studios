// DEAD ROYALE under a finger in a real browser: [HAND=1] node royale_web.js <address/> <folder for pictures> <file with a save that stands in act II>
// Modes, the choice of the aim, the hall, the first shots in a match with bots, lying down. The address must be the room server itself (wrangler dev).
const { chromium } = require('playwright'); const fs = require('fs'); const [, , url, out, file] = process.argv;
const HAND = process.env.HAND;
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'ru-RU', viewport: { width: 874, height: 402 } }), p = await c.newPage(), errs = [];
  p.on('pageerror', e => errs.push(e.message)); p.on('console', m => { if (/SCRIPT ERROR|ERROR:/.test(m.text())) errs.push(m.text().slice(0, 200)); });
  await p.route(/\/api\//, r => r.abort());
  await p.goto(url); await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(3000);
  await p.click('[data-do=guest]'); await p.waitForTimeout(800);
  await p.evaluate(t => { const old = window.__gate.take; let sent = false; window.__gate.take = () => { if (sent) return old(); sent = true; return JSON.stringify({ nick: 'T', id: 1, owner: 'mine', dirty: false, same: false, save: t }); }; }, fs.readFileSync(file, 'utf8'));
  await p.waitForTimeout(1200);
  const k = 402 / 720, X = x => 437 + (x - 640) * k, tap = async (x, y, t = 1200) => { await p.mouse.click(X(x), y * k); await p.waitForTimeout(t); };
  const shot = n => p.screenshot({ path: `${out}/royale_${n}.png` });
  await tap(640, 626, 2000); for (let i = 0; i < 7; i++) await tap(640, 480, 500);     // the gifts of the story
  await shot('map');
  await tap(123, 582); await shot('modes');
  await tap(175, 250, 600); await tap(1070, 650); await shot('menu');
  await tap(HAND ? 1004 : 520, 654, 2500); await shot('hall'); await p.waitForTimeout(15000); await shot('start');
  const drag = async (dx, dy, t) => { await p.mouse.move(X(1150 + 121), 570 * k); await p.mouse.down(); await p.mouse.move(X(1150 + 121 + dx), (570 + dy) * k); await p.waitForTimeout(t); await p.mouse.up(); };
  const hold = async (x, y, t) => { await p.mouse.move(X(x), y * k); await p.mouse.down(); await p.waitForTimeout(t); await p.mouse.up(); };
  for (let i = 0; i < 6; i++) { await drag(i % 2 ? -80 : 80, -14, 1300); await shot('shot' + i); await hold(i % 2 ? 105 - 121 : 275 - 121, 585, 900); }
  await tap(226 - 121, 440, 700); await shot('prone');
  console.log('errors', errs.length, errs.slice(0, 4)); await b.close(); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
