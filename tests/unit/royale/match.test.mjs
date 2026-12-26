// The rules of DEAD ROYALE without a network: node tests/unit/royale/match.test.mjs
import fs from 'fs'; import { Match, served } from '../../../server/royale.js';
const d = JSON.parse(fs.readFileSync(new URL('../../../assets/data/royale.json', import.meta.url)));
let bad = 0, n = 0;
const check = (ok, what) => { n++; if (!ok) { bad++; console.log('FAIL', what); } };
const run = (m, s) => { for (let i = 0; i < s / d.step; i++) m.step(d.step); };
/** Two people face to face in an empty city, nothing else about. */
// where so many units of the street have nothing in the way
const clear = (id, long) => { let x = 8; while (d.places[id].bars.some(([q]) => q > x - 3 && q < x + long + 3)) x++; return x; };
const duel = (hand, gap = 5) => {
  const m = new Match(d, 7, hand), a = m.join({ name: 'a', hero: 'vesper' }), b = m.join({ name: 'b', hero: 'lisa' });
  for (const h of Object.values(m.places)) { h.calm = 1e9; h.nests = []; h.cover = []; h.p = { ...h.p, kinds: h.p.kinds }; }
  m.items = []; m.next = 1e9; m.direct = () => {}; m.rnd = () => 0.5;
  Object.assign(a, { place: 'city', x: 15, face: 1 }); Object.assign(b, { place: 'city', x: 15 + gap, face: -1 });
  return [m, a, b];
};
// the room waits until the fallen one has had his result: half of the matches ended without the table
{ const fallen = { p: { alive: false } }; check(!served([fallen]), 'he has not had it yet'); fallen.told = true; check(served([fallen]) && served([]), 'now he has');
  check(!served([fallen, { p: { alive: true } }]), 'somebody still plays'); }
// at a chest and over a wound he kneels: that is how high he is for a bullet
{ const [m, a] = duel(false); a.low = 0; check(m.stoop(a) === 0, 'he stands'); a.heal = 1; check(m.stoop(a) === 1, 'he kneels to see to a wound');
  a.dir = 1; check(m.stoop(a) === 0, 'on the move he does not'); a.dir = 0; a.heal = 0; a.low = 2; a.open = { t: 1 }; check(m.stoop(a) === 1, 'he rises to his knee at a chest'); }
// an infected one that hugs him is hit wherever the barrel points
{ const [m, a] = duel(false); m.players.forEach((p) => { if (p !== a) p.place = 'metro'; });
  const z = m.born('city', 'hound', a.x - 0.2, 'gate'); z.rise = 0; z.hp = z.max = 1000; a.face = 1; a.aim = 1; a.fire = true; a.shot = 0; m.shoot(a);
  check(z.hp < 1000, 'a hound at his very feet is hit'); }
