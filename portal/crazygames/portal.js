// The page's side of the CrazyGames edition (portal.gd talks to window.__portal): the SDK, the save, the adverts and
// the second part of the game. Without the SDK (a preview on another page) the game plays on without adverts.
(function () {
  const KEY = 'vesperrot.save';
  const tongue = (navigator.language || '').slice(0, 2).toLowerCase();
  const lang = ['ru', 'en', 'uk', 'be', 'pl', 'de'].includes(tongue) ? tongue : tongue === 'kk' ? 'ru' : 'en';
  window.__lang = document.documentElement.lang = (function () { try { return localStorage.getItem('vesperrot.lang') || lang; } catch (e) { return lang; } })();
  let sdk = null, save = '', said = '', part = 0, asked = false, muted = false, show = false, engine = null, timer = 0, sent = 0;
  const safe = (f, or) => { try { return f(); } catch (e) { return or; } };
  const local = { get: () => safe(() => localStorage.getItem(KEY), '') || '', set: (t) => safe(() => localStorage.setItem(KEY, t)) };
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));

  async function sdkUp() {
    const s = window.CrazyGames && window.CrazyGames.SDK;
    if (!s) return;
    const up = await Promise.race([s.init().then(() => true, () => false), wait(5000).then(() => false)]);
    if (!up || s.environment === 'disabled') return;
    sdk = s;
    safe(() => sdk.game.loadingStart());
    const hush = () => { muted = !!safe(() => sdk.game.settings.muteAudio, false); };
    hush(); safe(() => sdk.game.addSettingsChangeListener(hush));
  }
  async function bytes(url, tell) {
    const r = await fetch(url);
    if (!r.ok) throw new Error(url + ' ' + r.status);
    const all = Number(r.headers.get('Content-Length')) || window.__MORE_SIZE || 0, got = []; let n = 0;
    for (const rd = r.body.getReader(); ;) {
      const { done, value } = await rd.read();
      if (done) break;
      got.push(value); n += value.length; if (tell && all) tell(Math.min(99, Math.floor(n * 100 / all)));
    }
    return new Blob(got).arrayBuffer();
  }
  function put() {
    timer = 0; sent = Date.now();
    if (sdk) safe(() => sdk.data.setItem(KEY, save));
  }

  window.__portal = {
    // before the engine starts: the SDK, the save, and for a returning player the whole game at once
    async prepare(e) {
      engine = e;
      await sdkUp();
      save = (sdk && safe(() => sdk.data.getItem(KEY), '')) || local.get();
      if (save) { asked = true; await engine.preloadFile('more.bin', '/more.pck').then(() => { part = 100; }, () => { asked = false; }); }
    },
    saved: () => save,
    put(t) { save = t; local.set(t); if (!timer) timer = setTimeout(put, Math.max(0, 1500 - (Date.now() - sent))); },
    loaded() { safe(() => sdk && sdk.game.loadingStop()); },
    fight(on) { safe(() => sdk && (on ? sdk.game.gameplayStart() : sdk.game.gameplayStop())); if (on) window.__portal.more(); },
    happy() { safe(() => sdk && sdk.game.happytime()); },
    // the second part: asked for once the first fight is on, so the first load stays small
    async more() {
      if (asked) return;
      asked = true;
      for (; ;) {
        try { const b = await bytes('more.bin', (p) => { part = p; }); engine.copyToFS('/more.pck', b); part = 100; return; }
        catch (e) { part = -1; await wait(4000); }
      }
    },
    part: () => part,
    ads: () => !!sdk,
    advert(kind) {
      said = '';
      const end = (what) => { if (!said) { said = what; show = false; const c = document.getElementById('canvas'); if (c) c.focus(); } };
      const late = setTimeout(() => end('fail'), 12000);      // nothing came at all
      show = true;
      try {
        sdk.ad.requestAd(kind, {
          adStarted() { clearTimeout(late); },
          adFinished() { clearTimeout(late); end('done'); },
          adError(e) { clearTimeout(late); end(/disabled|basic/i.test(String((e && (e.code || e.message)) || e)) ? 'none' : 'fail'); },
        });
      } catch (e) { clearTimeout(late); end('none'); }
    },
    said: () => said,
    quiet: () => muted || show || document.hidden,
    speak(what) { window.__lang = document.documentElement.lang = what; safe(() => localStorage.setItem('vesperrot.lang', what)); },
  };
  addEventListener('visibilitychange', () => { if (document.hidden && timer) { clearTimeout(timer); put(); } });
  addEventListener('keydown', (e) => { if (/^(Arrow|Space)/.test(e.code)) e.preventDefault(); });
})();
