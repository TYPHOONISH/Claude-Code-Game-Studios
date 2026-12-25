// The Tower under a finger in a real browser: node tower.js <address/> <folder for pictures> <file with a save that stands in act II>
// Modes, the Tower, a drag up and down, a closed floor, the fight of the next one.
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
  const shot = n => p.screenshot({ path: `${out}/tower_${n}.png` });
  await tap(640, 626, 2000); for (let i = 0; i < 7; i++) await tap(640, 480, 500);     // the gifts of the story
  await shot('map');
  await tap(123, 582); await shot('modes');
  await tap(635, 250, 600); await tap(1070, 650); await shot('open');
  await p.mouse.move(X(480), 200 * k); await p.mouse.down(); for (let i = 1; i < 9; i++) { await p.mouse.move(X(480), (200 + i * 45) * k); await p.waitForTimeout(40); } await p.mouse.up(); await p.waitForTimeout(1500); await shot('drag');
  await tap(480, 300); await shot('closed'); await tap(846, 673, 1600); await tap(1110, 668); await shot('loadout');
  await tap(640, 640, 25000); await shot('fight');
  console.log('errors', errs.length, errs.slice(0, 4)); await b.close(); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