// the map
const places = Object.keys(d.places);
check(places.length === 12 && places.length === d.players, 'a place for each of the twelve');
for (const [id, p] of Object.entries(d.places)) {
  check(p.exits.length >= 2 && p.exits.length <= 3, id + ' has two or three exits');
  for (const e of p.exits) check(d.places[e[0]].exits.some((q) => q[0] === id && q[2] === e[2]), `${id}-${e[0]} leads both ways through the same thing`);
  check(p.cover.length >= 4 && p.loot.length >= 5, id + ' has cover and loot');
  for (const k of ['cover', 'loot', 'holes', 'doors', 'nests', 'hide', 'roofs']) check(p[k].map((x) => [x].flat()[0]).every((x) => x > 1 && x < d.wide - 1), `${id}: ${k} lies on the lane`);
  const c = [0, ...p.cover, ...p.hide, ...p.floors.filter((f) => f.y > 0).map((f) => f.x), d.wide].sort((a, b) => a - b); check(c.every((x, i) => !i || x - c[i - 1] <= 15), id + ' has no long bare stretch');
  for (const k of Object.keys(p.table)) check(d.guns[k.replace('+', '')] || ['medkit', 'armor', 'ammo', 'grenade'].includes(k), `${id}: ${k} exists`);
}
check(d.zone.times.length === places.length - 1 && d.zone.times.every((t, i) => (!i || t > d.zone.times[i - 1]) && t < d.zone.final), 'the infection has a time for every place but the last');
for (let s = 1; s <= 200; s++) {
  const o = new Match(d, s).order;
  check([...o].sort().join() === [...places].sort().join(), 'an order names every place once');
  for (let k = 0; k < o.length; k++) {
    const rest = o.slice(k), seen = [rest[0]]; for (const a of seen) for (const e of d.places[a].exits) if (rest.includes(e[0]) && !seen.includes(e[0])) seen.push(e[0]);
    check(seen.length === rest.length, `whoever is left can always reach the others (order ${s}, ${k})`);
  }
}
// the start
for (let s = 1; s <= 20; s++) {
  const m = new Match(d, s); m.fill(); m.begin();
  const all = [...m.players.values()];
  check(all.length === 12 && all.every((p) => p.guns[0].id === 'pistol' && !p.guns[1]), 'twelve with the same pistol');
  check(new Set(all.map((p) => p.place)).size === 12, 'everybody starts alone in a place of his own');
  check(all.every((p) => [...d.places[p.place].cover, ...d.places[p.place].exits.map((e) => e[1]), ...d.places[p.place].hide].every((o) => Math.abs(o - p.x) > 1.8)), 'nobody begins inside a crate or a gate');
  run(m, 35); check(all.filter((p) => p.alive).every((p) => m.in(p.place).length === 1), 'and has time to look round');
}
// whole matches
const lens = [];
for (let s = 1; s <= 14; s++) {
  const m = new Match(d, s, s % 2 === 0); m.fill(); m.begin();
  let most = 0, room = 0;
  while (!m.over && m.t < 1000) { m.step(d.step); most = Math.max(most, m.foes.length); if (Math.round(m.t * 20) % 100 === 0) for (const id of places) room = Math.max(room, m.foes.filter((z) => z.place === id).length); }
  lens.push(m.t);
  check(m.over && m.t < 900, `match ${s} ends`);
  check(most <= d.director.all + 1 && room <= d.director.place + 8 + 3, `match ${s} keeps the limits of the infected: ${most}, ${room}`);
  check(m.alive().length <= 1 && new Set(m.table().map((r) => r[3])).size === 12, `match ${s} has twelve different places`);
}
check(lens.reduce((a, b) => a + b) / lens.length > 600, 'a match lasts more than ten minutes');
// height: what a cover is good for
{ let [m, a, b] = duel(false); m.places.city.cover = [{ x: 19, hp: 1e6 }]; b.low = 1; m.shoot(a); check(b.hp === 100, 'a cover saves whoever crouches behind it');
  b.low = 0; m.shoot(a); check(b.hp < 100, 'and not whoever stands'); }
{ let [m, a, b] = duel(false); m.places.city.cover = [{ x: 15.8, hp: 1e6 }]; a.low = 1; m.shoot(a); check(b.hp === 100, 'nobody shoots through his own cover'); a.low = 0; m.shoot(a); check(b.hp < 100, 'he has to rise'); }
{ let [m, a, b] = duel(false); m.places.city.cover = [{ x: 18, hp: 5 }]; b.low = 1; m.shoot(a); m.shoot(a); check(b.hp < 100, 'a cover does not last for ever'); }
{ let [m, a, b] = duel(false, 8); b.low = 2; const hp = b.hp; m.shoot(a); check(b.hp === hp, 'whoever lies far off is not seen'); check(!m.view(a).p.length, 'nor told'); b.loud = 1; check(m.view(a).p.length === 1, 'until he fires'); }
// the fog of war
{ let [m, a, b] = duel(false, 8); m.places.city.cover = [{ x: 22, hp: 1e6 }]; check(m.view(a).p.length === 1 && m.view(b).p.length === 1, 'both stand: both see');
  b.low = 1; check(!m.view(a).p.length, 'down behind a cover: not seen'); check(!m.view(b).p.length, 'and sees nobody past it'); check(!m.sees(a, b), 'nor does the game aim at him');
  b.loud = 1; check(m.view(a).p.length === 1, 'a shot gives him away'); b.loud = 0;
  m.places.city.cover[0].hp = 0; check(m.view(a).p.length === 1, 'a broken cover hides nobody'); m.places.city.cover[0].hp = 1; b.x = 26; check(m.view(a).p.length === 0 || d.body.seen[1] > 11, 'far');
  b.x = 24.5; a.x = 18; check(m.view(a).p.length === 1, 'too far from the cover is not behind it'); b.x = 23; a.x = 24; check(m.view(a).p.length === 1, 'from the other side he is seen');
  a.x = 21.8; b.x = 22.9; check(m.view(a).p.length === 1, 'and over the cover from close by'); }
