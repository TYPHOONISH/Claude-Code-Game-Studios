// Friends in a real browser: node friends.js <http address> <folder for pictures>
// One player has the game open, his friend is played by this script: a request comes, is accepted, the friend calls into his lobby.
const { chromium } = require('playwright'); const [, , at0, out] = process.argv, at = at0.replace(/\/$/, '');
let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
const tag = Math.random().toString(36).slice(2, 8), nick = 'Me ' + tag, pal = 'Pal ' + tag, pass = 'secret-' + tag;
const ask = async (what, body, token = '') => (await fetch(`${at}/api/${what}`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token }, body: JSON.stringify(body) })).json();
const hex = () => [...crypto.getRandomValues(new Uint8Array(8))].map((x) => x.toString(16).padStart(2, '0')).join('');
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'ru-RU', viewport: { width: 874, height: 402 }, hasTouch: true, isMobile: true }), p = await c.newPage(), errs = [];
  p.on('pageerror', (e) => errs.push(e.message)); p.on('console', (m) => { if (/SCRIPT ERROR/.test(m.text())) errs.push(m.text().slice(0, 300)); });
  const other = await ask('join', { nick: pal, mail: `pal.${tag}@example.com`, pass }), me = { face: 'lisa', level: 9, doing: 'lobby' };
  const mine = await ask('join', { nick, mail: `me.${tag}@example.com`, pass });
  const pals = (o = {}) => ask('pals', { ...me, ...o }, other.token);
  await p.goto(at + '/'); await p.waitForSelector('#gate.on'); await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(2500);
  await p.tap('[data-do=in]'); await p.fill('[name=who]', nick); await p.fill('[name=pass]', pass); await p.tap('.go');
  await p.waitForFunction(() => !document.querySelector('#gate.on')); await p.waitForTimeout(2500);
  const k = 402 / 720, tap = async (x, y, t = 1200) => { await p.touchscreen.tap(437 + (x - 640) * k, y * k); await p.waitForTimeout(t); }, shot = (n) => p.screenshot({ path: `${out}/friends_${n}.png` });
  await tap(640, 626, 2500); await tap(1250, 38, 100); await p.touchscreen.tap(840, 38); await p.waitForTimeout(1500);
  ok((await pals({ do: 'add', who: nick })).said === 'asked', 'the friend asks');
  await tap(170, 38, 4000); await shot('asked');
  await tap(1028, 200, 3000); await shot('list');
  const f = (await pals()).list.find((x) => x.nick === nick); ok(f && f.doing === 'menu', 'accepted by a tap, seen as online: ' + JSON.stringify(f));
  await tap(915, 589, 800); await shot('add'); ok(!!(await p.$('#gate.on [name=who]')), 'the window for a nickname opens over the game');
  await p.fill('[name=who]', 'nobody ' + tag); await p.tap('.go'); await p.waitForTimeout(1500); ok(/Такого ника нет/.test(await p.textContent('.say')), 'an unknown nickname is told'); await shot('nobody');
  await p.tap('[data-do=close]'); await p.waitForTimeout(500);
  const room = String(10000 + Math.floor(Math.random() * 89999)), got = [], ws = new WebSocket(`${at.replace('http', 'ws')}/ws?code=${room}&make=1&key=${hex()}`);
  ws.onmessage = (m) => got.push(m.data); await new Promise((r) => (ws.onopen = r));
  const beat = setInterval(() => ws.send(JSON.stringify({ f: 0, e: [['here'], ['me', 'lisa', '', 9, pal, false]] })), 2000);
  ok((await pals({ do: 'call', who: nick, room })).said === 'called', 'the friend calls into his lobby');
  for (let i = 0; i < 26 && !got.some((m) => /"come"/.test(m)); i++) { await p.waitForTimeout(1000); if (i % 6 === 5) { await shot('called'); await tap(515, 480, 300); } }
  ok(got.some((m) => /"come"/.test(m)), 'one tap leads into the lobby of the friend'); await p.waitForTimeout(6000); await shot("lobby");
  ok((await pals()).list.find((x) => x.nick === nick).doing === 'lobby', 'and the friends see him in a lobby');
  clearInterval(beat); ws.close(); for (const a of [other, mine]) await ask('forget', { pass }, a.token);
  console.log('errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message); process.exit(1); });
