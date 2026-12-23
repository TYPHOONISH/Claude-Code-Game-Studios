// The door of the game in a browser: node door.js <address> <folder for pictures> <1|2|3>
// 1 = pictures of every view, lying and upright, with a keyboard (the engine is not loaded, so page errors are not counted); 2 = a new player, his progress on a second phone; 3 = no server.
const { chromium } = require('playwright');
const [, , url, out, part] = process.argv;
const errs = []; let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
const tag = Math.random().toString(36).slice(2, 8), nick = 'Тест ' + tag, mail = `door.${tag}@example.com`, pass = 'secret-' + tag;
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const phone = async (w, h, scale) => {
    const c = await b.newContext({ locale: process.env.LANG2 || 'ru-RU', viewport: { width: w, height: h }, hasTouch: true, isMobile: true, deviceScaleFactor: scale || 1 }), p = await c.newPage();
    p.on('pageerror', (e) => { if (part !== '1') errs.push(e.message); });
    return p;
  };
  const shot = (p, n) => p.screenshot({ path: `${out}/door_${n}.png` });
  const saved = (p) => p.evaluate(() => JSON.parse(localStorage.getItem('vesperrot.account')));
  const api = (p, what, body) => p.evaluate(async ([w, b]) => { const a = JSON.parse(localStorage.getItem('vesperrot.account')); return (await fetch('api/' + w, { method: 'POST', headers: { Authorization: 'Bearer ' + a.token }, body: JSON.stringify(b) })).json(); }, [what, body || {}]);
  if (part === '1') {
    for (const [n, w, h] of [['lying', 844, 390], ['upright', 390, 844], ['small', 667, 375]]) {
      const p = await phone(w, h, 2);
      if (n !== 'lying') await p.route(/data_|index\.js/, (r) => r.abort());
      await p.goto(url, { waitUntil: 'commit' }); await p.waitForSelector('#gate.on'); await p.waitForTimeout(700); await shot(p, n + '_join');
      ok(await p.evaluate(() => { const g = document.querySelector('#gate'); return g.scrollHeight <= g.clientHeight + 1; }), n + ': everything fits without scrolling');
      await p.tap('[data-do=in]'); await p.waitForTimeout(500); await shot(p, n + '_in');
      await p.tap('[data-do=join]'); await p.fill('[name=nick]', 'ab'); await p.fill('[name=mail]', mail); await p.fill('[name=pass]', pass); await p.tap('.go'); await p.waitForSelector('input.bad'); await p.waitForTimeout(300); await shot(p, n + '_bad');
      await p.tap('.eye'); ok(await p.getAttribute('[name=pass]', 'type') === 'text', n + ': the password can be shown');
      await p.evaluate(() => { Object.defineProperty(visualViewport, 'height', { value: innerHeight * 0.5 }); document.querySelector('[name=pass]').focus(); visualViewport.dispatchEvent(new Event('resize')); });
      await p.waitForTimeout(300); await shot(p, n + '_keys');
      ok(await p.evaluate(() => { const r = document.activeElement.getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight * 0.5; }), n + ': the field is above the keyboard');
    }
  }
  if (part === '2') {
    const p = await phone(844, 390); await p.goto(url); await p.waitForSelector('#gate.on');
    await p.waitForFunction(() => window.canvas && canvas.width > 400, { timeout: 60000 }); await p.waitForTimeout(5000);
    await p.tap('[name=nick]'); await p.keyboard.type(nick); await p.tap('[name=mail]'); await p.keyboard.type(mail); await p.tap('[name=pass]'); await p.keyboard.type(pass);
    ok(await p.inputValue('[name=nick]') === nick, 'typing reaches the field while the game runs'); await p.tap('.go');
    await p.waitForFunction(() => !document.querySelector('#gate.on')); await p.waitForTimeout(7000); await shot(p, 'title');
    const a = await saved(p); ok(a.nick === nick && a.rev >= 1 && !a.dirty, 'the progress is on the server, rev ' + a.rev);
    let me = await api(p, 'me'); ok(/xp=0/.test(me.save) && /\[meta\]/.test(me.save), 'the save is whole, ' + me.save.length + ' letters');
    await api(p, 'save', { save: me.save.replace(/coins=\d+/, 'coins=4321').replace(/\bxp=\d+/, 'xp=900'), rev: me.rev });     // as if played on another phone
    await p.reload(); await p.waitForFunction(() => window.canvas && canvas.width > 400, { timeout: 60000 }); await p.waitForTimeout(9000);
    ok(!(await p.$('#gate.on')), 'the second start does not ask again');
    await p.touchscreen.tap(422, 340); await p.waitForTimeout(2500); await shot(p, 'map');
    me = await api(p, 'me'); ok(/coins=4321/.test(me.save), 'the progress of the other phone is kept');
    await p.evaluate(() => __gate.open()); await p.waitForTimeout(600); await shot(p, 'me');
    await p.tap('[data-do=forget]'); await p.waitForTimeout(400); await shot(p, 'forget');
    await p.fill('[name=pass]', 'wrong-pass'); await p.tap('.go'); await p.waitForTimeout(1500); ok(/Неверный/.test(await p.textContent('.say')), 'deleting needs the password');
    await p.fill('[name=pass]', pass); await p.tap('.go'); await p.waitForSelector('[name=nick]'); ok(!(await saved(p)), 'the account is deleted');
  }
  if (part === '4') {                   // the owner: node door.js <address> <folder> 4 <the mail in ADMINS of a test server>
    const p = await phone(844, 390); await p.goto(url); await p.waitForSelector('#gate.on');
    await p.waitForFunction(() => window.canvas && canvas.width > 400, { timeout: 60000 }); await p.waitForTimeout(5000);
    await p.fill('[name=nick]', nick); await p.fill('[name=mail]', process.argv[5]); await p.fill('[name=pass]', pass); await p.tap('.go');
    await p.waitForFunction(() => !document.querySelector('#gate.on')); await p.waitForTimeout(9000);
    const me = await api(p, 'me'); ok(me.admin && /coins=1000000/.test(me.save) && /gems=1000000/.test(me.save) && /"gold": true/.test(me.save), 'the owner has a million, a million and the pass');
    await api(p, 'forget', { pass });
  }
  if (part === '3') {
    const p = await phone(844, 390); await p.route(/\/api\//, (r) => r.abort()); await p.goto(url); await p.waitForSelector('[data-do=guest]'); await p.waitForTimeout(600); await shot(p, 'guest');
    await p.waitForFunction(() => window.canvas && canvas.width > 400, { timeout: 60000 }); await p.waitForTimeout(6000);
    await p.tap('[data-do=guest]'); await p.waitForTimeout(1500); ok(!(await p.$('#gate.on')), 'without a server one can play as a guest'); await shot(p, 'guest_title');
  }
  console.log('part', part, 'errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message); process.exit(1); });