// own aim
{ let [m, a, b] = duel(true); a.slope = 0; m.shoot(a); check(b.hp < 100, 'straight ahead hits whoever stands'); const h = b.hp; b.low = 2; m.shoot(a); check(b.hp === h, 'and flies over whoever lies'); a.slope = -0.24; m.shoot(a); check(b.hp < h, 'unless one aims low'); }
{ let [m, a, b] = duel(true); a.slope = 0.06; m.shoot(a); check(100 - b.hp > d.guns.pistol.dmg * 1.4, 'the head hurts more'); a.slope = 0.4; const h = b.hp; m.shoot(a); check(b.hp === h, 'too high is a miss'); }
{ let [m, a] = duel(true); m.wish(a, { i: [-1, 0, 0, 1, 99] }); run(m, 0.2); check(a.face === 1 && a.x < 15 && a.slope === d.aim.slope, 'he can step back and aim ahead, within limits'); }
{ let [m, a] = duel(false); m.wish(a, { i: [1, 0, 0, -1, 1] }); check(a.slope === 0 && a.aim === 0, 'no own aim where the game aims'); }
// moving, exits, the zone
for (const low of [0, 1, 2]) { const [m, a] = duel(false, 25); const from = clear('city', 5); a.x = from; m.wish(a, { i: [1, 0, low] }); run(m, 1); check(Math.abs(a.x - from - d.speed * d.body.speed[low]) < 0.1, `speed of stance ${low}`); }
{ const [m, a] = duel(false, 12); a.x = 36; a.hp = 40; a.guns[1] = { id: 'rifle', q: 2, mag: 7, ammo: 50 }; m.wish(a, { a: 'go' }); check(a.go && a.go.to === 'fair', 'the bridge'); run(m, 1.1);
  check(a.place === 'fair' && Math.abs(a.x - 36) < 1 && a.hp === 40 && a.guns[1].mag === 7, 'the same man on the other side'); m.wish(a, { a: 'go' }); check(!a.go, 'no hopping to and fro'); run(m, 6); m.places.city.zone = 3; m.wish(a, { a: 'go' }); check(!a.go, 'nobody walks into a lost place'); }
{ const [m, a, b] = duel(false, 25); const id = m.order[0]; a.place = b.place = id; m.t = d.zone.times[0] + 1; run(m, 5); check(a.hp === 100, 'a moment to leave'); run(m, 6); check(a.hp < 100, 'then the infection bites'); }
// chests: nothing lies about until one of them is opened
{ const m = new Match(d, 3); m.fill(); m.begin(); check(m.items.every((i) => d.chests[i.kind]), 'a match begins with closed chests only');
  check(m.items.length === 60, 'five in every place'); }
