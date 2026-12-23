// The CrazyGames edition in a browser with a stand-in for the site's SDK: node crazygames.js <folder with the build> <folder for pictures> <part>
// Part 1: a new player's first minutes. Part 2: a returning player: the map, the shop, an advert between fights.
// Part 3: the second part of the game does not arrive at first.
const { chromium } = require('playwright'), fs = require('fs'), http = require('http'), path = require('path');
const [, , dir, out, part = '1'] = process.argv, PORT = 8795 + Number(part), AT = `http://127.0.0.1:${PORT}/`;
const SAVE = '[wallet]\n\ncoins=500\ngems=5000\nxp=0\n\n[progress]\n\nstars={\n"metro_platform": 1\n}\n\n[settings]\n\ntutorial_done=true\n';
let bad = 0; const errs = [], ok = (c, w) => { console.log(c ? 'ok  ' : 'FAIL', w); if (!c) bad++; };
const TYPE = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png' };
const SDK = `window.__log=[];(function(){const L=(n)=>(...a)=>{__log.push([n,...a.filter(x=>typeof x!=='object'&&typeof x!=='function')].join(':'))};
const data={getItem:(k)=>localStorage.getItem('cg.'+k),setItem:(k,v)=>{__log.push('save');localStorage.setItem('cg.'+k,v)}};
window.CrazyGames={SDK:{environment:'crazygames',init:async()=>{},data,game:{settings:{muteAudio:false},addSettingsChangeListener(){},loadingStart:L('loadingStart'),loadingStop:L('loadingStop'),gameplayStart:L('gameplayStart'),gameplayStop:L('gameplayStop'),happytime:L('happytime')},
ad:{requestAd(kind,cb){__log.push('ad:'+kind);if(window.__noads)return setTimeout(()=>cb.adError({code:'unfilled'}),50);setTimeout(()=>cb.adStarted(),100);setTimeout(()=>cb.adFinished(),900)}}}}})();`;
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader'] });
  const c = await b.newContext({ locale: 'en-US', viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true }), asked = [];
  let slow = true, cut = false;
  await c.route('https://sdk.crazygames.com/**', (r) => r.fulfill({ contentType: 'text/javascript', body: SDK }));
  const site = http.createServer(async (q, a) => {
    const n = path.basename(q.url.split('?')[0]) || 'index.html', f = path.join(dir, n); asked.push(n);
    if (!fs.existsSync(f) || (cut && n === 'more.bin')) { a.writeHead(404); return a.end(); }
    if (n === 'more.bin') while (slow) await new Promise((x) => setTimeout(x, 100));
    a.writeHead(200, { 'Content-Type': TYPE[path.extname(f)] || 'application/octet-stream', 'Content-Length': fs.statSync(f).size }); fs.createReadStream(f).pipe(a);
  }).listen(PORT, '127.0.0.1');
  const open = async () => {
    const p = await c.newPage();
    p.on('pageerror', (e) => errs.push(e.message)); p.on('console', (m) => { if (m.type() === 'error' && !/GL|bindBuffer/.test(m.text())) errs.push(m.text().slice(0, 240)); });
    await p.goto(AT); await p.waitForFunction(() => window.__log && __log.includes('loadingStop'), null, { timeout: 60000 }); await p.waitForTimeout(1500);
    return p;
  };
  const log = (p) => p.evaluate(() => __log), tap = async (p, x, y, ms = 1200) => { await p.touchscreen.tap(x, y); await p.waitForTimeout(ms); };
  const until = (p, f, ms = 60000) => p.waitForFunction(f, null, { timeout: ms }).then(() => true, () => false);
  const end = async () => { site.close(); console.log('errors', errs.length, [...new Set(errs)].slice(0, 6), 'failed', bad); await b.close(); process.exit(bad || errs.length ? 1 : 0); };
  const kept = (p) => p.evaluate(() => localStorage.getItem('cg.vesperrot.save') || '');
  if (part === '2') {
    slow = false; await c.addInitScript((s) => { if (!localStorage.getItem('cg.vesperrot.save')) localStorage.setItem('cg.vesperrot.save', s); }, SAVE);
    const p = await open(), gems = async () => { await p.waitForTimeout(1800); return Number((/gems=(\d+)/.exec(await kept(p)) || [])[1]); };
    ok(asked.includes('more.bin'), 'a returning player gets the whole game at once');
    await tap(p, 422, 340, 2500); await p.screenshot({ path: out + '/cg2_map.png' });
    await tap(p, 57, 82, 2000); await p.screenshot({ path: out + '/cg2_shop0.png' });
    await tap(p, 421, 150, 1200); await p.screenshot({ path: out + '/cg2_ask.png' }); await tap(p, 360, 262, 1500); await p.screenshot({ path: out + '/cg2_bought.png' });
    const had = await gems(); ok(had < 5000 && /owned=\{[^}]*true/.test(await kept(p)), 'a costume is paid with crystals: ' + had);
    await tap(p, 591, 61, 1200); await p.screenshot({ path: out + '/cg2_currency.png' });
    await tap(p, 240, 150, 2500); await p.screenshot({ path: out + '/cg2_adgems.png' });
    ok((await log(p)).includes('ad:rewarded') && (await gems()) === had + 15, 'an advert gives 15 crystals');
    await tap(p, 150, 368, 1500); await tap(p, 690, 358, 1500); await p.screenshot({ path: out + '/cg2_place.png' }); await tap(p, 670, 323, 1500); await tap(p, 422, 343, 1800); await tap(p, 777, 37, 1500);     // start, fight, skip the scene
    for (let i = 1; i <= 3; i++) {
      const down = await p.waitForFunction((n) => __log.filter((x) => x === 'gameplayStop').length >= n, i, { timeout: 60000 }).then(() => true, () => false);
      await p.waitForTimeout(700); if (i === 1) await p.screenshot({ path: out + '/cg2_down.png' });
      await tap(p, 422, 270, 2500); if (i === 1) await p.screenshot({ path: out + '/cg2_lost.png' });
      ok(down && !(await log(p)).includes('ad:midgame'), 'fight ' + i + ' ends, no advert so far');
      await tap(p, 323, 346, 2500);
    }
    ok((await log(p)).filter((x) => x === 'ad:midgame').length === 1, 'an advert after the third fight'); await p.screenshot({ path: out + '/cg2_next.png' });
    return end();
  }
  if (part === '3') {                                  // the connection is lost during the first fight, the site has no adverts yet
    cut = true; slow = false; await c.addInitScript(() => { window.__noads = true; });
    const p = await open(); await tap(p, 422, 340); await tap(p, 422, 344, 3000);
    ok(await until(p, () => __log.includes('gameplayStop')), 'the hero falls'); await p.waitForTimeout(700); await tap(p, 422, 207, 2500);
    ok((await log(p)).filter((x) => x === 'gameplayStart').length === 2, 'without adverts getting up is a gift, once');
    ok(await until(p, () => __log.filter((x) => x === 'gameplayStop').length === 2), 'he falls again'); await p.waitForTimeout(1500); await p.screenshot({ path: out + '/cg3_over.png' });
    await tap(p, 519, 346, 6000); await p.screenshot({ path: out + '/cg3_lost.png' });
    cut = false; await p.waitForTimeout(8000); await p.screenshot({ path: out + '/cg3_back.png' });
    for (let i = errs.length; i--;) if (/404/.test(errs[i])) errs.splice(i, 1);
    return end();
  }
  let p = await open();
  ok(!asked.includes('more.bin'), 'the second part is not asked for before the first fight');
  ok(await p.evaluate(() => performance.now()) > 0 && !(await log(p)).some((x) => x.startsWith('gameplayStart')), 'the title is no gameplay');
  await p.screenshot({ path: out + '/cg_title.png' });
  await tap(p, 422, 340); await p.screenshot({ path: out + '/cg_howto.png' });
  await tap(p, 422, 344, 3000); ok((await log(p)).includes('gameplayStart'), 'two taps lead into the fight'); await p.screenshot({ path: out + '/cg_fight.png' });
  ok(asked.includes('more.bin'), 'the second part comes during the fight');
  await p.keyboard.down('j'); await p.waitForTimeout(14000); await p.keyboard.up('j');       // some coins first
  // then he stands still and falls; the site offers to get up
  ok(await until(p, () => __log.filter((x) => x === 'gameplayStop').length >= 1, 100000), 'the hero falls'); await p.waitForTimeout(800); await p.screenshot({ path: out + '/cg_again.png' });
  await tap(p, 422, 207, 2500); ok((await log(p)).includes('ad:rewarded') && (await log(p)).filter((x) => x === 'gameplayStart').length === 2, 'an advert gets him up');
  await p.screenshot({ path: out + '/cg_risen.png' });
  ok(await until(p, () => __log.filter((x) => x === 'gameplayStop').length >= 2 && __log.includes('save'), 100000), 'the second fall ends the run'); await p.waitForTimeout(1500); await p.screenshot({ path: out + '/cg_results.png' });
  await tap(p, 238, 346, 2200); ok((await log(p)).filter((x) => x === 'ad:rewarded').length === 2, 'the coins are doubled for an advert'); await p.screenshot({ path: out + '/cg_doubled.png' });
  await tap(p, 519, 346, 1200); await p.screenshot({ path: out + '/cg_wait.png' }); slow = false;
  await p.waitForTimeout(6000); await p.screenshot({ path: out + '/cg_after.png' });
  ok(!(await log(p)).includes('ad:midgame'), 'no advert between the first runs');
  ok(/coins=[1-9]/.test(await kept(p)), 'the progress is given to the site');
  await p.close(); asked.length = 0;
  p = await open(); ok(asked.includes('more.bin'), 'a returning player gets the whole game at once');
  await tap(p, 422, 340, 3000); await p.screenshot({ path: out + '/cg_map.png' });
  return end();
})().catch((e) => { console.log('FAIL', e.message, errs.slice(0, 4)); process.exit(1); });
