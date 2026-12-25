// Two phones in one match of DEAD ROYALE on a real server: node royale.js ws://127.0.0.1:8790 [seconds]
// The gate, the wait, bots, moving, a lie about health, a broken line and the way back, leaving.
const [, , base, secs = '12'] = process.argv; let bad = 0;
const check = (ok, what) => { if (!ok) { bad++; console.log('FAIL', what); } else console.log('ok  ', what); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const line = (key, more = '') => new Promise((done, no) => {
  const ws = new WebSocket(`${base}/royale?key=${key}&nick=${encodeURIComponent('Тест ' + key[0])}&hero=lisa${more}`), l = { ws, all: [], snaps: 0, bytes: 0 };
  ws.onmessage = (e) => { const m = JSON.parse(e.data); l[m.t] = m; if (m.t === 's') { l.snaps++; l.bytes += e.data.length; if (m.g) l.g = m.g; for (const v of m.e || []) l.all.push(v); } };
  ws.onopen = () => done(l); ws.onerror = no; ws.onclose = () => { l.shut = true; };
});
(async () => {
  const a = await line('aaaaaaaa1'), b = await line('bbbbbbbb2'), h = await line('cccccccc3', '&hand=1');
  await wait(1500);
  check(a.hello && a.hello.id === b.hello.id, 'both come into the same match');
  check(h.hello.hand && h.hello.id !== a.hello.id, 'own aim has a match of its own');
  check(a.wait && a.wait.n === 2, 'the wait shows how many are here');
  h.ws.send('bye');
  for (let i = 0; i < 20 && !a.s; i++) await wait(1000);
  check(a.start && a.start.who.length === 12 && a.start.who.filter((w) => !w[4]).length === 2, 'twelve start, ten of them bots');
  check(a.start.who.some((w) => w[1] === 'Тест a'), 'by name');
  check(a.s.me[2] === 100 && a.g.length >= 0, 'health and loot come from the server');
  const x = a.s.me[0], bars = require('../../../assets/data/royale.json').places[a.s.me[16]].bars;
  const free = (d) => x + d * 6 > 1 && x + d * 6 < 71 && !bars.some(([q]) => (q - x) * d > 0 && (q - x) * d < 7);      // no barricade on the way
  const dir = [1, -1].find(free) || 1;
  a.ws.send(JSON.stringify({ i: [dir, 0, 0], hp: 999, x: 40 })); await wait(1000);
  const went = Math.abs(a.s.me[0] - x);
  check(went > 2.5 && went < 5, `walks as fast as allowed: ${went.toFixed(2)} in a second`);
  a.ws.send(JSON.stringify({ i: [0, 1, 0] })); await wait(900);
  check(a.all.some((e) => e[0] === 'shot' && e[1] === a.hello.me), 'the shot is told');
  check(a.s.me[5][0][2] < 12, 'and costs a round');
  a.ws.send('nonsense'); a.ws.send(JSON.stringify({ a: 'slot', v: 99 })); a.ws.send(JSON.stringify({ a: 'go' })); a.ws.send(JSON.stringify([])); a.ws.send('null');
  a.ws.close(); await wait(1500);
  const c = await line('aaaaaaaa1', '&match=' + a.hello.id); await wait(700);
  check(c.hello && c.hello.me === a.hello.me && c.hello.begun && c.s, 'back in the same body');
  const late = await line('dddddddd4', '&match=' + a.hello.id); await wait(400);
  check(late.late, 'a stranger does not come in late');
  const s0 = b.snaps, y0 = b.bytes, t0 = Date.now(); await wait(secs * 1000);
  const n = (b.snaps - s0) / (Date.now() - t0) * 1000;
  check(b.end || n > 7, `${n.toFixed(1)} pictures a second, ${Math.round((b.bytes - y0) / Math.max(1, b.snaps - s0))} letters each`);
  c.ws.send('bye'); for (let i = 0; i < 40 && !c.shut; i++) await wait(200);      // far away the line closes later
  check(c.shut, 'whoever leaves is out');
  b.ws.send('bye'); await wait(300);
  console.log(bad ? `${bad} failed` : 'all fine'); process.exit(bad ? 1 : 0);
})().catch((e) => { console.log('FAIL', e.message || e); process.exit(1); });