for (const k of Object.keys(d.chests)) { const [m, a] = duel(false, 25); m.stow('city', a.x, k); m.wish(a, { a: 'take' });
  run(m, d.open * 0.5); check(m.items.length === 1 && m.view(a).me[19] > 0.3, k + ' takes a moment to open'); a.dir = 1; m.step(d.step); a.dir = 0; run(m, d.open + 0.2); check(m.items.length === 1, 'whoever walks away has not opened it');
  m.wish(a, { a: 'take' }); run(m, d.open + 0.2);
  check(m.items.filter((i) => d.guns[i.kind]).length === 1 && m.items.length + a.med - d.start.meds + a.nade + (a.armor > 0) >= 1 + d.chests[k].small.length - 1, k + ' holds one gun and small things');
  check(m.items.every((i) => i.q >= (d.guns[i.kind] ? d.chests[k].least : 0)) && a.ev.some((e) => e[0] === 'open'), k + ' is as rare as it looks');
  run(m, d.lie + 2); check(!m.items.length, 'what nobody takes does not litter the ground'); }
for (const [id, p] of Object.entries(d.places)) check(p.loot.filter((x) => !x.length).every((x) => [...p.cover, ...p.hide, ...p.nests, ...p.doors, ...p.exits.map((e) => e[1])].every((o) => Math.abs(o - x) >= 1.5)), id + ': no chest is hidden behind something');
// the infected never come out of thin air
{ const kinds = new Set(); let bad = 0;
  for (let s = 1; s <= 4; s++) { const m = new Match(d, s); m.fill(); m.begin(); const old = m.born.bind(m);
    m.born = (place, kind, x, how, y) => { const p = d.places[place]; kinds.add(how);
      const at = { hole: p.holes, door: p.doors, roof: p.roofs, nest: p.nests, gate: p.exits.map((e) => e[1]) }[how] || []; if (!at.includes(x) && !(how === 'door' && y < 0)) bad++;
      const z = old(place, kind, x, how, y); if (!(z.rise > 0.5)) bad++; return z; };
    run(m, 240); }
  check(bad === 0 && kinds.size === 5, 'everybody comes through a hole, a door, a nest, a passage or from a roof: ' + [...kinds]); }
// loot
{ const [m, a] = duel(false, 25); for (const g of ['rifle', 'shotgun', 'minigun']) m.take(a, m.drop('city', a.x, g, 1)); check(a.guns.map((g) => g.id).join() === 'pistol,rifle,minigun', 'two pockets, the third gun is changed for the one in the hands'); check(m.items.some((i) => i.kind === 'shotgun'), 'which lies on the ground');
  a.med = d.most.med; check(!m.take(a, m.drop('city', a.x, 'medkit')), 'no more than three medkits'); }
{ const [m, a, b] = duel(false); b.guns[1] = { id: 'rifle', q: 3, mag: 1, ammo: 9 }; b.hp = 1; m.shoot(a); check(!b.alive && a.kills === 1 && m.items.some((i) => i.kind === 'rifle' && i.q === 3) && m.over, 'whoever falls leaves his guns, the last one wins'); check(m.pay(a).coins > m.pay(b).coins && m.pay(a).gems > 0, 'and is paid best'); }
// the heights
const flat = (hand = false, gap = 5) => { const [m, a, b] = duel(hand, gap), h = m.places.city; h.p = { ...h.p }; h.floors = [{ k: 'roof', x: 20, y: 3.3, w: 7, l: 16.5, r: 23.5, way: 17.3, by: 'ladder' }, { k: 'cellar', x: 20, y: -3.5, w: 18, l: 11, r: 29, way: 13, by: 'hatch' }, { k: 'car', x: 30, y: 1.55, w: 3, l: 28.5, r: 31.5 }];
  m.d = { ...d, places: { ...d.places, city: { ...d.places.city, bars: [[40, 'low'], [50, 'high']] } } }; return [m, a, b, h]; };
