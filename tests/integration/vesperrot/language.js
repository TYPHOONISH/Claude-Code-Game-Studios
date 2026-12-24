// The language of the phone, the button at the door and the one in the settings: node language.js <address/> <folder for pictures>
const { chromium } = require('playwright');
const [, , at, out] = process.argv; let bad = 0; const ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  for (const [locale, want] of [['uk-UA', 'uk'], ['de-DE', 'de'], ['pl-PL', 'pl'], ['be-BY', 'be'], ['ru-RU', 'ru'], ['fr-FR', 'en']]) {
    const p = await (await b.newContext({ locale })).newPage(); await p.route(/data_|\/api\//, (r) => r.abort()); await p.goto(at); await p.waitForSelector('#gate.on');
    ok(await p.evaluate(() => window.__lang) === want, `a phone in ${locale} gets ${want}`); await p.close();
  }
  const c = await b.newContext({ locale: 'en-US', viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 }), p = await c.newPage(), errs = [];
  p.on('pageerror', (e) => errs.push(e.message)); await p.route(/\/api\//, (r) => r.abort()); await p.goto(at);
  await p.waitForSelector('[data-do=guest]'); const cyr = () => p.evaluate(() => /[А-Яа-яЁё]/.test(document.querySelector('#gate').innerText.replace(document.querySelector('.tongue').innerText, '') + [...document.querySelectorAll('#gate input')].map((i) => i.placeholder).join('')));
  ok(!(await cyr()), 'no Russian at the English door'); await p.screenshot({ path: out + '/lang_door.png' });
  await p.fill('[name=nick]', 'Tester'); await p.selectOption('.tongue select', 'ru'); ok(await cyr() && await p.inputValue('[name=nick]') === 'Tester', 'the list turns it to Russian, the typed nick stays');
  for (const l of ['uk', 'be', 'pl', 'de']) { await p.selectOption('.tongue select', l); ok(await p.evaluate(() => window.__lang) === l, 'the door speaks ' + l); await p.screenshot({ path: `${out}/lang_door_${l}.png` }); }
  await p.selectOption('.tongue select', 'en'); await p.waitForFunction(() => window.canvas && canvas.width > 400, null, { timeout: 60000 }); await p.waitForTimeout(6000);
  await p.tap('[data-do=guest]'); await p.waitForTimeout(1500);
  for (const [x, y] of [[422, 340], [422, 340], [799, 38], [786, 27]]) { await p.touchscreen.tap(x, y); await p.waitForTimeout(2500); }
  await p.screenshot({ path: out + '/lang_en.png' }); await p.touchscreen.tap(678, 236); await p.waitForTimeout(1500); await p.screenshot({ path: out + '/lang_pick.png' }); await p.touchscreen.tap(297, 125); await p.waitForTimeout(1500); await p.screenshot({ path: out + '/lang_ru.png' });
  ok(await p.evaluate(() => window.__lang + localStorage.getItem('vesperrot.lang')) === 'ru"ru"', 'the settings turn the game to Russian and the phone remembers');
  console.log('errors', errs.length, errs.slice(0, 3), 'failed', bad); await b.close(); process.exit(bad ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message); process.exit(1); });
