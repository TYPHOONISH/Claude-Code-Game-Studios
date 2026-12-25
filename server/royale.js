// One match of DEAD ROYALE: twelve, twelve places, the infected, the loot and the infection. It alone decides who is where, who
// is hit and who wins; the phones only say what they want and draw. No network and no clock of its own in here: whoever
// holds it calls step(dt), so a test can play a whole match in a second. Numbers: assets/data/royale.json.

/** A small generator with a seed: the same match can be played again. */
export function dice(seed) {
	let s = seed >>> 0;
	return () => {
		s = (s + 0x6d2b79f5) >>> 0;
		let t = Math.imul(s ^ (s >>> 15), 1 | s);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const r2 = (v) => Math.round(v * 100) / 100;

/** May the room be closed: is everybody on the line out of the match, and has he had his result? l: {p, told}. */
export const served = (lines) => lines.every((l) => !l.p.alive && l.told);

export class Match {
	constructor(data, seed = 1, hand = false) {
		this.hand = hand;                              // everybody aims with his own thumb
		this.d = data;
		this.rnd = dice(seed);
		this.t = 0;
		this.over = false;
		this.ids = 0;
		this.players = new Map();
		this.foes = [];
		this.coming = [];                              // who comes out next, one after another
		this.items = [];
		this.nades = [];
		this.places = {};
		this.order = this.plan();
		this.end = this.order[this.order.length - 1];  // where the last ones meet
		this.edge = [0, data.wide];                   // what is left of the last place
		this.next = data.events.first;                // when something happens
		this.boss = false;
		this.truck = null;
		this.crate = null;
		this.ranks = [];
		for (const [id, p] of Object.entries(data.places)) {
			this.places[id] = { id, p, zone: 0, calm: this.between(data.director.calm), rev: 1, nests: p.nests.map((x) => ({ x, hp: data.director.nest.hp, t: 0 })), radio: p.radio > 0, cover: p.cover.map((x) => ({ x, hp: data.cover.hp })) };
			for (const x of p.loot) this.stow(id, x, this.weighed(Object.fromEntries(Object.entries(data.chests).map(([k, c]) => [k, c.share]))));
		}
	}

	/** The order in which the infection takes the places: any, but those that are left always hang together. */
	plan() {
		const left = Object.keys(this.d.places), out = [];
		const whole = (some) => {
			const seen = [some[0]];
			for (const a of seen) for (const e of this.d.places[a].exits) if (some.includes(e[0]) && !seen.includes(e[0])) seen.push(e[0]);
			return seen.length === some.length;
		};
		while (left.length > 1) {
			const can = left.filter((id) => whole(left.filter((o) => o !== id)));
			const id = can[Math.floor(this.rnd() * can.length)];
			left.splice(left.indexOf(id), 1);
			out.push(id);
		}
		return [...out, left[0]];
	}

	pick(list) { return list[Math.floor(this.rnd() * list.length)]; }
	between([a, b]) { return a + (b - a) * this.rnd(); }
	weighed(table) {
		let n = this.rnd() * Object.values(table).reduce((a, b) => a + b, 0);
		for (const [k, v] of Object.entries(table)) if ((n -= v) < 0) return k;
		return Object.keys(table)[0];
	}

	// ------------------------------------------------------------ the loot
	/** Puts something down. `least`: the lowest rarity; `ammo`: what is left in a gun somebody has put down. */
	drop(place, x, what, least = 0, q = -1, ammo = -1) {
		let kind = what;
		if (kind === "pistol+") { kind = "pistol"; least = Math.max(least, 1); }
		if (q < 0) q = this.d.guns[kind] ? Math.max(least, this.d.rare.findIndex((r) => r.id === this.weighed(Object.fromEntries(this.d.rare.map((r) => [r.id, r.share]))))) : 0;
		return this.lay({ place, x, kind, q, ammo, left: this.d.lie });
	}

	lay(item) {
		item.id = ++this.ids;
		item.x = r2(clamp(item.x, 1, this.d.wide - 1));
		this.items.push(item);
		this.places[item.place].rev++;
		return item;
	}

	/** Guns do not lie about: they are in chests. kind: a line of `chests`. */
	stow(place, x, kind) { return this.lay({ place, x, kind, q: this.d.chests[kind].least, ammo: -1, left: 1e9 }); }

	/** Whoever stands at a chest opens it: a gun and small things jump out. What nobody takes is gone after a while. */
	unseal(item) {
		const c = this.d.chests[item.kind], guns = c.guns || Object.keys(this.places[item.place].p.table).filter((k) => this.d.guns[k.replace("+", "")]);
		this.away(item);
		this.show(item.place, ["open", item.x, item.kind]);
		const table = this.places[item.place].p.table;
		const gun = c.guns ? this.pick(guns) : this.weighed(Object.fromEntries(guns.map((k) => [k, table[k]])));
		this.drop(item.place, item.x, gun, c.least);
		c.small.forEach((s, i) => this.drop(item.place, item.x + (i % 2 ? -1 : 1) * (1.1 + 0.4 * Math.floor(i / 2)), Array.isArray(s) ? this.pick(s) : s));
		return true;
	}

	away(item) {
		this.items = this.items.filter((i) => i !== item);
		this.places[item.place].rev++;
	}

	/** Takes what lies there; a gun that has no pocket is changed for the one in the hands. */
	take(p, item) {
		if (this.d.chests[item.kind]) return this.unseal(item);
		const m = this.d.most;
		if (item.kind === "medkit") { if (p.med >= m.med) return false; p.med++; }
		else if (item.kind === "grenade") { if (p.nade >= m.nade) return false; p.nade++; }
		else if (item.kind === "armor") { if (p.armor >= this.d.armor) return false; p.armor = this.d.armor; }
		else if (item.kind === "ammo") {
			const held = p.guns.filter((g) => g && this.d.guns[g.id].ammo);
			if (!held.length) return false;
			for (const g of held) g.ammo = Math.min(g.ammo + Math.ceil(this.d.guns[g.id].ammo / 2), this.d.guns[g.id].ammo * 2);
		} else {
			const gun = this.d.guns[item.kind];
			const fresh = { id: item.kind, q: item.q, mag: gun.mag, ammo: item.ammo >= 0 ? item.ammo : gun.ammo };
			let at = p.guns.findIndex((g, i) => i && !g);
			if (item.kind === "pistol") at = 0;
			else if (at < 0) at = p.slot || 1;
			const old = p.guns[at];
			if (old && !(old.id === "pistol" && old.q === 0)) this.drop(p.place, p.x, old.id, 0, old.q, old.ammo);
			p.guns[at] = fresh;
			p.slot = at;
			p.load = 0;
		}
		this.away(item);
		this.tell(p, ["took", item.kind, item.q]);
		return true;
	}

	/** Is the gun on the ground better than what he has? */
	better(p, item) {
		if (this.d.chests[item.kind]) return true;
		const g = this.d.guns[item.kind];
		if (!g) return item.kind === "medkit" ? p.med < this.d.most.med : item.kind === "grenade" ? p.nade < this.d.most.nade : item.kind === "armor" ? p.armor < this.d.armor * 0.6 : p.guns.some((w) => w && this.d.guns[w.id].ammo && w.ammo < this.d.guns[w.id].ammo);
		const worth = (id, q) => this.d.guns[id].dmg * this.d.guns[id].rate * this.d.rare[q].k * (this.d.guns[id].range < 6 ? 0.7 : 1);
		if (item.kind === "pistol") return p.guns[0].q < item.q;
		if (!p.guns[1] || !p.guns[2]) return !p.guns.some((w) => w && w.id === item.kind && w.q >= item.q);
		return p.slot > 0 && worth(item.kind, item.q) > worth(p.guns[p.slot].id, p.guns[p.slot].q) * 1.15;
	}

	// ------------------------------------------------------------ the players
	join(card, bot = false) {
		const p = {
			id: ++this.ids, name: card.name, hero: card.hero, skin: card.skin || "", bot, here: true, place: "", x: 0, face: 1, dir: 0, fire: false,
			hp: this.d.hp, armor: 0, guns: [{ id: "pistol", q: 0, mag: this.d.guns.pistol.mag, ammo: 0 }, null, null], slot: 0,
			med: this.d.start.meds, nade: 0, kills: 0, foes: 0, dealt: 0, alive: true, rank: 0, shot: 0, load: 0, dash: 0, dash_cd: 0, safe: 0,
			go: null, go_cd: 0, heal: 0, hid: false, low: 0, slope: 0, aim: 0, loud: 0, open: null, inside: 0, bite: 0, ev: [], seen: {}, known: null, frail: 0.15 + 3 * this.rnd() ** 3, mind: { t: this.rnd(), goal: null },
		};
		this.players.set(p.id, p);
		return p;
	}

	fill() {
		const names = [...this.d.bots.names];
		while (this.players.size < this.d.players) {
			const name = names.splice(Math.floor(this.rnd() * names.length), 1)[0];
			this.join({ name, hero: this.pick(this.d.bots.heroes) }, true);
		}
	}

	/** Everybody begins alone in a place of his own, with loot near by; only when there are fewer places than players do two share one. */
	begin() {
		const ids = Object.keys(this.places);
		const all = [...this.players.values()].sort(() => this.rnd() - 0.5);
		all.forEach((p, i) => {
			let best = null;
			for (let n = 0; n < 40; n++) {
				const place = ids[(i + (all.length > ids.length ? Math.floor(n / 12) : 0)) % ids.length];
				const x = 3 + this.rnd() * (this.d.wide - 6);
				const near = Math.min(99, ...all.slice(0, i).filter((o) => o.place === place).map((o) => Math.abs(o.x - x)));
				const foe = Math.min(99, ...this.foes.filter((z) => z.place === place).map((z) => Math.abs(z.x - x)));
				const loot = Math.min(99, ...this.items.filter((o) => o.place === place).map((o) => Math.abs(o.x - x)));
				const worth = Math.min(near, 2 * this.d.start.apart) + Math.min(foe, this.d.start.calm) - loot * 0.3;
				if (!best || worth > best.worth) best = { place, x, worth };
				if (near >= this.d.start.apart && foe >= this.d.start.calm && loot < 7) break;
			}
			p.place = best.place;
			p.x = this.clear(best.place, best.x);
			p.face = best.x < this.d.wide / 2 ? 1 : -1;
			p.safe = 3;
		});
	}

	/** The free ground nearest to x: nobody begins a match inside a crate, a gate or a bush. */
	clear(place, x) {
		const p = this.d.places[place], room = this.d.start.room;
		const all = [...p.cover, ...p.exits.map((e) => e[1]), ...p.hide, ...p.nests, ...(p.radio ? [p.radio] : [])];
		const free = (v) => v > 1 && v < this.d.wide - 1 && all.every((o) => Math.abs(o - v) >= room - 0.01);
		return free(x) ? x : all.flatMap((o) => [o - room, o + room]).filter(free).sort((a, b) => Math.abs(a - x) - Math.abs(b - x))[0] ?? x;
	}

	alive() { return [...this.players.values()].filter((p) => p.alive); }
	in(place) { return this.alive().filter((p) => p.place === place && !p.go); }
	tell(p, ev) { if (!p.bot) p.ev.push(ev); }
	/** What happens before the eyes of those who are there. */
	show(place, ev, x = null) { for (const p of this.players.values()) if (!p.bot && p.place === place && (x === null || Math.abs(p.x - x) < 16)) p.ev.push(ev); }
	/** What everybody hears of. */
	news(ev) { for (const p of this.players.values()) this.tell(p, ev); }

	/** A wish of a phone. Only the wish is believed, never a number about health, place or ammunition. */
	wish(p, m) {
		if (!p || !p.alive || this.over || !m) return;
		if (Array.isArray(m.i)) {
			p.dir = Math.sign(Number(m.i[0]) || 0);
			p.fire = !!m.i[1];
			p.low = clamp(Math.floor(Number(m.i[2]) || 0), 0, 2);
			p.aim = this.hand ? Math.sign(Number(m.i[3]) || 0) : 0;      // the side he aims at, whichever way he walks
			p.slope = this.hand ? clamp(Number(m.i[4]) || 0, -this.d.aim.slope, this.d.aim.slope) : 0;
		}
		if (p.go) return;
		switch (m.a) {
			case "dash":
				if (p.dash_cd <= 0) {
					p.dash = this.d.dash.time;
					p.dash_cd = this.d.dash.every;
					p.safe = Math.max(p.safe, this.d.dash.safe);
					p.hid = false;
					p.low = 0;
					p.heal = 0;
					if (p.dir) p.face = p.dir;
				}
				break;
			case "slot": if (p.guns[m.v]) { p.slot = m.v; p.load = 0; p.shot = Math.max(p.shot, 0.25); } break;
			case "load": this.reload(p); break;
			case "take": {
				const i = this.items.filter((o) => o.place === p.place && Math.abs(o.x - p.x) < 1.5).sort((a, b) => Math.abs(a.x - p.x) - Math.abs(b.x - p.x)).find((o) => this.d.guns[o.kind] || this.d.chests[o.kind]);
				if (i && this.d.chests[i.kind]) {
					if (!p.open || p.open.item !== i) p.open = { item: i, t: this.d.open };
					if (i.x !== p.x) p.face = Math.sign(i.x - p.x);
				} else if (i) this.take(p, i);
				break;
			}
			case "med": if (p.med > 0 && p.hp < this.d.hp && !p.heal) p.heal = this.d.medkit.time; break;
			case "nade":
				if (p.nade > 0) {
					p.nade--;
					p.hid = false;
					this.nades.push({ place: p.place, x: clamp(p.x + p.face * this.d.grenade.throw, 0, this.d.wide), t: this.d.grenade.fuse, by: p });
					this.show(p.place, ["throw", p.id, r2(p.x + p.face * this.d.grenade.throw)]);
				}
				break;
			case "hide": {
				if (p.hid) { p.hid = false; break; }
				if (this.places[p.place].p.hide.some((x) => Math.abs(x - p.x) < this.d.hide.reach)) p.hid = true;
				break;
			}
			case "radio": this.radio(p); break;
			case "go": this.leave(p); break;
		}
	}

	exit(p) { return this.places[p.place].p.exits.find((e) => Math.abs(e[1] - p.x) < this.d.pass.reach); }
	/** May he go there? Nobody walks into a place that is lost, or out of the last one. */
	open(from, to) { return this.places[to].zone < 3 && (this.t < this.d.zone.final || this.places[from].zone > 1); }
	leave(p) {
		const e = this.exit(p);
		if (!e || p.go_cd > 0) return false;
		if (!this.open(p.place, e[0])) { this.tell(p, ["shut", e[0]]); return false; }
		p.go = { to: e[0], from: p.place, t: this.d.pass.time };
		p.hid = false;
		p.heal = 0;
		p.fire = false;
		this.show(p.place, ["left", p.id]);
		return true;
	}

	radio(p) {
		const h = this.places[p.place];
		if (!h.radio || Math.abs(h.p.radio - p.x) > 1.6) return;
		h.radio = false;
		h.rev++;
		const best = this.items.filter((i) => (this.d.guns[i.kind] || this.d.chests[i.kind]) && i.place !== p.place).sort((a, b) => b.q - a.q)[0];
		const safe = this.order.filter((id) => this.places[id].zone === 0).pop() || this.end;
		this.tell(p, ["radio", best ? best.place : "", best ? best.kind : "", best ? best.q : 0, safe]);
		this.news(["noise", p.place, "radio"]);
	}

	reload(p) {
		const g = p.guns[p.slot], w = this.d.guns[g.id];
		if (p.load > 0 || !w.mag || g.mag >= w.mag || w.ammo && g.ammo <= 0) return;
		p.load = w.reload;
		this.tell(p, ["load", w.reload]);
	}

	/** From how far he can be seen: whoever lies is hard to make out, unless he has just fired. */
	seen(p, h = this.places[p.place]) { return p.loud > 0 ? this.d.sight : Math.min(this.d.body.seen[p.low], h.zone > 1 ? this.d.sight_fog : 99); }
	/** The fog of war: whoever is down behind a cover is not seen past it, and does not see past it himself until he rises. */
	veiled(p, o) {
		const V = this.d.cover.veil;
		return o.loud <= 0 && this.places[p.place].cover.some((c) => c.hp > 0 && (c.x - p.x) * (c.x - o.x) < 0 && (p.low && Math.abs(c.x - p.x) < V || o.low && Math.abs(c.x - o.x) < V));
	}
	sees(p, o) {
		const gap = Math.abs(o.x - p.x);
		return gap < this.d.hide.near || gap < this.seen(o) && !o.hid && !this.veiled(p, o);
	}

	/** How low he really is: at a chest and over his wounds he kneels, whatever he did before. */
	stoop(p) {
		return p.open || p.heal > 0 && !p.dir ? 1 : p.low;
	}

	/** One pull of the trigger. The round flies straight from the muzzle: over a cover or into it, over a head or into it. */
	shoot(p) {
		const g = p.guns[p.slot], w = this.d.guns[g.id], A = this.d.aim, C = this.d.cover, h = this.places[p.place];
		if (w.mag && g.mag <= 0) return this.reload(p);
		p.shot = 1 / w.rate;
		p.hid = false;
		p.heal = 0;
		p.loud = this.d.body.loud;
		if (w.mag) g.mag--;
		const melee = !w.mag, from = this.d.body.muzzle[p.low], line = [];
		const put = (o, k, tall, wide) => line.push({ gap: (o.x - p.x) * p.face, o, k, tall, wide });
		for (const o of this.in(p.place)) if (o !== p && (this.hand || this.sees(p, o))) put(o, "p", this.d.body.tall[this.stoop(o)], A.width);
		for (const z of this.foes) if (z.place === p.place && z.rise <= 0) put(z, "z", this.d.foes[z.kind].tall, z.max > 100 ? 0.8 : A.width);
		for (const n of h.nests) if (n.hp > 0) put(n, "n", 2.2, 0.8);
		if (this.truck && this.truck.place === p.place) put(this.truck, "t", 3.4, 2.4);
		if (!melee) for (const c of h.cover) if (c.hp > 0) put(c, "c", C.tall, C.wide);
		line.sort((a, b) => a.gap - b.gap);
		let slope = p.slope;
		const aimed = !this.hand && line.find((q) => q.gap > 0 && q.gap < w.range && (q.k === "p" && q.o.safe <= 0 || q.k !== "p" && q.k !== "c"));
		if (aimed) slope = (aimed.tall * 0.62 - from) / Math.max(0.8, aimed.gap);
		if (!melee) slope += (this.rnd() - 0.5) * 2 * A.spread;
		let left = w.through || 1, far = w.range;
		const hits = [];
		for (const { gap, o, k, tall, wide } of line) {
			if (gap < (k === "c" ? 0.1 : -wide) || gap - wide > w.range) continue;
			const y = from + slope * Math.max(0, gap);
			if (melee ? k === "p" && o.low === 2 && p.low === 0 : (k !== "z" || gap > A.close) && (y < 0 || y > tall)) continue;      // over it, or into the ground before it
			if (k === "p") {
				const m = this.d.miss, miss = this.hand || melee || w.range < 6 ? 0 : clamp((gap - m.from) / (w.range - m.from), 0, 1) * m.far + (o.dir ? m.moving : 0);
				if (o.safe > 0 || this.rnd() < miss) continue;
			}
			let dmg = w.dmg * this.d.rare[g.q].k * (w.fade ? 1 - w.fade * clamp(gap / w.range, 0, 1) : 1);
			if (k === "c") {
				o.hp -= dmg;
				if (o.hp <= 0) { h.rev++; this.show(p.place, ["crash", o.x]); }
				far = Math.max(0.3, gap - wide);
				break;
			}
			const head = this.hand && !melee && (k === "p" || k === "z") && y > tall * A.head;
			if (head) dmg *= A.head_dmg;
			if (k === "p") this.hurt(o, dmg, p, g.id); else this.harm(o, dmg, p, k);
			hits.push([o.id || 0, +head]);
			if (--left <= 0) { far = Math.max(0.5, gap); break; }
		}
		if (slope < 0) far = Math.min(far, from / -slope);
		this.show(p.place, ["shot", p.id, g.id, p.face, r2(far), r2(slope), hits]);
		if (!melee) for (const z of this.foes) if (z.place === p.place && Math.abs(z.x - p.x) < this.d.heard) z.wake = 6;      // the noise brings them
		if (w.mag && g.mag <= 0) this.reload(p);
	}

	hurt(p, dmg, by = null, how = "") {
		if (!p.alive || p.safe > 0 || p.go) return;
		if (p.bot && (!by || by.bot)) {              // those who only fill the match wear each other down slowly: it has to last
			const B = this.d.bots;
			dmg *= p.frail * (B.soft[0] + (B.soft[1] - B.soft[0]) * clamp((this.t - B.soft_at[0]) / (B.soft_at[1] - B.soft_at[0]), 0, 1) ** 2);
		}
		if (!p.bot && (by ? by.bot : this.d.foes[how])) {    // at first bots and infected let a living player look round and arm himself
			const [from, till] = this.d.bots.mercy;
			dmg *= clamp(from + (1 - from) * this.t / till, from, 1);
		}
		if (by && p.armor > 0) {
			const part = Math.min(p.armor, dmg * 0.6);
			p.armor -= part;
			dmg -= part;
		}
		p.hp -= dmg;
		p.heal = 0;
		if (by) { by.dealt += dmg; p.mind.foe = by.id; }
		this.tell(p, ["hurt", r2(dmg), by ? r2(by.x) : -1]);
		if (p.hp <= 0) this.fall(p, by, how);
	}

	fall(p, by, how) {
		const left = this.alive().length;
		p.alive = false;
		p.rank = left;
		p.hp = 0;
		this.ranks.unshift(p.id);
		if (by) by.kills++;
		for (const g of p.guns) if (g && !(g.id === "pistol" && !g.q)) this.drop(p.place, p.x + (this.rnd() - 0.5) * 2.4, g.id, 0, g.q, g.ammo);
		for (let i = 0; i < p.med; i++) this.drop(p.place, p.x + (this.rnd() - 0.5) * 2, "medkit");
		if (p.nade) this.drop(p.place, p.x + (this.rnd() - 0.5) * 2, "grenade");
		this.news(["fell", p.id, by ? by.id : 0, how, left - 1]);
		if (left - 1 <= 1) this.finish();
	}

	finish() {
		this.over = true;
		const last = this.alive()[0];
		if (last) { last.rank = 1; this.ranks.unshift(last.id); }
		this.news(["end", last ? last.id : 0]);
	}

	// ------------------------------------------------------------ the infected
	/** Somebody will come out at x in `t` seconds: they leave one hole one after another. how: hole, door, roof, nest, gate. */
	send(place, kind, x, how, t = 0) {
		if (t > 0) this.coming.push({ place, kind, x, how, t });
		else return this.born(place, kind, x, how);
	}

	born(place, kind, x, how) {
		const f = this.d.foes[kind];
		const z = { id: ++this.ids, kind, place, x: clamp(x, 0.5, this.d.wide - 0.5), hp: f.hp, max: f.hp, face: 1, hit: 0, wind: 0, wake: 0, rise: this.d.director.rise[how], to: 0, way: this.rnd() < 0.5 ? -1 : 1, turn: 1 + this.rnd() * 4 };
		this.foes.push(z);
		this.show(place, ["born", z.id, kind, r2(z.x), how]);
		return z;
	}

	harm(o, dmg, by, k) {
		o.hp -= dmg;
		if (k === "t") {
			if (o.hp > 0) return;
			this.truck = null;
			this.show(o.place, ["boom", r2(o.x)]);
			for (let i = 0; i < this.d.events.convoy.n; i++) this.drop(o.place, o.x + (i - 1.5) * 1.3, this.pick(["rifle", "minigun", "armor", "ammo", "grenade", "medkit"]), 1);
			return;
		}
		if (k === "n") {
			if (o.hp <= 0) { this.places[by.place].rev++; this.drop(by.place, o.x, this.pick(["plasma", "tesla", "medkit"]), 1); }
			return;
		}
		o.wake = 8;
		o.to = by.id;
		if (o.hp > 0) return;
		this.foes = this.foes.filter((z) => z !== o);
		by.foes++;
		this.show(o.place, ["dead", o.id, by.id]);
		if (o.kind === "boss") {
			for (let i = 0; i < this.d.events.boss.n; i++) this.drop(o.place, o.x + (i - 1.5) * 1.4, i ? this.pick(["medkit", "armor", "ammo", "grenade"]) : this.pick(["minigun", "plasma", "tesla", "rifle"]), 3);
			this.news(["bossdead", o.place, by.id]);
		} else if (this.rnd() < (o.max > 100 ? 0.5 : 0.07)) this.drop(o.place, o.x, this.pick(["medkit", "ammo", "ammo", "grenade"]));
	}

	/** The director: looks at each place once a second and decides whether somebody should come, and from where. */
	direct(h) {
		const D = this.d.director, here = this.in(h.id), n = this.crowd(h.id);
		if (this.foes.length + this.coming.length >= D.all || n >= D.place) return;
		const mins = this.t / 60;
		const want = Math.min(D.place, here.length ? (D.base + D.per_player * here.length + D.per_min * mins) * h.p.danger + D.zone[h.zone] : D.base * 0.5 * h.p.danger);
		for (const s of h.nests) if (s.hp > 0 && here.length && (s.t -= D.look) <= 0) {
			s.t = D.nest.every;
			if (this.foes.filter((z) => z.nest === s).length < D.nest.most) this.born(h.id, "hound", s.x, "nest").nest = s;
		}
		h.calm -= D.look * (n === 0 && here.length ? 2 : 1);
		if (h.calm > 0 || n >= want) return;
		h.calm = this.between(D.calm) / (1 + mins * 0.05);
		const free = (x) => here.every((p) => Math.abs(p.x - x) >= D.apart);
		const from = [...h.p.holes.map((x) => [x, "hole"]), ...h.p.doors.map((x) => [x, "door"]), ...h.p.roofs.map((x) => [x, "roof"]), ...(h.p.fog || h.zone > 1 ? h.p.exits.map((e) => [e[1], "gate"]) : [])].filter(([x]) => free(x));
		if (!from.length) return;
		const [x, how] = this.pick(from);
		const some = Math.min(1 + Math.floor(this.rnd() * 3), Math.ceil(want - n));
		for (let i = 0; i < some; i++) this.send(h.id, this.weighed(h.p.kinds), x, how, i * D.gap);
	}

	foe(z, dt) {
		const f = this.d.foes[z.kind], h = this.places[z.place];
		if (z.rise > 0) { z.rise -= dt; return; }
		z.hit -= dt;
		z.wake -= dt;
		let to = null, gap = z.wake > 0 || f.boss ? 99 : this.d.director.see;
		for (const p of this.in(z.place)) {
			if (p.hid) continue;
			const g = Math.abs(p.x - z.x) * (z.id && p.loud <= 0 ? [1, 1.5, 2.4][p.low] : 1) - (p.id === z.to ? 1.5 : 0);
			if (g < gap) { gap = g; to = p; }
		}
		const v = f.speed * this.d.zone.angry[h.zone] * dt;
		if (!to) {
			if ((z.turn -= dt) < 0) { z.turn = 2 + this.rnd() * 5; z.way = [-1, 0, 1][Math.floor(this.rnd() * 3)]; }
			z.x = clamp(z.x + z.way * v * 0.4, 1, this.d.wide - 1);
			if (z.way) z.face = z.way;
			z.wind = 0;
			return;
		}
		z.to = to.id;
		z.face = Math.sign(to.x - z.x) || z.face;
		if (z.wind > 0) {
			if ((z.wind -= dt) <= 0) {
				z.hit = f.every;
				if (Math.abs(to.x - z.x) < f.reach + 0.3) this.hurt(to, f.dmg, null, z.kind);
			}
		} else if (Math.abs(to.x - z.x) < f.reach) {
			if (z.hit <= 0) z.wind = f.big ? 0.6 : 0.35;
		} else z.x += z.face * Math.min(v, Math.abs(to.x - z.x));
	}

	// ------------------------------------------------------------ the infection and what happens
	infect(dt) {
		const Z = this.d.zone;
		this.order.forEach((id, i) => {
			const last = id === this.end, h = this.places[id], at = last ? 1e9 : Z.times[i];
			let now = this.t < at - Z.warn ? 0 : this.t < at ? 1 : this.t < at + Z.worse ? 2 : 3;
			if (!last && this.t >= Z.final) now = 3;
			if (last && this.t >= Z.end) now = this.t > Z.end + 45 ? 3 : 2;
			if (now !== h.zone) {
				h.zone = now;
				this.news(["zone", id, now]);
			}
		});
		if (this.t >= Z.final) {                       // the last place grows narrow
			const k = clamp((this.t - Z.final) / Z.shrink[1], 0, 1), cut = Z.shrink[0] / 2 * k;
			this.edge = [cut, this.d.wide - cut];
		}
		for (const p of this.alive()) {
			if (p.go) continue;
			let zone = this.places[p.place].zone;
			if (p.place === this.end && (p.x < this.edge[0] || p.x > this.edge[1])) zone = 3;
			p.inside = zone > 1 ? p.inside + dt : 0;
			if (zone > 1 && p.inside > Z.grace[zone] && (p.bite -= dt) <= 0) {
				p.bite = 1;
				const late = this.t > Z.end ? 1 + (this.t - Z.end) / 20 : 1;
				p.hp -= Z.dmg[zone] * late;
				this.tell(p, ["burn", zone]);
				if (p.hp <= 0) this.fall(p, null, "zone");
				if (this.over) return;
			}
		}
	}

	happen() {
		const E = this.d.events;
		if (this.t < this.next || this.t > this.d.zone.final) return;
		this.next = this.t + this.between(E.every);
		const good = Object.values(this.places).filter((h) => h.zone < 2);
		const h = this.pick(good.length ? good : [this.places[this.end]]);
		let kind = this.pick(E.kinds);
		if (kind === "boss" && (this.boss || this.t < E.boss.after)) kind = "drop";
		if (kind === "convoy" && this.truck) kind = "horde";
		if (kind === "drop" && this.crate) kind = "horde";
		const x = 6 + this.rnd() * (this.d.wide - 12);
		if (kind === "drop") this.crate = { place: h.id, x, t: E.drop.fall };
		if (kind === "convoy") this.truck = { place: h.id, x: 0, hp: E.convoy.hp, max: E.convoy.hp };
		if (kind === "boss") { this.boss = true; this.born(h.id, "boss", this.far(h, h.p.roofs), "roof"); }
		if (kind === "horde") {
			const D = this.d.director, gate = this.far(h, h.p.exits.map((e) => e[1]));
			for (let i = 0; i < D.horde.n && this.foes.length + this.coming.length < D.all && this.crowd(h.id) < D.place + 8; i++) this.send(h.id, i % 3 ? "walker" : "runner", gate, "gate", 0.01 + i * D.gap);
		}
		this.news(["event", kind, h.id, r2(x)]);
	}

	/** How many infected are in a place or about to come out there. */
	crowd(place) { return [...this.foes, ...this.coming].filter((z) => z.place === place).length; }

	/** Of these points the one farthest from everybody. */
	far(h, xs) {
		const near = (a) => Math.min(99, ...this.in(h.id).map((p) => Math.abs(p.x - a)));
		return [...xs].sort((a, b) => near(b) - near(a))[0];
	}

	// ------------------------------------------------------------ time
	step(dt) {
		if (this.over) return;
		this.t += dt;
		for (const p of this.alive()) this.live(p, dt);
		if (this.over) return;
		for (const c of this.coming) if ((c.t -= dt) <= 0) { const z = this.born(c.place, c.kind, c.x, c.how); if (c.how === "gate") z.wake = 12; }
		this.coming = this.coming.filter((c) => c.t > 0);
		for (const z of [...this.foes]) this.foe(z, dt);
		for (const n of this.nades) if ((n.t -= dt) <= 0) this.burst(n);
		this.nades = this.nades.filter((n) => n.t > 0);
		if (this.crate && (this.crate.t -= dt) <= 0) {
			const c = this.crate;
			this.crate = null;
			this.show(c.place, ["land", r2(c.x)]);
			this.stow(c.place, c.x, "supply");
		}
		if (this.truck && (this.truck.x += this.d.events.convoy.speed * dt) > this.d.wide) this.truck = null;
		const sec = Math.floor(this.t) !== Math.floor(this.t - dt);
		if (sec) {
			for (const h of Object.values(this.places)) {
				this.direct(h);
				if (h.zone === 3 && !this.in(h.id).length) this.foes = this.foes.filter((z) => z.place !== h.id);      // nobody sees them any more
			}
			this.happen();
			for (const i of [...this.items]) if ((i.left -= 1) <= 0) this.away(i);
		}
		this.infect(dt);
	}

	burst(n) {
		const G = this.d.grenade;
		this.show(n.place, ["boom", r2(n.x)]);
		const part = (x) => 1 - 0.5 * clamp(Math.abs(x - n.x) / G.r, 0, 1);
		for (const p of this.in(n.place)) if (Math.abs(p.x - n.x) < G.r) this.hurt(p, G.dmg * part(p.x) * (p === n.by ? 0.5 : 1), p === n.by ? null : n.by, "grenade");
		for (const z of [...this.foes]) if (z.place === n.place && Math.abs(z.x - n.x) < G.r) this.harm(z, G.dmg * 1.6 * part(z.x), n.by, "z");
		for (const c of this.places[n.place].cover) if (c.hp > 0 && Math.abs(c.x - n.x) < G.r) { c.hp = 0; this.places[n.place].rev++; this.show(n.place, ["crash", c.x]); }
		for (const s of this.places[n.place].nests) if (s.hp > 0 && Math.abs(s.x - n.x) < G.r) this.harm(s, G.dmg * 1.6, { ...n.by, place: n.place }, "n");
	}

	live(p, dt) {
		if (p.bot || !p.here) this.think(p, dt);
		for (const k of ["loud", "shot", "dash_cd", "safe", "go_cd"]) p[k] = Math.max(0, p[k] - dt);
		if (p.go) {
			if ((p.go.t -= dt) > 0) return;
			const to = p.go.to, from = p.go.from;
			p.go = null;
			p.place = to;
			p.x = this.places[to].p.exits.find((e) => e[0] === from)[1];
			p.face = p.x < this.d.wide / 2 ? 1 : -1;
			p.go_cd = this.d.pass.every;
			p.safe = this.d.pass.safe;
			p.inside = 0;
			p.known = null;
			this.show(to, ["came", p.id, r2(p.x)]);
			return;
		}
		if (p.open) {                                  // on his knees at a chest: whoever moves or fires lets go of it
			if (p.dir || p.fire || p.dash > 0 || !this.items.includes(p.open.item)) p.open = null;
			else if ((p.open.t -= dt) <= 0) { const i = p.open.item; p.open = null; this.take(p, i); }
		}
		const g = p.guns[p.slot], w = this.d.guns[g.id];
		if (p.dash > 0) {
			p.dash -= dt;
			p.x += p.face * this.d.dash.speed * dt;
		} else if (p.dir) {
			p.face = p.dir;
			p.hid = false;
			p.x += p.dir * this.d.speed * this.d.body.speed[p.low] * (w.slow || 1) * (p.heal ? 0.45 : 1) * dt;
		}
		if (p.aim && p.dash <= 0) p.face = p.aim;
		else if (p.fire && !this.hand && !p.bot && p.dash <= 0) {      // the game aims: he turns to the nearest one, as everywhere else
			const near = [...this.in(p.place).filter((o) => o !== p && this.sees(p, o)), ...this.foes.filter((z) => z.place === p.place && z.rise <= 0)].sort((a, b) => Math.abs(a.x - p.x) - Math.abs(b.x - p.x))[0];
			if (near && Math.abs(near.x - p.x) < this.d.sight) p.face = Math.sign(near.x - p.x) || p.face;
		}
		p.x = clamp(p.x, 0.6, this.d.wide - 0.6);
		if (p.heal > 0 && (p.heal -= dt) <= 0) {
			p.heal = 0;
			p.med--;
			p.hp = Math.min(this.d.hp, p.hp + this.d.medkit.heal);
			this.tell(p, ["healed"]);
		}
		if (p.load > 0 && (p.load -= dt) <= 0) {
			p.load = 0;
			const n = w.ammo ? Math.min(w.mag - g.mag, g.ammo) : w.mag - g.mag;
			g.mag += n;
			if (w.ammo) g.ammo -= n;
		}
		if (p.fire && p.shot <= 0 && p.load <= 0 && p.dash <= 0) this.shoot(p);
		for (const i of this.items) if (i.place === p.place && !this.d.guns[i.kind] && !this.d.chests[i.kind] && Math.abs(i.x - p.x) < 0.8 && this.take(p, i)) break;
	}

	// ------------------------------------------------------------ those who play for whoever is missing
	think(p, dt) {
		const m = p.mind, B = this.d.bots;
		if ((m.t -= dt) > 0) return;
		m.t = B.think * (0.7 + this.rnd() * 0.6);
		if (p.go) return;
		const h = this.places[p.place];
		p.dir = 0;
		p.fire = false;
		p.low = 0;
		p.slope = 0;
		const g = p.guns[p.slot], w = this.d.guns[g.id];
		if (w.mag && !g.mag && w.ammo && !g.ammo || w.range < 6 && !p.guns.some((o, i) => i && o)) this.wish(p, { a: "slot", v: 0 });
		const seen = this.in(p.place).filter((o) => o !== p && this.sees(p, o) && Math.abs(o.x - p.x) < B.see).sort((a, b) => Math.abs(a.x - p.x) - Math.abs(b.x - p.x))[0];
		const bad = this.foes.filter((z) => z.place === p.place && z.rise <= 0).sort((a, b) => Math.abs(a.x - p.x) - Math.abs(b.x - p.x))[0];
		const flee = h.zone > 1 || h.zone === 1 && this.rnd() < 0.1 || m.goal === "out";
		if (flee && this.t < this.d.zone.final + 30 && p.place !== this.end) {
			m.goal = "out";
			const way = this.way(p.place);
			if (way) {
				if (Math.abs(way[1] - p.x) < 1 && p.go_cd <= 0) { m.goal = null; this.wish(p, { a: "go" }); return; }
				p.dir = Math.abs(way[1] - p.x) < 0.8 ? 0 : Math.sign(way[1] - p.x);
				if (bad && (bad.x - p.x) * p.dir > 0 && Math.abs(bad.x - p.x) < 2 && p.dash_cd <= 0) this.wish(p, { a: "dash" });
				if (bad && Math.abs(bad.x - p.x) < 5 && (bad.x - p.x) * p.dir > 0) p.fire = true;
				return;
			}
		}
		if (p.hp < 50 && p.med > 0 && !p.heal && (!seen || Math.abs(seen.x - p.x) > 6)) this.wish(p, { a: "med" });
		const mid = (this.edge[0] + this.edge[1]) / 2;
		if (this.t > this.d.zone.final && Math.abs(p.x - mid) > (this.edge[1] - this.edge[0]) / 2 - 2) { p.dir = Math.sign(mid - p.x); return; }
		const foe = bad && Math.abs(bad.x - p.x) < (bad.wake > 0 ? 6 : 4) ? bad : null;
		if (seen) m.last = [seen.id, seen.x, this.t];
		const lost = !seen && m.last && this.t - m.last[2] < B.recall && this.players.get(m.last[0]).alive ? m.last : null;
		if (seen && (!m.eye || m.eye[0] !== seen.id || this.t > m.eye[2])) {      // to fight or to let him be: decided once for a while
			const late = clamp((this.t - B.brave_at[0]) / (B.brave_at[1] - B.brave_at[0]), 0, 1);
			m.eye = [seen.id, this.rnd() < B.brave[0] + (B.brave[1] - B.brave[0]) * late, this.t + B.mood];
		}
		if (seen && m.foe && p.hp < 40 && this.t < this.d.zone.final && this.rnd() < 0.6) {      // enough: away from him, or down behind something
			const c = h.cover.find((o) => o.hp > 0 && Math.abs(o.x - p.x) < 1.4 && (o.x - p.x) * (seen.x - p.x) > 0);
			if (c) p.low = 1; else p.dir = -Math.sign(seen.x - p.x);
			if (p.dash_cd <= 0) this.wish(p, { a: "dash" });
			return;
		}
		if (lost && !foe && (p.load > 0 || p.heal > 0) && this.behind(p, lost[1])) { p.low = 1; return; }      // stays down until he is ready
		const aim = foe && (!seen || Math.abs(foe.x - p.x) < Math.abs(seen.x - p.x)) ? foe : seen && (m.eye[1] || m.foe === seen.id && this.t < m.eye[2] || this.t > this.d.zone.final) ? seen : foe;
		if (aim) {
			const gap = Math.abs(aim.x - p.x), side = Math.sign(aim.x - p.x) || 1;
			const best = p.guns.map((o, i) => [o, i]).filter(([o]) => o && (!this.d.guns[o.id].mag || o.mag || o.ammo || !this.d.guns[o.id].ammo)).sort(([a], [b]) => this.fit(b, gap) - this.fit(a, gap))[0];
			if (best[1] !== p.slot) this.wish(p, { a: "slot", v: best[1] });
			const reach = this.d.guns[p.guns[p.slot].id].range;
			if (p.face !== side || gap > reach * 0.85) p.dir = side;
			else if (gap < 2 && reach > 3) p.dir = this.rnd() < 0.4 ? -side : 0;
			if (p.dir !== -side) p.fire = gap < reach && (aim === foe || this.rnd() < B.aim);
			if (this.hand) {                             // his hand trembles as much as a thumb does
				const tall = aim === seen ? this.d.body.tall[seen.low] : this.d.foes[foe.kind].tall;
				p.slope = (tall * 0.6 - this.d.body.muzzle[p.low]) / Math.max(1, gap) + (this.rnd() - 0.5) * 0.16;
			}
			if (aim === seen && p.load > 0 && this.behind(p, aim.x)) { p.low = 1; p.dir = 0; }
			else if (aim === seen && gap > 6 && p.dir === 0 && !this.behind(p, aim.x) && this.rnd() < 0.3) p.low = 1;
			if (aim === seen && p.nade && gap > 3.5 && gap < 7 && this.rnd() < 0.12) this.wish(p, { a: "nade" });
			if (aim === seen && p.dash_cd <= 0 && this.rnd() < 0.07) this.wish(p, { a: "dash" });
			return;
		}
		if (lost && m.eye && m.eye[0] === lost[0] && m.eye[1] && p.hp > 40) {      // goes to look where he lost him
			if (Math.abs(lost[1] - p.x) < 1) m.last = null; else p.dir = Math.sign(lost[1] - p.x);
			return;
		}
		const find = this.items.filter((i) => i.place === p.place && this.better(p, i)).sort((a, b) => Math.abs(a.x - p.x) - Math.abs(b.x - p.x))[0];
		if (find) {
			if (Math.abs(find.x - p.x) < 0.6) this.wish(p, { a: "take" }); else p.dir = Math.sign(find.x - p.x);
			return;
		}
		if (!m.walk || Math.abs(m.walk - p.x) < 1) {
			if (this.t > B.home && this.rnd() < B.roam && this.t < this.d.zone.final) m.goal = "out";
			m.walk = this.rnd() < 0.3 ? 0 : 2 + this.rnd() * (this.d.wide - 4);
		}
		if (m.walk) p.dir = Math.sign(m.walk - p.x);
	}

	/** Something to hide behind, close to him and on the side of x. */
	behind(p, x) { return this.places[p.place].cover.some((c) => c.hp > 0 && Math.abs(c.x - p.x) < 1.6 && (c.x - p.x) * (x - p.x) > 0); }

	fit(g, gap) {
		const w = this.d.guns[g.id];
		return gap > w.range ? -gap : w.dmg * w.rate * this.d.rare[g.q].k * (w.fade ? 1 - w.fade * gap / w.range : 1);
	}

	/** The exit that leads to where one can live longest. */
	way(from) {
		const life = (id) => this.order.indexOf(id);
		const far = { [this.end]: 0 }, open = [this.end];
		while (open.length) {
			const a = open.shift();
			for (const e of this.d.places[a].exits) if (far[e[0]] === undefined && (this.places[e[0]].zone < 3 || e[0] === from)) { far[e[0]] = far[a] + 1; open.push(e[0]); }
		}
		const can = this.d.places[from].exits.filter((e) => this.open(from, e[0]));
		if (this.t < this.d.zone.times[2]) return can.filter((e) => this.places[e[0]].zone === 0).sort((a, b) => life(b[0]) + this.rnd() * 3 - life(a[0]) - this.rnd() * 3)[0] || can[0];
		return can.sort((a, b) => (far[a[0]] ?? 9) - (far[b[0]] ?? 9))[0];
	}

	// ------------------------------------------------------------ what a phone may know
	/** Only what this player can see: whoever is hidden, far off or elsewhere is not in it, so there is nothing to spy on. */
	view(p) {
		const h = this.places[p.place];
		const out = { t: "s", c: r2(this.t), n: this.alive().length, me: [r2(p.x), p.face, Math.ceil(p.hp), Math.ceil(p.armor), p.slot, p.guns.map((g) => g && [g.id, g.q, g.mag, g.ammo]), p.med, p.nade, p.kills, r2(p.load), r2(p.dash_cd), r2(p.go_cd), p.heal ? r2(p.heal) : 0, +p.hid, +p.alive, p.go ? p.go.to : "", p.place, +(p.safe > 0), p.low, p.open ? r2(1 - p.open.t / this.d.open) : 0] };
		out.p = this.in(p.place).filter((o) => o !== p && this.sees(p, o)).map((o) => [o.id, r2(o.x), o.face, o.guns[o.slot].id, Math.ceil(o.hp), o.dash > 0 ? 2 : o.dir ? 1 : 0, +o.fire, o.low, r2(o.slope), o.open ? 1 : o.heal > 0 && !o.dir ? 2 : 0]);
		out.z = this.foes.filter((z) => z.place === p.place && Math.abs(z.x - p.x) < 18).map((z) => [z.id, z.kind, r2(z.x), z.face, Math.ceil(z.hp / z.max * 100), z.wind > 0 ? 1 : 0]);
		if (this.truck && this.truck.place === p.place) out.k = [r2(this.truck.x), Math.ceil(this.truck.hp / this.truck.max * 100)];
		if (this.crate && this.crate.place === p.place) out.b = [r2(this.crate.x), r2(this.crate.t)];
		if (this.t >= this.d.zone.final) out.w = this.edge.map(r2);
		const mark = p.place + h.rev;
		if (p.known !== mark) {
			p.known = mark;
			out.g = this.items.filter((i) => i.place === p.place).map((i) => [i.id, i.kind, i.x, i.q]);
			out.o = h.nests.filter((n) => n.hp > 0).map((n) => n.x);
			out.r = +h.radio;
			out.v = h.cover.filter((c) => c.hp > 0).map((c) => c.x);
		}
		if (p.ev.length) { out.e = p.ev; p.ev = []; }
		return out;
	}

	/** The table of the match, best first. */
	table() { return [...this.players.values()].sort((a, b) => (a.rank || 0) - (b.rank || 0)).map((p) => [p.id, p.name, p.hero, p.rank, p.kills, p.foes, Math.round(p.dealt), +p.bot]); }

	/** What a player has earned: nothing found in the match is kept, only coins and crystals for the place and the kills. */
	pay(p) {
		const P = this.d.pay;
		return { coins: (P.place[p.rank - 1] || 0) + p.kills * P.kill + p.foes * P.foe, gems: P.gems[p.rank - 1] || 0 };
	}
}