const go = (m, p, i, s) => { m.wish(p, { i }); run(m, s); };
{ const [m, a, b] = flat(); b.place = 'metro'; a.x = 17.3; m.wish(a, { a: 'climb' }); check(a.climb, 'a ladder is climbed'); a.fire = true; const mag = a.guns[0].mag; run(m, 0.5); check(a.y > 1 && a.y < 3 && a.guns[0].mag === mag, 'it takes a moment, both hands are busy');
  a.fire = false; run(m, 1); check(a.y === 3.3 && !a.climb, 'he is up'); check(m.view(a).me[20] === 3.3, 'and is told so'); go(m, a, [1, 0, 0], 1); check(a.y === 3.3, 'he walks along it'); go(m, a, [1, 0, 0], 1.6); check(a.y === 0 && a.x > 23.5, 'and steps off its end');
  go(m, a, [0, 0, 0], 0.1); a.x = 13; m.wish(a, { a: 'climb' }); run(m, 1.5); check(a.y === -3.5, 'down the hatch'); go(m, a, [1, 0, 0], 8); check(a.y === -3.5 && a.x < 29, 'the walls of the cellar hold him'); }
{ const [m, a, b] = flat(); a.y = a.on = 3.3; a.x = 18; b.x = 20; check(m.view(a).p.length === 1, 'from the roof he sees the street'); m.shoot(a); check(b.hp === 100, 'but not through the roof he stands on');
  a.x = 23; b.x = 27; m.shoot(a); check(b.hp < 100, 'from its edge he shoots down'); const h = a.hp; b.face = -1; m.shoot(b); check(a.hp < h, 'and can be shot at'); a.y = a.on = -3.5; check(!m.view(b).p.length && !m.view(a).p.length, 'nobody sees into a cellar'); m.shoot(b); check(a.hp <= h, ''); }
{ const [m, a, b] = flat(true); a.y = a.on = 3.3; a.x = 23; b.x = 27; a.slope = 0; m.shoot(a); check(b.hp === 100, 'his own aim goes level over the street'); a.slope = -0.9; m.shoot(a); check(b.hp < 100, 'unless he points down'); }
{ const [m, a, b] = flat(); b.place = 'metro'; a.x = 38; go(m, a, [1, 0, 0], 2); check(Math.abs(a.x - 39.4) < 0.01, 'a barricade stops whoever walks'); m.wish(a, { a: 'jump' }); run(m, 1); check(a.x > 40.6 && a.y === 0, 'whoever jumps is over it');
  a.x = 46; go(m, a, [1, 0, 0], 1.5); check(Math.abs(a.x - 47.9) < 0.01, 'a pipe at head height stops him too'); m.wish(a, { a: 'jump' }); run(m, 1.4); check(a.x < 48, 'it is not jumped over'); m.wish(a, { a: 'dash' }); run(m, 1); check(a.x > 52, 'he slides under it');
  a.x = 48.5; a.low = 0; go(m, a, [0, 0, 0], 0.1); check(a.low === 2, 'nobody stands up under it'); m.wish(a, { a: 'jump' }); check(!a.vy, 'nor jumps there');
  a.x = 27.5; go(m, a, [1, 0, 0], 0.1); m.wish(a, { a: 'jump' }); run(m, 0.75); a.dir = 0; run(m, 0.5); check(a.y === 1.55, 'onto a car: ' + a.y); m.wish(a, { a: 'jump' }); check(!!a.vy === (a.jump_cd > 1), 'one jump at a time'); }
{ const [m, a, b] = flat(); b.place = 'metro'; a.x = 60; const bite = (kind, f) => { const z = m.born('city', kind, 60.5, 'gate'); z.rise = 0; z.wind = 0.01; z.to = a.id; const h = a.hp; a.safe = 0; f(); m.foe(z, 0.05); m.foes = []; return h - a.hp; };
  const still = () => { a.y = 0; a.vy = 0; a.dash = 0; }; check(bite('hound', still) > 0 && bite('walker', still) > 0, 'both reach whoever stands');
  const up = () => { still(); a.y = 0.6; a.vy = 3; }; check(bite('hound', up) === 0 && bite('walker', up) > 0, 'a jump saves from a bite at the feet only'); const slide = () => { still(); a.dash = 0.3; }; check(bite('walker', slide) === 0 && bite('hound', slide) > 0, 'a slide from a swing only'); }
{ const [m, a, b, h] = flat(); b.place = 'metro'; a.hp = 1e6; a.x = 20; a.y = a.on = 3.3; const z = m.born('city', 'walker', 25, 'gate'), q = m.born('city', 'hound', 26, 'gate'); z.wake = q.wake = 99; let top = 0; for (let i = 0; i < 400; i++) { m.step(0.05); z.wake = q.wake = 9; top = Math.max(top, q.y); }
  check(z.y === 3.3 && Math.abs(z.x - a.x) < 1.5, 'the infected follow up a ladder'); check(top === 0, 'hounds do not'); a.y = a.on = -3.5; a.deep = 5; z.y = 0; z.to = 0; const at = z.x; run(m, 3); check(z.y >= 0, 'in a cellar he is lost to them'); a.deep = 0; m.d = { ...m.d }; let born = 0; m.born = (p, k, x, how, y) => { born = y; return { wake: 0 }; };
  a.deep = d.director.deep + 1; h.lair = true; Match.prototype.direct.call(m, h); check(born === -3.5, 'but it is no home'); }
{ const [m, a, b] = flat(); a.y = a.on = 3.3; a.x = 21; const i = m.drop('city', 20.5, 'rifle', 0, 1, -1, 3.3); check(i.y === 3.3, 'what is dropped on a roof lies there'); b.x = 20.5; m.wish(b, { a: 'take' }); check(!b.guns[1], 'and is out of reach from below'); m.wish(a, { a: 'take' }); check(a.guns[1].id === 'rifle', 'up there it is taken');
  a.nade = 1; a.x = 22; a.face = 1; b.x = 27.5; m.wish(a, { a: 'nade' }); check(m.nades[0].y === 0, 'a grenade falls off the edge'); run(m, 1); check(b.hp < 100 && a.hp === 100, 'and goes off below'); }
