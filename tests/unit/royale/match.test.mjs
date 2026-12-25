// The rules of DEAD ROYALE without a network: node tests/unit/royale/match.test.mjs
import fs from 'fs'; import { Match, served } from '../../../server/royale.js';
const d = JSON.parse(fs.readFileSync(new URL('../../../assets/data/royale.json', import.meta.url)));
let bad = 0, n = 0;
const check = (ok, what) => { n++; if (!ok) { bad++; console.log('FAIL', what); } };
const run = (m, s) => { for (let i = 0; i < s / d.step; i++) m.step(d.step); };
/** Two people face to face in an empty city, nothing else about. */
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
  check(p.cover.length >= 7 && p.loot.length >= 5, id + ' has cover and loot');
  for (const k of ['cover', 'loot', 'holes', 'doors', 'nests', 'hide', 'roofs']) check(p[k].every((x) => x > 1 && x < d.wide - 1), `${id}: ${k} lies on the lane`);
  const c = [0, ...p.cover, d.wide]; check(c.every((x, i) => !i || x - c[i - 1] <= 13), id + ' has no long bare stretch');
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
  run(m, 40); check(all.filter((p) => p.alive).every((p) => m.in(p.place).length === 1), 'and has time to look round');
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
for (const low of [0, 1, 2]) { const [m, a] = duel(false, 25); m.wish(a, { i: [1, 0, low] }); run(m, 1); check(Math.abs(a.x - 15 - d.speed * d.body.speed[low]) < 0.1, `speed of stance ${low}`); }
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
for (const [id, p] of Object.entries(d.places)) check(p.loot.every((x) => [...p.cover, ...p.hide, ...p.nests, ...p.doors, ...p.exits.map((e) => e[1])].every((o) => Math.abs(o - x) >= 1.5)), id + ': no chest is hidden behind something');
// the infected never come out of thin air
{ const kinds = new Set(); let bad = 0;
  for (let s = 1; s <= 4; s++) { const m = new Match(d, s); m.fill(); m.begin(); const old = m.born.bind(m);
    m.born = (place, kind, x, how) => { const p = d.places[place]; kinds.add(how);
      const at = { hole: p.holes, door: p.doors, roof: p.roofs, nest: p.nests, gate: p.exits.map((e) => e[1]) }[how] || []; if (!at.includes(x)) bad++;
      const z = old(place, kind, x, how); if (!(z.rise > 0.5)) bad++; return z; };
    run(m, 240); }
  check(bad === 0 && kinds.size === 5, 'everybody comes through a hole, a door, a nest, a passage or from a roof: ' + [...kinds]); }
// loot
{ const [m, a] = duel(false, 25); for (const g of ['rifle', 'shotgun', 'minigun']) m.take(a, m.drop('city', a.x, g, 1)); check(a.guns.map((g) => g.id).join() === 'pistol,rifle,minigun', 'two pockets, the third gun is changed for the one in the hands'); check(m.items.some((i) => i.kind === 'shotgun'), 'which lies on the ground');
  a.med = d.most.med; check(!m.take(a, m.drop('city', a.x, 'medkit')), 'no more than three medkits'); }
{ const [m, a, b] = duel(false); b.guns[1] = { id: 'rifle', q: 3, mag: 1, ammo: 9 }; b.hp = 1; m.shoot(a); check(!b.alive && a.kills === 1 && m.items.some((i) => i.kind === 'rifle' && i.q === 3) && m.over, 'whoever falls leaves his guns, the last one wins'); check(m.pay(a).coins > m.pay(b).coins && m.pay(a).gems > 0, 'and is paid best'); }
console.log(`${n} checks, ${bad} failed`); process.exit(bad ? 1 : 0);
