// The door of the game: nick, mail and password before the title, and the progress kept on the server (server/worker.js).
// The game asks window.__gate through src/account.gd: take() what came from the server, put() a new save.
(function () {
  const root = document.createElement('div');
  root.id = 'gate';
  document.body.appendChild(root);
  const ask = window.fetch.bind(window);
  const home = /\.workers\.dev$|^localhost$|^127\.0\.0\.1$/.test(location.hostname) ? '' : 'https://%SITE%/';     // elsewhere (itch.io) the server is asked by its full name
  const box = {
    get(k) { try { return JSON.parse(localStorage.getItem('vesperrot.' + k)); } catch (e) { return null; } },
    set(k, v) { try { v === null ? localStorage.removeItem('vesperrot.' + k) : localStorage.setItem('vesperrot.' + k, JSON.stringify(v)); } catch (e) {} },
  };
  const SAID = {
    nick: 'Ник: от 3 до 16 букв или цифр', mail: 'Проверь почту: похоже на ошибку', pass: 'Пароль: от 8 символов',
    nick_taken: 'Этот ник уже занят, придумай другой', mail_taken: 'На эту почту аккаунт уже есть. Нажми «Вход»',
    wrong: 'Неверный пароль, ник или почта', often: 'Слишком много попыток. Подожди 15 минут', net: 'Нет связи с сервером. Проверь интернет',
    session: 'Нужно войти ещё раз',
  };
  let acc = box.get('account');         // {token, id, nick, mail, rev: on the server, seen: the rev this phone has, dirty: not sent yet}
  let gift = null;                      // what the game has not taken yet
  let last = '';                        // the newest save of the game
  let settled = false;                  // the game has decided which progress goes on
  let timer = 0, busy = false, view = '', guest = false;

  async function api(what, body, token, keep) {
    const stop = new AbortController(), t = setTimeout(() => stop.abort(), 15000);
    try {
      const r = await ask(home + 'api/' + what, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + (token || '') }, body: JSON.stringify(body || {}), signal: stop.signal, keepalive: !!keep });
      return { status: r.status, ...(await r.json()) };
    } catch (e) { return { status: 0, error: 'net' }; } finally { clearTimeout(t); }
  }

  // ---- the save
  const keep = () => box.set('account', acc);
  function handOver(a, fresh) {         // the server's answer goes to the game, which decides whose progress is newer
    const owner = box.get('owner');
    gift = { id: a.id, nick: a.nick, save: a.save, owner: !owner ? 'nobody' : owner === a.id ? 'mine' : 'other', dirty: !!(acc && acc.dirty) || box.get('unsent') === a.id, same: !fresh && !!acc && acc.seen === a.rev };
    acc = { ...(acc || {}), id: a.id, nick: a.nick, mail: a.mail, rev: a.rev };
    if (a.token) { acc.token = a.token; acc.dirty = false; }
    keep(); box.set('unsent', null);
  }
  function leave() {                    // the phone was signed out by the server: what was not sent is remembered
    if (acc && acc.dirty) box.set('unsent', acc.id);
    acc = null; keep(); open('in', SAID.session);
  }
  async function push(now) {
    clearTimeout(timer); timer = 0;
    if (!acc || !acc.token || !acc.dirty || !last || gift) return true;
    if (busy) { later(1500); return false; }
    busy = true;
    const sent = last, r = await api('save', { save: sent, rev: acc.rev }, acc.token, now && sent.length < 20000);
    busy = false;
    if (!acc) return true;
    if (r.status === 200) { acc.rev = acc.seen = r.rev; acc.dirty = last !== sent; keep(); if (acc.dirty) later(3000); return !acc.dirty; }
    if (r.status === 409) { handOver(r, true); return false; }
    if (r.status === 401) { leave(); return false; }
    later(20000);
    return false;
  }
  function later(ms) { if (!timer) timer = setTimeout(push, ms); }

  // ---- the pictures of the door
  const el = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstChild; };
  const field = (name, kind, hint, auto, more) => `<label class="${more || ''}"><input name="${name}" type="${kind}" placeholder="${hint}" aria-label="${hint}" autocomplete="${auto}" autocapitalize="none" autocorrect="off" spellcheck="false" maxlength="${name === 'nick' ? 16 : 128}" required>${kind === 'password' ? '<button type="button" class="eye">показать</button>' : ''}</label>`;
  const VIEWS = {
    join: () => `<form>${field('nick', 'text', 'Ник', 'nickname')}${field('mail', 'email', 'Почта', 'email')}${field('pass', 'password', 'Пароль, от 8 символов', 'new-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">СОЗДАТЬ АККАУНТ</button><div class="note">Регистрируясь, ты соглашаешься с <a href="${home}privacy.html" target="_blank" rel="noopener">политикой конфиденциальности</a></div></form>`,
    in: () => `<form>${field('who', 'text', 'Почта или ник', 'username', 'wide')}${field('pass', 'password', 'Пароль', 'current-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">ВОЙТИ</button></form>`,
    me: () => `<div class="who"><b></b><small></small></div><div class="row"><button class="alt" data-do="fresh">СМЕНИТЬ ПАРОЛЬ</button><button class="alt" data-do="out">ВЫЙТИ</button>
      <button class="alt" data-do="forget">УДАЛИТЬ АККАУНТ</button><button class="alt" data-do="close">ЗАКРЫТЬ</button></div><div class="say"></div>`,
    fresh: () => `<form>${field('pass', 'password', 'Старый пароль', 'current-password', 'wide withe')}${field('fresh', 'password', 'Новый пароль, от 8 символов', 'new-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">СМЕНИТЬ</button><button type="button" class="alt back" data-do="me">НАЗАД</button></form>`,
    forget: () => `<form><div class="say">Аккаунт и весь прогресс исчезнут навсегда.</div>${field('pass', 'password', 'Пароль', 'current-password', 'wide withe')}
      <button class="go">УДАЛИТЬ НАВСЕГДА</button><button type="button" class="alt back" data-do="me">НАЗАД</button></form>`,
  };
  const $ = (q) => root.querySelector(q);
  function tell(text, good) { const s = $('.say'); if (s) { s.textContent = text || ''; s.classList.toggle('good', !!good); } }

  function open(name, text) {
    view = name;
    const door = name === 'join' || name === 'in';
    root.className = 'on' + (door ? '' : ' over');
    root.replaceChildren(el(`<div class="hall"><section class="card" role="dialog" aria-label="Вход в игру"><div class="in">
      ${door ? '<div class="tabs"><button data-do="join">РЕГИСТРАЦИЯ</button><button data-do="in">ВХОД</button></div>' : ''}${VIEWS[name]()}</div></section></div>`));
    if (door) $(`[data-do=${name}]`).classList.add('now');
    if (name === 'me') {
      $('.who b').textContent = acc.nick;
      $('.who small').textContent = acc.mail + (acc.dirty ? ' · прогресс ещё не отправлен' : ' · прогресс на сервере');
    }
    tell(text || (name === 'forget' ? 'Аккаунт и весь прогресс исчезнут навсегда.' : ''));
    if (guest) offerGuest();
    fit();
  }
  function close() { root.className = ''; root.replaceChildren(); view = ''; if (document.activeElement) document.activeElement.blur(); const c = document.getElementById('canvas'); if (c) c.focus(); }
  function offerGuest() {
    if ($('[data-do=guest]') || (view !== 'join' && view !== 'in')) return;
    $('.in').appendChild(el('<button class="alt" data-do="guest" style="margin-top:8px">ИГРАТЬ БЕЗ ВХОДА</button>'));
    if (!$('.say').textContent) tell('Сервер сейчас недоступен');
  }

  const DO = {
    join: () => open('join'), in: () => open('in'), me: () => open('me'), fresh: () => open('fresh'), forget: () => open('forget'), close,
    guest() { gift = { guest: true }; close(); },
    async out() {
      tell('Сохраняю…', true);
      const saved = await push();
      if (!saved && acc && acc.dirty && !root.dataset.sure) { root.dataset.sure = '1'; tell('Последний прогресс не отправлен: нет связи. Нажми «Выйти» ещё раз, если всё равно'); return; }
      delete root.dataset.sure;
      if (acc) api('out', {}, acc.token);
      acc = null; keep(); open('in');
    },
  };
  root.addEventListener('click', (e) => {
    const b = e.target.closest('button');
    if (!b) return;
    if (b.classList.contains('eye')) {
      const i = b.parentNode.querySelector('input'), hid = i.type === 'password';
      i.type = hid ? 'text' : 'password'; b.textContent = hid ? 'скрыть' : 'показать'; i.focus();
    } else if (b.dataset.do) DO[b.dataset.do]();
  });
  root.addEventListener('input', (e) => { e.target.classList.remove('bad'); if (view !== 'forget') tell(''); });
  root.addEventListener('submit', async (e) => {
    e.preventDefault();
    const form = e.target, go = form.querySelector('.go'), v = Object.fromEntries(new FormData(form)), was = view;
    if (go.disabled) return;
    go.disabled = true;
    tell('Секунду…', true);
    const r = await api(was === 'fresh' ? 'pass' : was, v, acc && acc.token);
    go.disabled = false;
    if (view !== was) return;
    if (r.status !== 200) {
      tell((was === 'fresh' || was === 'forget') && r.error === 'wrong' ? 'Неверный пароль' : SAID[r.error] || 'Сервер не ответил, попробуй ещё раз');
      const bad = form.elements[{ nick_taken: 'nick', mail_taken: 'mail', wrong: 'pass' }[r.error] || r.error];
      if (bad && bad.classList) { bad.classList.add('bad'); bad.focus(); }
      return;
    }
    if (was === 'fresh') { open('me'); tell('Пароль изменён', true); return; }
    if (was === 'forget') { acc = null; keep(); box.set('owner', 'gone'); open('join'); return; }
    handOver(r, true);
    close();
  });
  for (const k of ['keydown', 'keyup', 'keypress']) root.addEventListener(k, (e) => e.stopPropagation());

  // the keyboard of a phone leaves little room: the door shrinks to what is seen
  function fit() {
    const v = window.visualViewport;
    if (!v || !view) return;
    const typing = root.contains(document.activeElement) && document.activeElement.tagName === 'INPUT' && v.height < innerHeight * 0.8;
    root.style.top = typing ? v.offsetTop + 'px' : ''; root.style.height = typing ? v.height + 'px' : '';
    root.classList.toggle('low', typing);
    if (typing) document.activeElement.scrollIntoView({ block: 'center' });
  }
  if (window.visualViewport) for (const k of ['resize', 'scroll']) visualViewport.addEventListener(k, fit);

  addEventListener('visibilitychange', () => { if (document.hidden) push(true); });
  addEventListener('online', () => push());

  async function hello() {
    if (acc && acc.token) {
      const r = await api('me', {}, acc.token);
      if (r.status === 200) handOver(r);
      else if (r.status === 401) leave();
      else { if (!gift) gift = { offline: true, nick: acc.nick }; setTimeout(hello, 30000); }     // plays on, the progress goes up later
      return;
    }
    open(box.get('owner') ? 'in' : 'join');
    const seen = await ask(home + 'api/ping').then((r) => r.json()).then((r) => r.game === 'vesperrot', () => false);
    if (!seen && !acc) { guest = true; offerGuest(); }
  }
  window.__gate = {
    take() { const g = gift; gift = null; if (g && !g.id) settled = true; return g ? JSON.stringify(g) : ''; },
    own() { settled = true; if (acc) { acc.seen = acc.rev; keep(); box.set('owner', acc.id); } },
    put(text) {
      last = text;
      if (acc && settled) { acc.dirty = true; keep(); later(3000); }
      else if (!acc && settled) box.set('unsent', box.get('owner'));     // played on without signing in
    },
    open() { open(acc ? 'me' : box.get('owner') ? 'in' : 'join'); },
    busy() { return view !== ''; },
  };
  hello();
})();