for (const [id, p] of Object.entries(d.places)) {
  check(p.floors.filter((f) => f.y > 3 && f.by).length === 2 && p.floors.filter((f) => f.y < 0 && f.by === 'hatch').length === 1 && p.bars.length === 2, id + ' has two decks, a cellar and two things in the way');
  check(p.floors.every((f) => !f.by || Math.abs(f.way - f.x) < f.w / 2), id + ': every way leads to its floor');
  for (const f of p.floors) if (!f.by && f.y > 1.9) check(p.floors.some((o) => o.y > 1 && o.y < f.y && f.y - o.y < 1.8 && Math.abs(o.x - f.x) < (o.w + f.w) / 2 + 2.2), `${id}: ${f.k} can be jumped onto from beside it`);
  check(p.bars.every(([x, k]) => [...p.exits.map((e) => e[1]), ...p.floors.filter((f) => f.by).map((f) => f.way)].every((o) => Math.abs(o - x) > d.bar.wide[k] + 0.5)), id + ': no way out or ladder inside a barrier');
}
{ let climbs = 0, jumps = 0, slides = 0, deep = 0; for (let s = 1; s <= 3; s++) { const m = new Match(d, s); m.fill(); m.begin(); const old = m.wish.bind(m); m.wish = (p, w) => { const c = p.climb, v = p.vy, k = p.dash; old(p, w); if (p.climb && !c) climbs++; if (p.vy && !v) jumps++; if (p.dash > 0 && !k) slides++; }; for (let i = 0; i < 4000; i++) { m.step(d.step); for (const p of m.alive()) { if (p.y < -1) deep++; if (!Number.isFinite(p.y + p.x) || p.y < -3.6 || p.y > 7) check(false, 'a player is somewhere impossible'); } } }
  check(climbs > 10 && jumps > 10 && slides > 5, `the others use the heights: ${climbs} climbs, ${jumps} jumps, ${slides} slides, ${deep} steps below`); }
