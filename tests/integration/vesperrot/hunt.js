// The boss hunt under a finger in a real browser: node hunt.js <address/> <folder for pictures> <file with a save that stands in act II>
// Modes, the board, a closed poster, a file, the preparation, the approach and the first blows.
const { chromium } = require('playwright'); const fs = require('fs'); const [, , url, out, file] = process.argv;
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
  const shot = n => p.screenshot({ path: `${out}/hunt_${n}.png` });
  await tap(640, 626, 2000); for (let i = 0; i < 7; i++) await tap(640, 480, 500);     // the gifts of the story
  await shot('map');
  await tap(123, 582); await shot('modes');
  await tap(1040, 250, 600); await tap(1070, 650); await shot('board');
  await tap(790, 360); await shot('closed');
  await tap(187, 360); await shot('file'); await tap(1078, 672, 1600); await shot('loadout');
  await tap(640, 640, 700); await shot('approach'); await p.waitForTimeout(9000); await shot('fight');
  const hold = async (x, y, t) => { await p.mouse.move(X(x), y * k); await p.mouse.down(); await p.waitForTimeout(t); await p.mouse.up(); };
  for (let i = 0; i < 6; i++) { await hold(1158, 560, 1500); await shot('shot' + i); await hold(i % 2 ? 105 : 243, 584, 500); }
  console.log('errors', errs.length, errs.slice(0, 4)); await b.close(); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
