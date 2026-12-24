// What is downloaded later: node packs.js <address/> <folder for pictures> <file with a save that stands in act II, in a costume>
// The first download has neither the winter nor the costume; both come by themselves and the fight takes place in them.
// The line breaks once on the way: the game tries again.
const { chromium } = require('playwright'); const fs = require('fs'); const [, , url, out, file] = process.argv;
let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'ru-RU', viewport: { width: 874, height: 402 } }), p = await c.newPage();
  const errs = [], files = []; p.on('pageerror', e => errs.push(e.message)); p.on('console', m => { if (/SCRIPT ERROR|ERROR:/.test(m.text())) errs.push(m.text().slice(0, 200)); });
  p.on('response', r => { if (/pack\.|data_(act|look|foes)/.test(r.url())) files.push(r.url().split('/').pop()); });
  await p.route(/\/api\//, r => r.abort());
  let cut = 0; await p.route(/pack\.act2|data_act2/, r => (cut++ ? r.continue() : r.abort()));
  await p.goto(url); await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(3000);
  await p.click('[data-do=guest]'); await p.waitForTimeout(1000);
  ok(files.length === 0, 'nothing of it comes before it is wanted');
  await p.evaluate(t => { const old = window.__gate.take; let sent = false; window.__gate.take = () => { if (sent) return old(); sent = true; return JSON.stringify({ nick: 'T', id: 1, owner: 'mine', dirty: false, same: false, save: t }); }; }, fs.readFileSync(file, 'utf8'));
  await p.waitForTimeout(1500);
  const k = 402 / 720, tap = async (x, y, t = 1500) => { await p.mouse.click(437 + (x - 640) * k, y * k); await p.waitForTimeout(t); };
  const shot = n => p.screenshot({ path: `${out}/packs_${n}.png` });
  await shot('title'); await tap(640, 626, 2500); await shot('map');
  await tap(1139, 657); await shot('cards'); await tap(1100, 590); await shot('loadout'); await tap(640, 640, 300); await shot('curtain');
  await p.waitForFunction(() => window.__packs.part('act2') === 100 && window.__packs.part('look_bear') === 100, null, { timeout: 40000 }).then(() => ok(true, 'the winter and the costume are here'), () => ok(false, 'the winter and the costume are here'));
  await p.waitForTimeout(7000); await shot('fight');
  ok(cut === 2, 'the broken line was tried again, ' + cut);
  console.log('files', files.join(' ')); console.log('errors', errs.length, errs.slice(0, 4), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch(e => { console.log('FAIL', e.message); process.exit(1); });