// a slide under a pipe always comes out on the other side, and he stands up by himself
{ for (const [from, why] of [[46.2, 'begun early'], [47.9, 'begun at the pipe'], [49.8, 'caught under it']]) { const [m, a, b] = flat(); b.place = 'metro'; a.x = from; go(m, a, [1, 0, 0], 0.05);
    if (from < 48) m.wish(a, { a: 'dash' }); m.wish(a, { i: [0, 0, 0] }); run(m, 1.2); check(a.x > 52 && a.low === 0 && a.dash <= 0, `${why}: through and on his feet (${a.x.toFixed(1)}, ${a.low})`); }
  const [m, a, b] = flat(); b.place = 'metro'; a.x = 47; go(m, a, [1, 0, 2], 3); check(a.low === 2 && a.x > 47.5 && a.x < 51, 'whoever lay down himself crawls as he likes'); a.x = 50; go(m, a, [0, 0, 2], 1); check(a.x === 50 && a.low === 2, 'and may stay there'); }

// the pace of a match: fights are heard, everybody hears of an event before it comes, once a match a legendary chest
{ const [m, a, b] = duel(false); a.ev = []; b.hp = 1e6; for (let i = 0; i < 40; i++) { a.shot = 0; a.load = 0; a.guns[0].mag = 9; m.shoot(a); m.t += 0.25; }
  const heard = a.ev.filter((e) => e[0] === 'noise').length; check(heard === 2, 'ten seconds of shooting are two words on the map: ' + heard); b.place = 'metro'; m.t += 60; a.ev = []; a.guns[0].mag = 9; m.shoot(a); check(!a.ev.some((e) => e[0] === 'noise'), 'one alone shoots at nothing'); }
for (let s = 1; s <= 4; s++) { const m = new Match(d, s), w = m.join({ name: 'w', hero: 'vesper' }); m.fill(); m.begin(); const hot = [], drops = [], legend = new Set(); let fell = 0;
  while (!m.over && m.t < d.events.hot.at[1] + 30) { w.hp = 1e6; w.alive = true; w.ev = []; const was = m.crate; m.step(d.step);
    for (const e of w.ev) if (e[0] === 'event') { if (e[1] === 'hot') hot.push([m.t, e[2]]); if (e[1] === 'drop') drops.push(m.crate.t); }
    if (was && !m.crate) fell++; for (const i of m.items) if (i.kind === 'legend') legend.add(i); }
  if (m.over) continue;
  check(hot.length === 1 && legend.size === 1 && hot[0][0] >= d.events.hot.at[0] - 0.1, 'one legendary chest a match, told to all: ' + hot.length + ' ' + legend.size);
  check(drops.every((t) => t >= d.events.drop.fall[0] - 0.1), 'a crate is announced long before it lands: ' + drops); }
{ const [m, a, b] = duel(false, 25); const c = m.stow('city', a.x, 'legend', 0); m.items.filter((i) => i.kind === 'legend').forEach((i) => m.take(a, i)); check(a.guns.concat(m.items.map((i) => ({ id: i.kind, q: i.q }))).some((g) => g && d.guns[g.id] && g.q === 3), 'a legendary gun lies in it'); }

// the match is about people: the infected keep to a few lairs until the infection spreads
for (let s = 1; s <= 6; s++) { const m = new Match(d, s); const w = m.join({ name: 'w', hero: 'vesper' }); m.fill(); m.begin(); m.next = 1e9;
  check(m.lairs.length === d.director.lair.places && w.ev.some((e) => e[0] === 'lairs'), 'a few lairs, and everybody is told');
  let stray = 0; while (m.t < 90) { m.step(0.05); stray += m.foes.filter((z) => !m.lairs.includes(z.place)).length; } check(stray === 0, 'nobody infected outside the lairs: ' + stray); }
{ const m = new Match(d, 3); const w = m.join({ name: 'w', hero: 'vesper' }); const id = m.lairs[0], h = m.places[id]; Object.assign(w, { place: id, x: 5 }); w.ev = []; h.nests = [];
  let met = 0; for (let i = 0; i < 400; i++) { m.direct(h); for (const c of m.coming) if (c.place === id) m.born(id, c.kind, c.x, c.how); m.coming = []; met += m.foes.length; m.foes = []; }
  check(met === d.director.lair.n && !h.lair && w.ev.some((e) => e[0] === 'clear' && e[1] === id), 'a lair can be cleared for good: ' + met); }

