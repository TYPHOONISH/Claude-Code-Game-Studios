// A photo as the avatar in a real browser: node avatar.js <http address> <folder for pictures>
// A player picks a photo in his profile, wears it, a friend may fetch it, and it is there again on another phone.
const { chromium } = require('playwright'); const [, , at0, out] = process.argv, at = at0.replace(/\/$/, '');
let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
const tag = Math.random().toString(36).slice(2, 8), nick = 'Me ' + tag, pal = 'Pal ' + tag, pass = 'secret-' + tag;
const ask = async (what, body, token = '') => (await fetch(`${at}/api/${what}`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token }, body: JSON.stringify(body) })).json();
const k = 402 / 720;
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] }), errs = [];
  const phone = async () => {
    const c = await b.newContext({ locale: 'ru-RU', viewport: { width: 874, height: 402 }, hasTouch: true, isMobile: true }), p = await c.newPage();
    p.on('pageerror', (e) => errs.push(e.message)); p.on('console', (m) => { if (/SCRIPT ERROR/.test(m.text())) errs.push(m.text().slice(0, 300)); });
    await p.goto(at + '/'); await p.waitForSelector('#gate.on'); await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(2500);
    await p.tap('[data-do=in]'); await p.fill('[name=who]', nick); await p.fill('[name=pass]', pass); await p.tap('.go');
    await p.waitForFunction(() => !document.querySelector('#gate.on')); await p.waitForTimeout(2500);
    const tap = async (x, y, t = 1200) => { await p.touchscreen.tap(437 + (x - 640) * k, y * k); await p.waitForTimeout(t); };
    return { c, p, tap, shot: (n) => p.screenshot({ path: `${out}/avatar_${n}.png` }) };
  };
  const other = await ask('join', { nick: pal, mail: `pal.${tag}@example.com`, pass }), mine = await ask('join', { nick, mail: `me.${tag}@example.com`, pass });
  await ask('pals', { do: 'add', who: nick }, other.token); await ask('pals', { do: 'yes', who: pal }, mine.token);
  const one = await phone(), { p, tap, shot } = one;
  await tap(640, 626, 2500); await tap(1250, 38, 100); await p.touchscreen.tap(840, 38); await p.waitForTimeout(1500);
  await tap(170, 38, 1800); await tap(308, 215, 1200); await shot('faces'); await tap(850, 553, 1000);
  ok(!!(await p.$('#gate.on .crop')), 'the window for a photo opens');
  const photo = await p.evaluate(() => { const c = document.createElement('canvas'); c.width = 900; c.height = 600; const g = c.getContext('2d'); g.fillStyle = '#2a7'; g.fillRect(0, 0, 900, 600); g.fillStyle = '#fb3'; g.beginPath(); g.arc(450, 300, 200, 0, 7); g.fill(); g.fillStyle = '#222'; g.fillRect(370, 240, 40, 60); g.fillRect(490, 240, 40, 60); g.fillRect(370, 380, 160, 24); return c.toDataURL('image/png').split(',')[1]; });
  await p.setInputFiles('.crop [type=file]', { name: 'me.txt', mimeType: 'image/png', buffer: Buffer.from('no picture') }); await p.waitForTimeout(500);
  ok(/не похож/.test(await p.textContent('.say')) && await p.isDisabled('.crop .go'), 'a file that is no picture is told');
  await p.setInputFiles('.crop [type=file]', { name: 'me.png', mimeType: 'image/png', buffer: Buffer.from(photo, 'base64') }); await p.waitForTimeout(700);
  ok(/только друзья/.test(await p.textContent('.say')), 'a good photo takes the warning away'); await p.fill('.crop [type=range]', '1.4'); await shot('crop');
  await p.tap('.crop .go'); await p.waitForTimeout(6000); await shot('worn');
  const seen = await ask('pals', { do: 'look', who: nick }, other.token), f = seen.list.find((x) => x.nick === nick);
  ok(seen.pic && f.face === seen.pic.id && seen.pic.data.length < 24000, 'the friend sees it: ' + JSON.stringify([f.face, seen.pic && seen.pic.data.length]));
  await p.waitForTimeout(4000); await one.c.close();                    // the save has gone to the server
  const two = await phone(); await two.tap(640, 626, 2500); await two.p.touchscreen.tap(840, 38); await two.p.waitForTimeout(3500); await two.shot('second');
  for (const a of [other, mine]) await ask('forget', { pass }, a.token);
  console.log('errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message); process.exit(1); });
