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
  // the language: the one picked before, else the one of the phone; English where the game does not speak it
  const NAMES = { ru: 'Русский', en: 'English', uk: 'Українська', be: 'Беларуская', pl: 'Polski', de: 'Deutsch' };
  const MORE = ['uk', 'be', 'pl', 'de'];
  const BOOK = {                          // by the English phrase, in the order of MORE
    "Nickname: 3 to 16 letters or digits": ["Нік: від 3 до 16 літер або цифр", "Нік: ад 3 да 16 літар або лічбаў", "Nick: od 3 do 16 liter lub cyfr", "Nickname: 3 bis 16 Buchstaben oder Ziffern"],
    "Check the e-mail: it looks wrong": ["Перевір пошту: схоже на помилку", "Праверы пошту: падобна на памылку", "Sprawdź e-mail: wygląda na błędny", "Prüfe die E-Mail: Sie sieht falsch aus"],
    "Password: 8 characters or more": ["Пароль: від 8 символів", "Пароль: ад 8 сімвалаў", "Hasło: co najmniej 8 znaków", "Passwort: mindestens 8 Zeichen"],
    "This nickname is taken, try another": ["Цей нік уже зайнято, придумай інший", "Гэты нік ужо заняты, прыдумай іншы", "Ten nick jest zajęty, wymyśl inny", "Dieser Nickname ist vergeben, nimm einen anderen"],
    "This e-mail already has an account. Tap \"Sign in\"": ["На цю пошту акаунт уже є. Натисни «Вхід»", "На гэтую пошту акаўнт ужо ёсць. Націсні «Уваход»", "Ten e-mail ma już konto. Naciśnij „Logowanie”", "Diese E-Mail hat schon ein Konto. Tippe auf „Anmelden“"],
    "Wrong password, nickname or e-mail": ["Неправильний пароль, нік або пошта", "Няправільны пароль, нік або пошта", "Złe hasło, nick lub e-mail", "Falsches Passwort, falscher Nickname oder falsche E-Mail"],
    "Too many attempts. Wait 15 minutes": ["Забагато спроб. Зачекай 15 хвилин", "Занадта шмат спроб. Пачакай 15 хвілін", "Za dużo prób. Poczekaj 15 minut", "Zu viele Versuche. Warte 15 Minuten"],
    "No connection to the server. Check your internet": ["Нема зв'язку із сервером. Перевір інтернет", "Няма сувязі з серверам. Праверы інтэрнэт", "Brak połączenia z serwerem. Sprawdź internet", "Keine Verbindung zum Server. Prüfe dein Internet"],
    "Please sign in again": ["Потрібно увійти ще раз", "Трэба ўвайсці яшчэ раз", "Zaloguj się ponownie", "Bitte melde dich neu an"],
    "show": ["показати", "паказаць", "pokaż", "zeigen"],
    "hide": ["сховати", "схаваць", "ukryj", "verbergen"],
    "Nickname": ["Нік", "Нік", "Nick", "Nickname"],
    "E-mail": ["Пошта", "Пошта", "E-mail", "E-Mail"],
    "Password, 8+ characters": ["Пароль, від 8 символів", "Пароль, ад 8 сімвалаў", "Hasło, min. 8 znaków", "Passwort, ab 8 Zeichen"],
    "CREATE ACCOUNT": ["СТВОРИТИ АКАУНТ", "СТВАРЫЦЬ АКАЎНТ", "ZAŁÓŻ KONTO", "KONTO ERSTELLEN"],
    "By signing up you agree to the ": ["Реєструючись, ти погоджуєшся з ", "Рэгіструючыся, ты згаджаешся з ", "Rejestrując się, akceptujesz ", "Mit der Registrierung akzeptierst du die "],
    "privacy policy": ["політикою конфіденційності", "палітыкай прыватнасці", "politykę prywatności", "Datenschutzerklärung"],
    "E-mail or nickname": ["Пошта або нік", "Пошта або нік", "E-mail lub nick", "E-Mail oder Nickname"],
    "Password": ["Пароль", "Пароль", "Hasło", "Passwort"],
    "SIGN IN": ["ВХІД", "УВАХОД", "LOGOWANIE", "ANMELDEN"],
    "SIGN UP": ["РЕЄСТРАЦІЯ", "РЭГІСТРАЦЫЯ", "REJESTRACJA", "REGISTRIEREN"],
    "NEW PASSWORD": ["ЗМІНИТИ ПАРОЛЬ", "ЗМЯНІЦЬ ПАРОЛЬ", "ZMIEŃ HASŁO", "NEUES PASSWORT"],
    "SIGN OUT": ["ВИЙТИ", "ВЫЙСЦІ", "WYLOGUJ", "ABMELDEN"],
    "DELETE ACCOUNT": ["ВИДАЛИТИ АКАУНТ", "ВЫДАЛІЦЬ АКАЎНТ", "USUŃ KONTO", "KONTO LÖSCHEN"],
    "CLOSE": ["ЗАКРИТИ", "ЗАКРЫЦЬ", "ZAMKNIJ", "SCHLIESSEN"],
    "Old password": ["Старий пароль", "Стары пароль", "Stare hasło", "Altes Passwort"],
    "New password, 8+ characters": ["Новий пароль, від 8 символів", "Новы пароль, ад 8 сімвалаў", "Nowe hasło, min. 8 znaków", "Neues Passwort, ab 8 Zeichen"],
    "CHANGE": ["ЗМІНИТИ", "ЗМЯНІЦЬ", "ZMIEŃ", "ÄNDERN"],
    "Friend's nickname": ["Нік друга", "Нік сябра", "Nick znajomego", "Nickname des Freundes"],
    "ADD FRIEND": ["ДОДАТИ ДРУГА", "ДАДАЦЬ СЯБРА", "DODAJ ZNAJOMEGO", "FREUND HINZUFÜGEN"],
    "Request sent. You will be friends once it is accepted": ["Запит надіслано. Ви станете друзями, коли його приймуть", "Запыт адпраўлены. Вы станеце сябрамі, калі яго прымуць", "Zaproszenie wysłane. Będziecie znajomymi, gdy je przyjmie", "Anfrage gesendet. Ihr seid Freunde, sobald sie angenommen wird"],
    "You are friends now": ["Тепер ви друзі", "Цяпер вы сябры", "Jesteście znajomymi", "Ihr seid jetzt Freunde"],
    "There is no such nickname": ["Такого ніка немає", "Такога ніка няма", "Nie ma takiego nicku", "Diesen Nickname gibt es nicht"],
    "This is your own nickname": ["Це твій власний нік", "Гэта твой уласны нік", "To twój własny nick", "Das ist dein eigener Nickname"],
    "You are friends already": ["Ви вже друзі", "Вы ўжо сябры", "Już jesteście znajomymi", "Ihr seid schon Freunde"],
    "Too many friends": ["Забагато друзів", "Занадта шмат сяброў", "Za dużo znajomych", "Zu viele Freunde"],
    "Too many requests. Wait an hour": ["Забагато запитів. Зачекай годину", "Занадта шмат запытаў. Пачакай гадзіну", "Za dużo zaproszeń. Poczekaj godzinę", "Zu viele Anfragen. Warte eine Stunde"],
    "CHOOSE A PHOTO": ["ВИБРАТИ ФОТО", "ВЫБРАЦЬ ФОТА", "WYBIERZ ZDJĘCIE", "FOTO WÄHLEN"],
    "DONE": ["ГОТОВО", "ГАТОВА", "GOTOWE", "FERTIG"],
    "Only friends see your photo. Drag it and set the size": ["Фото бачать лише друзі. Посунь його і вибери розмір", "Фота бачаць толькі сябры. Перасунь яго і выберы памер", "Zdjęcie widzą tylko znajomi. Przesuń je i ustaw rozmiar", "Nur Freunde sehen dein Foto. Verschiebe es und stelle die Größe ein"],
    "This file is not a picture": ["Цей файл не схожий на картинку", "Гэты файл не падобны на карцінку", "Ten plik nie jest obrazem", "Diese Datei ist kein Bild"],
    "Size": ["Розмір", "Памер", "Rozmiar", "Größe"],
    "BACK": ["НАЗАД", "НАЗАД", "WSTECZ", "ZURÜCK"],
    "The account and all progress will be gone forever.": ["Акаунт і весь прогрес зникнуть назавжди.", "Акаўнт і ўвесь прагрэс знікнуць назаўсёды.", "Konto i cały postęp znikną na zawsze.", "Das Konto und der ganze Fortschritt sind dann für immer weg."],
    "DELETE FOREVER": ["ВИДАЛИТИ НАЗАВЖДИ", "ВЫДАЛІЦЬ НАЗАЎСЁДЫ", "USUŃ NA ZAWSZE", "FÜR IMMER LÖSCHEN"],
    "Sign in": ["Вхід у гру", "Уваход у гульню", "Logowanie do gry", "Anmeldung"],
    " · progress not sent yet": [" · прогрес ще не надіслано", " · прагрэс яшчэ не адпраўлены", " · postęp jeszcze niewysłany", " · Fortschritt noch nicht gesendet"],
    " · progress is on the server": [" · прогрес на сервері", " · прагрэс на серверы", " · postęp jest na serwerze", " · Fortschritt ist auf dem Server"],
    "PLAY WITHOUT AN ACCOUNT": ["ГРАТИ БЕЗ ВХОДУ", "ГУЛЯЦЬ БЕЗ УВАХОДУ", "GRAJ BEZ KONTA", "OHNE KONTO SPIELEN"],
    "The server is unavailable right now": ["Сервер зараз недоступний", "Сервер зараз недаступны", "Serwer jest teraz niedostępny", "Der Server ist gerade nicht erreichbar"],
    "Saving…": ["Зберігаю…", "Захоўваю…", "Zapisuję…", "Speichere …"],
    "The latest progress was not sent: no connection. Tap \"Sign out\" again to leave anyway": ["Останній прогрес не надіслано: нема зв'язку. Натисни «Вийти» ще раз, якщо все одно", "Апошні прагрэс не адпраўлены: няма сувязі. Націсні «Выйсці» яшчэ раз, калі ўсё роўна", "Ostatni postęp nie został wysłany: brak połączenia. Naciśnij „Wyloguj” jeszcze raz, by mimo to wyjść", "Der letzte Fortschritt wurde nicht gesendet: keine Verbindung. Tippe noch einmal auf „Abmelden“, um trotzdem zu gehen"],
    "One moment…": ["Секунду…", "Секунду…", "Chwileczkę…", "Einen Moment …"],
    "Wrong password": ["Неправильний пароль", "Няправільны пароль", "Złe hasło", "Falsches Passwort"],
    "The server did not answer, try again": ["Сервер не відповів, спробуй ще раз", "Сервер не адказаў, паспрабуй яшчэ раз", "Serwer nie odpowiedział, spróbuj ponownie", "Der Server antwortet nicht, versuch es noch einmal"],
    "Password changed": ["Пароль змінено", "Пароль зменены", "Hasło zmienione", "Passwort geändert"],
  };
  const phone = (navigator.languages || [navigator.language || '']).map((l) => l.slice(0, 2).toLowerCase()).map((l) => (l === 'kk' ? 'ru' : l)).find((l) => NAMES[l]) || 'en';
  let lang = NAMES[box.get('lang')] ? box.get('lang') : phone;
  const T = (ru, en) => { const at = MORE.indexOf(lang); return lang === 'ru' ? ru : at >= 0 && BOOK[en] ? BOOK[en][at] : at === 0 || at === 1 ? ru : en; };
  function speak(what) {
    lang = NAMES[what] ? what : 'en';
    window.__lang = document.documentElement.lang = lang;       // src/account.gd looks at it
  }
  speak(lang);
  const SAID = () => ({
    nick: T('Ник: от 3 до 16 букв или цифр', 'Nickname: 3 to 16 letters or digits'), mail: T('Проверь почту: похоже на ошибку', 'Check the e-mail: it looks wrong'), pass: T('Пароль: от 8 символов', 'Password: 8 characters or more'),
    nick_taken: T('Этот ник уже занят, придумай другой', 'This nickname is taken, try another'), mail_taken: T('На эту почту аккаунт уже есть. Нажми «Вход»', 'This e-mail already has an account. Tap "Sign in"'),
    wrong: T('Неверный пароль, ник или почта', 'Wrong password, nickname or e-mail'), often: T('Слишком много попыток. Подожди 15 минут', 'Too many attempts. Wait 15 minutes'), net: T('Нет связи с сервером. Проверь интернет', 'No connection to the server. Check your internet'),
    session: T('Нужно войти ещё раз', 'Please sign in again'),
  });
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
    gift = { id: a.id, nick: a.nick, admin: !!a.admin, save: a.save, owner: !owner ? 'nobody' : owner === a.id ? 'mine' : 'other', dirty: !!(acc && acc.dirty) || box.get('unsent') === a.id, same: !fresh && !!acc && acc.seen === a.rev };
    acc = { ...(acc || {}), id: a.id, nick: a.nick, mail: a.mail, rev: a.rev };
    if (a.token) { acc.token = a.token; acc.dirty = false; }
    keep(); box.set('unsent', null);
  }
  function leave() {                    // the phone was signed out by the server: what was not sent is remembered
    if (acc && acc.dirty) box.set('unsent', acc.id);
    acc = null; keep(); open('in', SAID().session);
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
  const field = (name, kind, hint, auto, more) => `<label class="${more || ''}"><input name="${name}" type="${kind}" placeholder="${hint}" aria-label="${hint}" autocomplete="${auto}" autocapitalize="none" autocorrect="off" spellcheck="false" maxlength="${name === 'nick' ? 16 : 128}" required>${kind === 'password' ? `<button type="button" class="eye">${T('показать', 'show')}</button>` : ''}</label>`;
  const VIEWS = {
    join: () => `<form>${field('nick', 'text', T('Ник', 'Nickname'), 'nickname')}${field('mail', 'email', T('Почта', 'E-mail'), 'email')}${field('pass', 'password', T('Пароль, от 8 символов', 'Password, 8+ characters'), 'new-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">${T('СОЗДАТЬ АККАУНТ', 'CREATE ACCOUNT')}</button><div class="note">${T('Регистрируясь, ты соглашаешься с ', 'By signing up you agree to the ')}<a href="${home}privacy.html${T('', '#en')}" target="_blank" rel="noopener">${T('политикой конфиденциальности', 'privacy policy')}</a></div></form>`,
    in: () => `<form>${field('who', 'text', T('Почта или ник', 'E-mail or nickname'), 'username', 'wide')}${field('pass', 'password', T('Пароль', 'Password'), 'current-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">${T('ВОЙТИ', 'SIGN IN')}</button></form>`,
    me: () => `<div class="who"><b></b><small></small></div><div class="row"><button class="alt" data-do="fresh">${T('СМЕНИТЬ ПАРОЛЬ', 'NEW PASSWORD')}</button><button class="alt" data-do="out">${T('ВЫЙТИ', 'SIGN OUT')}</button>
      <button class="alt" data-do="forget">${T('УДАЛИТЬ АККАУНТ', 'DELETE ACCOUNT')}</button><button class="alt" data-do="close">${T('ЗАКРЫТЬ', 'CLOSE')}</button></div><div class="say"></div>`,
    fresh: () => `<form>${field('pass', 'password', T('Старый пароль', 'Old password'), 'current-password', 'wide withe')}${field('fresh', 'password', T('Новый пароль, от 8 символов', 'New password, 8+ characters'), 'new-password', 'wide withe')}
      <div class="say" role="alert"></div><button class="go">${T('СМЕНИТЬ', 'CHANGE')}</button><button type="button" class="alt back" data-do="me">${T('НАЗАД', 'BACK')}</button></form>`,
    pal: () => `<form>${field('who', 'text', T('Ник друга', "Friend's nickname"), 'off', 'wide')}
      <div class="say" role="alert"></div><button class="go">${T('ДОБАВИТЬ ДРУГА', 'ADD FRIEND')}</button><button type="button" class="alt back" data-do="close">${T('ЗАКРЫТЬ', 'CLOSE')}</button></form>`,
    pic: () => `<div class="crop"><canvas width="320" height="320"></canvas><div><input type="range" min="1" max="4" step="0.01" value="1" aria-label="${T('Размер', 'Size')}" disabled>
      <label class="alt pick">${T('ВЫБРАТЬ ФОТО', 'CHOOSE A PHOTO')}<input type="file" accept="image/*"></label><button class="go" data-do="paint" disabled>${T('ГОТОВО', 'DONE')}</button><button class="alt" data-do="close">${T('ЗАКРЫТЬ', 'CLOSE')}</button></div></div>
      <div class="say good">${T('Фото видят только друзья. Подвинь его и выбери размер', 'Only friends see your photo. Drag it and set the size')}</div>`,
    forget: () => `<form><div class="say">${T('Аккаунт и весь прогресс исчезнут навсегда.', 'The account and all progress will be gone forever.')}</div>${field('pass', 'password', T('Пароль', 'Password'), 'current-password', 'wide withe')}
      <button class="go">${T('УДАЛИТЬ НАВСЕГДА', 'DELETE FOREVER')}</button><button type="button" class="alt back" data-do="me">${T('НАЗАД', 'BACK')}</button></form>`,
  };
  const $ = (q) => root.querySelector(q);
  function tell(text, good) { const s = $('.say'); if (s) { s.textContent = text || ''; s.classList.toggle('good', !!good); } }

  function open(name, text) {
    view = name;
    const door = name === 'join' || name === 'in';
    root.className = 'on' + (door ? '' : ' over');
    root.replaceChildren(el(`<div class="hall"><section class="card" role="dialog" aria-label="${T('Вход в игру', 'Sign in')}"><div class="in">
      ${door ? `<div class="tabs"><button data-do="join">${T('РЕГИСТРАЦИЯ', 'SIGN UP')}</button><button data-do="in">${T('ВХОД', 'SIGN IN')}</button><label class="tongue"><b>${lang.toUpperCase()}</b><select aria-label="Language">${Object.keys(NAMES).map((l) => `<option value="${l}"${l === lang ? ' selected' : ''}>${NAMES[l]}</option>`).join('')}</select></label></div>` : ''}${VIEWS[name]()}</div></section></div>`));
    if (door) $(`[data-do=${name}]`).classList.add('now');
    if (name === 'me') {
      $('.who b').textContent = acc.nick;
      $('.who small').textContent = acc.mail + (acc.dirty ? T(' · прогресс ещё не отправлен', ' · progress not sent yet') : T(' · прогресс на сервере', ' · progress is on the server'));
    }
    tell(text || (name === 'forget' ? T('Аккаунт и весь прогресс исчезнут навсегда.', 'The account and all progress will be gone forever.') : ''));
    if (guest) offerGuest();
    if (name === 'pic') crop();
    fit();
  }

  // ---- the picture of the player: cut round on the phone, only a small copy without any data about the photo leaves it
  const SIDE = 160;
  let cut = null;                       // {img, x, y: the middle on the photo in parts of it, zoom}
  function paint(c, side) {
    const g = c.getContext('2d'), w = cut.img.naturalWidth, h = cut.img.naturalHeight, part = Math.min(w, h) / cut.zoom;
    cut.x = Math.min(1 - part / w / 2, Math.max(part / w / 2, cut.x)); cut.y = Math.min(1 - part / h / 2, Math.max(part / h / 2, cut.y));
    g.fillStyle = '#1a0f38'; g.fillRect(0, 0, side, side); g.imageSmoothingQuality = 'high';
    g.drawImage(cut.img, cut.x * w - part / 2, cut.y * h - part / 2, part, part, 0, 0, side, side);
    return part;
  }
  function photo(url) { return new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = url; }); }
  function crop() {
    const c = $('canvas'), size = $('[type=range]'), file = $('[type=file]');
    let hold = null;
    cut = null;
    file.addEventListener('change', async () => {
      if (!file.files[0]) return;
      const url = URL.createObjectURL(file.files[0]);
      try {
        const img = await photo(url);
        if (view !== 'pic') return;
        cut = { img, x: 0.5, y: 0.5, zoom: 1 };
        size.value = 1; size.disabled = $('.go').disabled = false;
        paint(c, c.width); tell(T('Фото видят только друзья. Подвинь его и выбери размер', 'Only friends see your photo. Drag it and set the size'), true);
      } catch (e) { tell(T('Этот файл не похож на картинку', 'This file is not a picture')); }
      file.value = '';
    });
    size.addEventListener('input', () => { cut.zoom = Number(size.value); paint(c, c.width); });
    c.addEventListener('pointerdown', (e) => { if (cut) { hold = { x: e.clientX, y: e.clientY }; c.setPointerCapture(e.pointerId); } });
    c.addEventListener('pointermove', (e) => {
      if (!hold) return;
      const k = Math.min(cut.img.naturalWidth, cut.img.naturalHeight) / cut.zoom / c.clientWidth;
      cut.x -= (e.clientX - hold.x) * k / cut.img.naturalWidth; cut.y -= (e.clientY - hold.y) * k / cut.img.naturalHeight;
      hold = { x: e.clientX, y: e.clientY }; paint(c, c.width);
    });
    for (const k of ['pointerup', 'pointercancel']) c.addEventListener(k, () => { hold = null; });
  }
  const small = (img) => { const c = document.createElement('canvas'), was = cut; c.width = c.height = SIDE; cut = { img, x: 0.5, y: 0.5, zoom: 1, ...(was && was.img === img ? was : {}) }; paint(c, SIDE); cut = was; return c.toDataURL('image/jpeg', 0.85).split(',')[1]; };
  let pics = [];                        // pictures the game has not taken yet: {id, data, mine: just chosen}
  async function send() {               // the server gets the picture once it is known whose it is
    const mine = box.get('pic');
    if (!mine || !acc || !acc.token || mine.sent === acc.id || me.face !== mine.id) return;
    const r = await api('pals', { ...me, do: 'paint', pic: mine.data, id: mine.id }, acc.token), now = box.get('pic');
    if (r.said === 'painted' && now && now.id === mine.id && acc) box.set('pic', { ...now, sent: acc.id });
  }
  function close() { root.className = ''; root.replaceChildren(); view = ''; if (document.activeElement) document.activeElement.blur(); const c = document.getElementById('canvas'); if (c) c.focus(); }
  function offerGuest() {
    if ($('[data-do=guest]') || (view !== 'join' && view !== 'in')) return;
    $('.in').appendChild(el(`<button class="alt" data-do="guest" style="margin-top:8px">${T('ИГРАТЬ БЕЗ ВХОДА', 'PLAY WITHOUT AN ACCOUNT')}</button>`));
    if (!$('.say').textContent) tell(T('Сервер сейчас недоступен', 'The server is unavailable right now'));
  }

  const DO = {
    paint() {
      if (!cut) return;
      const mine = { id: 'pic_' + [...crypto.getRandomValues(new Uint8Array(4))].map((b) => b.toString(16).padStart(2, '0')).join(''), data: small(cut.img) };
      box.set('pic', mine); pics.push({ ...mine, mine: true }); cut = null; close();
    },
    join: () => open('join'), in: () => open('in'), me: () => open('me'), fresh: () => open('fresh'), forget: () => open('forget'), close,
    guest() { gift = { guest: true }; close(); },
    async out() {
      tell(T('Сохраняю…', 'Saving…'), true);
      const saved = await push();
      if (!saved && acc && acc.dirty && !root.dataset.sure) { root.dataset.sure = '1'; tell(T('Последний прогресс не отправлен: нет связи. Нажми «Выйти» ещё раз, если всё равно', 'The latest progress was not sent: no connection. Tap "Sign out" again to leave anyway')); return; }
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
      i.type = hid ? 'text' : 'password'; b.textContent = hid ? T('скрыть', 'hide') : T('показать', 'show'); i.focus();
    } else if (b.dataset.do) DO[b.dataset.do]();
  });
  root.addEventListener('change', (e) => {
    if (!e.target.closest('.tongue')) return;
    const had = [...root.querySelectorAll('input')].map((i) => [i.name, i.value]);
    speak(e.target.value); box.set('lang', lang); open(view);
    for (const [n, v] of had) $(`[name=${n}]`).value = v;
  });
  root.addEventListener('input', (e) => { if (e.target.tagName !== 'INPUT' || view === 'pic') return; e.target.classList.remove('bad'); if (view !== 'forget') tell(''); });
  root.addEventListener('submit', async (e) => {
    e.preventDefault();
    const form = e.target, go = form.querySelector('.go'), v = Object.fromEntries(new FormData(form)), was = view;
    if (go.disabled) return;
    go.disabled = true;
    tell(T('Секунду…', 'One moment…'), true);
    if (was === 'pal') {
      const said = await friend({ ...me, do: 'add', who: v.who });
      go.disabled = false;
      if (view !== was) return;
      const good = said === 'asked' || said === 'friends';
      tell({ asked: T('Запрос отправлен. Вы станете друзьями, когда его примут', 'Request sent. You will be friends once it is accepted'), friends: T('Теперь вы друзья', 'You are friends now'),
        nobody: T('Такого ника нет', 'There is no such nickname'), self: T('Это твой собственный ник', 'This is your own nickname'), already: T('Вы уже друзья', 'You are friends already'),
        full: T('Друзей уже слишком много', 'Too many friends'), often: T('Слишком много запросов. Подожди час', 'Too many requests. Wait an hour') }[said] || SAID().net, good);
      if (good) form.reset();
      return;
    }
    const r = await api(was === 'fresh' ? 'pass' : was, v, acc && acc.token);
    go.disabled = false;
    if (view !== was) return;
    if (r.status !== 200) {
      tell((was === 'fresh' || was === 'forget') && r.error === 'wrong' ? T('Неверный пароль', 'Wrong password') : SAID()[r.error] || T('Сервер не ответил, попробуй ещё раз', 'The server did not answer, try again'));
      const bad = form.elements[{ nick_taken: 'nick', mail_taken: 'mail', wrong: 'pass' }[r.error] || r.error];
      if (bad && bad.classList) { bad.classList.add('bad'); bad.focus(); }
      return;
    }
    if (was === 'fresh') { open('me'); tell(T('Пароль изменён', 'Password changed'), true); return; }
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
  let top = '';                         // the tables of the best the game has not taken yet
  let pals = '';                        // the news of the friends the game has not taken yet
  let me = {};                          // what the game last said about itself: {face, level, doing}
  async function friend(body) {         // one word about the friends; the newest list goes to the game, except for what the window here has said itself
    if (!acc || !acc.token) return '';
    const who = acc.id, r = await api('pals', body, acc.token);
    if (r.status === 401) leave();
    if (r.status !== 200 || !acc || acc.id !== who) return '';
    pals = JSON.stringify({ ...r, said: view === 'pal' ? '' : r.said });
    return r.said;
  }
  window.__gate = {
    pal(what) { const b = JSON.parse(what); me = { face: b.face, level: b.level, doing: b.doing }; if (!b.do) { delete b.do; delete b.who; delete b.room; } friend(b); send(); },
    picture() { open('pic'); },
    async pic(who, id) {                // the picture `id` of a friend, or my own on another phone (who = '')
      const had = box.get('pic');
      if (!who && had && had.id === id) { pics.push(had); return; }
      if (!acc || !acc.token) return;
      const r = await api('pals', { do: 'look', who: who || acc.nick }, acc.token);
      if (r.status !== 200 || !r.pic) return;
      // drawn anew by the browser: whatever was sent, the game gets a small plain picture
      try { pics.push({ id: r.pic.id, data: small(await photo('data:image/jpeg;base64,' + r.pic.data)) }); } catch (e) {}
    },
    pics() { const p = pics; pics = []; return p.length ? JSON.stringify(p) : ''; },
    pals() { const p = pals; pals = ''; return p; },
    add() { if (acc) open('pal'); },
    async ask(mine) {                   // hands in the results of this phone and brings the tables
      if (!acc || !acc.token) { top = JSON.stringify({ error: 'door' }); return; }
      const who = acc.id, r = await api('top', JSON.parse(mine), acc.token);
      if (r.status === 401) leave();
      top = JSON.stringify(r.status === 200 && acc && acc.id === who ? r : { error: r.status === 401 ? 'door' : r.error || 'net' });
    },
    top() { const t = top; top = ''; return t; },
    take() { const g = gift; gift = null; if (g && !g.id) settled = true; return g ? JSON.stringify(g) : ''; },
    own() { settled = true; if (acc) { acc.seen = acc.rev; keep(); box.set('owner', acc.id); } },
    put(text) {
      last = text;
      if (acc && settled) { acc.dirty = true; keep(); later(3000); }
      else if (!acc && settled) box.set('unsent', box.get('owner'));     // played on without signing in
    },
    open() { open(acc ? 'me' : box.get('owner') ? 'in' : 'join'); },
    speak(what) { speak(what); box.set('lang', lang); },
    busy() { return view !== ''; },
  };
  hello();
})();