// nothing lies over anything else in the street: what is there is to be read at a glance
{ const W = { stone: 1.41, bin: 1.89, tyres: 1.29, bags: 2.9, crate: 1.49, block: 2.18, cart: 1.63, vend: 1.34, cargo: 1.57, bed: 1.06, ticket: 1.13, pipe: 2.13 };
  const of = { cemetery: 'stone', city: 'bin', gas: 'tyres', base: 'bags', lab: 'crate', factory: 'block', fair: 'cart', mall: 'vend', port: 'cargo', hospital: 'bed', metro: 'ticket', sewer: 'pipe' };
  for (const [id, p] of Object.entries(d.places)) {
    const all = [...p.cover.map((x) => ['cover', x, W[of[id]]]), ...p.hide.map((x) => ['bush', x, 3.3]), ...p.exits.map((e) => ['exit', e[1], 4.3]), ...p.nests.map((x) => ['nest', x, 3.1]), ...(p.radio ? [['radio', p.radio, 1.6]] : []),
      ...p.bars.map(([x, k]) => [k, x, k === 'low' ? 1.95 : 4.2]), ...p.loot.filter((x) => !x.length).map((x) => ['chest', x, 1.35]), ...p.doors.map((x) => ['door', x, 2]), ...p.holes.map((x) => ['hole', x, 1.7]),
      ...p.floors.filter((f) => f.y < 0).map((f) => ['hatch', f.way, 1.9]), ...p.floors.filter((f) => f.by && f.y > 0).map((f) => ['way up', f.way, 0.8]), ...p.floors.filter((f) => !f.by).map((f) => [f.k, f.x, { car: 5.1, span: 7.9, van: 6.2, boxes: 6.3 }[f.k]])];
    const bad = []; all.forEach((a, i) => all.slice(0, i).forEach((b) => { if (Math.abs(a[1] - b[1]) < (a[2] + b[2]) / 2 - 0.02) bad.push(a[0] + '/' + b[0]); })); check(!bad.length, `${id}: one thing over another: ${bad}`); } }

// an empty gun is no gun: it is changed first, nobody finds it, and rounds are not made out of nothing
{ const [m, a, b] = flat(); b.place = 'metro'; const gun = (id, mag, ammo) => ({ id, q: 0, mag, ammo }); a.x = 30; m.items = [];
  a.guns = [gun('pistol', 12, 0), gun('rifle', 0, 0), gun('plasma', 5, 9)]; a.slot = 2; const t = m.drop('city', 30, 'tesla', 0, 0); check(m.better(a, t), 'with an empty gun any gun is welcome'); m.take(a, t);
  check(a.guns[1].id === 'tesla' && a.guns[2].id === 'plasma', 'the empty one is given for it, not the one in the hands'); check(!m.items.some((i) => i.kind === 'rifle'), 'an empty gun is not left lying');
  m.take(a, m.drop('city', 30, 'shotgun', 0, 0)); const left = m.items.find((i) => i.kind === 'tesla'); check(left && left.mag === d.guns.tesla.mag, 'a loaded one lies there with its rounds');
  a.guns = [gun('pistol', 12, 0), gun('rifle', 4, 10), null]; a.slot = 1; const r = m.drop('city', 30, 'rifle', 0, 1, 20); r.mag = 7; m.take(a, r); check(a.guns[1].ammo === 37 && a.guns[1].mag === 4 && a.guns[1].q === 1 && !a.guns[2], 'the same gun gives its rounds and its quality'); }
{ const [m, a, b] = flat(); m.items = []; m.fall(b, a, 'rifle'); check(m.items.some((i) => i.kind === 'ammo'), 'whoever falls leaves rounds'); }
{ let far = 0; for (let s = 1; s <= 5; s++) { const m = new Match(d, s); m.fill(); m.begin(); while (m.t < 240) m.step(d.step); far += new Set(m.alive().map((p) => p.place)).size; }
  check(far / 5 > 3, 'after four minutes they are still all over the city: ' + far / 5); }

console.log(`${n} checks, ${bad} failed`); process.exit(bad ? 1 : 0);
