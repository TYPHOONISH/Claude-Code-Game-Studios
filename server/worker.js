// Vesperrot: serves the game files, keeps the players' accounts with their progress, and joins up to three players in a room.
// The room only passes messages between them, the fight itself is counted on the phones (src/coop.gd).
import { DurableObject } from "cloudflare:workers";
import { Match } from "./royale.js";
import ROYALE from "../assets/data/royale.json";

const CODE = /^\d{5}$/;
const SEATS = 3;
const KEY = /^[0-9a-f]{8,40}$/;
const KEEP = 25000;                                   // ms a broken line keeps its seat among others
const KEEP_ALONE = 240000;                            // the same while nobody has come yet: he is in another app, sending the link
const ASLEEP = 14000;                                 // ms without a sign of life of one who looks for a partner
const MAX = 24000;                                    // the longest message, characters
const ASKS = ["join", "in", "me", "save", "top", "out", "pass", "forget", "pals"];
const BODY_MAX = 260000;
const PER_SECOND = 90;                                // a player who sends more is cut off

function home(origin, host) {
	try { return new URL(origin).host === host; } catch { return false; }
}

const say = (status, body) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });

/** Pages that may ask: our own site and the game's page on itch.io, which serves games from itch.zone. */
const ITCH = /^https:\/\/([a-z0-9-]+\.)*itch\.zone$/;
const welcome = (origin, host) => home(origin, host) || ITCH.test(origin);

/** The same answer, readable for the page on itch.io. No cookies are used, the token travels in a header. */
function open(origin, answer) {
	if (!ITCH.test(origin || "")) return answer;
	const h = new Headers(answer.headers);
	h.set("Access-Control-Allow-Origin", origin);
	h.set("Access-Control-Allow-Headers", "Authorization, Content-Type");
	h.set("Access-Control-Max-Age", "86400");
	h.set("Vary", "Origin");
	return new Response(answer.body, { status: answer.status, headers: h });
}

/** The requests about accounts: POST /api/<what> with a JSON body, answered in JSON; the errors are short words. */
async function api(request, env, url) {
	const what = url.pathname.slice(5);
	if (request.method === "OPTIONS") return new Response(null, { status: 204 });
	if (what === "ping") return say(200, { game: "vesperrot" });
	if (request.method !== "POST" || !ASKS.includes(what)) return say(404, { error: "what" });
	const origin = request.headers.get("Origin");
	if (origin && !welcome(origin, url.host)) return say(403, { error: "page" });
	if (Number(request.headers.get("Content-Length") || 0) > BODY_MAX) return say(413, { error: "big" });
	const text = await request.text();
	if (text.length > BODY_MAX) return say(413, { error: "big" });
	let body;
	try { body = JSON.parse(text || "{}"); } catch { return say(400, { error: "json" }); }
	if (!body || typeof body !== "object") return say(400, { error: "json" });
	const token = (request.headers.get("Authorization") || "").replace(/^Bearer /, "");
	const ip = request.headers.get("CF-Connecting-IP") || "local";
	try {
		const [status, answer] = await env.PLAYERS.get(env.PLAYERS.idFromName("all")).ask(what, body, token, ip);
		return say(status, answer);
	} catch (e) {
		console.error(what, e && e.message);
		return say(500, { error: "server" });
	}
}

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname === "/ws") {
			const find = url.searchParams.get("find") === "1";
			const code = find ? "find" : url.searchParams.get("code") || "";
			if (request.headers.get("Upgrade") !== "websocket" || !find && !CODE.test(code)) return new Response("room?", { status: 400 });
			const origin = request.headers.get("Origin");
			if (origin && !welcome(origin, url.host)) return new Response("wrong page", { status: 403 });
			return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
		}
		if (url.pathname === "/royale") {
			if (request.headers.get("Upgrade") !== "websocket") return new Response("match?", { status: 400 });
			const origin = request.headers.get("Origin");
			if (origin && !welcome(origin, url.host)) return new Response("wrong page", { status: 403 });
			const hand = url.searchParams.get("hand") === "1";
			let id = url.searchParams.get("match") || "";       // back into the match he was cut off from
			if (!MATCH.test(id)) id = await env.ROYALE.get(env.ROYALE.idFromName(hand ? "gate-hand" : "gate")).seat(hand);
			url.searchParams.set("room", id);
			return env.ROYALE.get(env.ROYALE.idFromName(id)).fetch(new Request(url, request));
		}
		if (url.pathname.startsWith("/api/")) return open(request.headers.get("Origin"), await api(request, env, url));
		return env.ASSETS.fetch(request);
	},
};

/**
 * A room for up to three. Everybody has a seat with a number and one of them leads: his phone moves the enemies. A line
 * that breaks by itself keeps its seat for a while: whoever comes back with the same key sits down again and the others
 * only wait; "bye" gives the seat up at once. When the leader leaves, the lowest seat leads on. The room named "find"
 * brings two strangers together: both get the number of a room of their own.
 */
export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.rate = new Map();
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	/** What is written on a line: {key, seat, at, left}. */
	who(ws) { return ws.deserializeAttachment() || {}; }
	mark(ws, more) { ws.serializeAttachment({ ...this.who(ws), ...more }); }
	seated() { return this.ctx.getWebSockets("in").filter((w) => w.readyState === 1 && !this.who(w).left); }
	send(ws, what) { try { ws.send(JSON.stringify(what)); } catch {} }

	async held() { return ((await this.ctx.storage.get("held")) || []).filter((h) => h.until > Date.now()); }
	async hold(list) {
		if (!list.length) return this.ctx.storage.delete("held");
		await this.ctx.storage.put("held", list);
		await this.ctx.storage.setAlarm(Math.min(...list.map((h) => h.until)) + 50);
	}

	/** The answer needs an open line, so it is opened, and shut only when the words have surely been read. */
	refuse(pair, why) {
		pair[1].accept();
		pair[1].send(JSON.stringify({ sys: why }));
		setTimeout(() => { try { pair[1].close(4000, why); } catch {} }, 1500);
		return new Response(null, { status: 101, webSocket: pair[0] });
	}

	sit(pair, card) {
		this.ctx.acceptWebSocket(pair[1], ["in"]);
		pair[1].serializeAttachment({ ...card, at: Date.now() });
		return new Response(null, { status: 101, webSocket: pair[0] });
	}

	async fetch(request) {
		const ask = new URL(request.url).searchParams;
		const key = KEY.test(ask.get("key") || "") ? ask.get("key") : "";
		const pair = new WebSocketPair();
		if (ask.get("find") === "1") return this.meet(pair, key);
		const held = await this.held();
		const here = this.seated();
		const old = key && here.find((w) => this.who(w).key === key);
		const kept = key && held.find((h) => h.key === key);
		const others = here.filter((w) => w !== old);
		const seats = [...others.map((w) => this.who(w).seat), ...held.filter((h) => h.key !== key).map((h) => h.seat)];
		if (old || kept) {                                // back again; the old line may not know yet that it is dead
			const seat = (old ? this.who(old) : kept).seat;
			if (old) {
				this.mark(old, { left: true });
				try { old.close(4002, "again"); } catch {}
			}
			await this.hold(held.filter((h) => h.key !== key));
			const answer = this.sit(pair, { key, seat });
			this.send(pair[1], { sys: "in", seat, lead: await this.lead(), here: seats, away: seats.filter((n) => !others.some((w) => this.who(w).seat === n)), back: true });
			for (const w of others) this.send(w, { sys: "back", seat });
			return answer;
		}
		const make = ask.get("make") === "1", friendly = ask.get("pair") === "1";
		if (make && seats.length && !friendly) return this.refuse(pair, "taken");
		if (!make && !seats.length && !friendly) return this.refuse(pair, "none");
		if (seats.length >= SEATS) return this.refuse(pair, "full");
		const seat = [...Array(SEATS).keys()].find((n) => !seats.includes(n));
		if (!seats.length) await this.ctx.storage.put("lead", seat);
		const answer = this.sit(pair, { key, seat });
		this.send(pair[1], { sys: "in", seat, lead: await this.lead(), here: seats, away: held.map((h) => h.seat) });
		for (const w of others) this.send(w, { sys: "come", seat });
		return answer;
	}

	async lead() { return (await this.ctx.storage.get("lead")) || 0; }

	/** Two who look for somebody to play with. */
	meet(pair, key) {
		const now = Date.now();
		const awake = this.seated().filter((w) => {
			const heard = Math.max(this.who(w).at || 0, Number(this.ctx.getWebSocketAutoResponseTimestamp(w) || 0));
			if (now - heard < ASLEEP && this.who(w).key !== key) return true;
			this.mark(w, { left: true });
			try { w.close(4003, "asleep"); } catch {}
			return false;
		});
		const answer = this.sit(pair, { key });
		if (!awake.length) {
			this.send(pair[1], { sys: "seek" });
			return answer;
		}
		const code = String(10000 + crypto.getRandomValues(new Uint32Array(1))[0] % 90000);
		for (const w of [awake[0], pair[1]]) {
			this.send(w, { sys: "meet", code, make: w === awake[0] });
			this.mark(w, { left: true });                  // the phone hangs up itself
		}
		return answer;
	}

	async webSocketMessage(ws, text) {
		const now = Math.floor(Date.now() / 1000);
		const r = this.rate.get(ws);
		const n = r && r.s === now ? r.n + 1 : 1;
		this.rate.set(ws, { s: now, n });
		if (typeof text !== "string" || text.length > MAX || n > PER_SECOND) {
			await this.gone(ws);
			return ws.close(4001, "too much");
		}
		if (text === "bye") {
			await this.gone(ws);
			return ws.close(1000, "bye");
		}
		if (this.who(ws).left) return;
		for (const w of this.seated()) if (w !== ws) try { w.send(text); } catch {}
	}

	async webSocketClose(ws) { await this.broke(ws); }
	async webSocketError(ws) { await this.broke(ws); }

	/** The line broke by itself: the seat is kept. */
	async broke(ws) {
		this.rate.delete(ws);
		try { ws.close(); } catch {}
		const card = this.who(ws);
		if (card.left) return;
		this.mark(ws, { left: true });
		if (!card.key || card.seat === undefined) return this.empty(card.seat);
		const others = this.seated().filter((w) => w !== ws);
		const held = (await this.held()).filter((h) => h.key !== card.key);
		await this.hold([...held, { key: card.key, seat: card.seat, until: Date.now() + (others.length || held.length ? KEEP : KEEP_ALONE) }]);
		for (const w of others) this.send(w, { sys: "lost", seat: card.seat });
	}

	/** Left for good. */
	async gone(ws) {
		this.rate.delete(ws);
		if (this.who(ws).left) return;
		this.mark(ws, { left: true });
		await this.empty(this.who(ws).seat);
	}

	/** A seat is free again: the others hear of it, and who leads from now on. */
	async empty(seat) {
		if (seat === undefined) return;                   // he only looked for a partner
		const here = this.seated(), held = await this.held();
		const seats = [...here.map((w) => this.who(w).seat), ...held.map((h) => h.seat)].sort();
		if (seats.length && !seats.includes(await this.lead())) await this.ctx.storage.put("lead", here.length ? Math.min(...here.map((w) => this.who(w).seat)) : seats[0]);
		if (!seats.length) await this.ctx.storage.delete("lead");
		const lead = await this.lead();
		for (const w of here) this.send(w, { sys: "gone", seat, lead });
	}

	/** Those who were waited for in vain. */
	async alarm() {
		const all = (await this.ctx.storage.get("held")) || [];
		const still = all.filter((h) => h.until > Date.now());
		await this.hold(still);
		for (const h of all) if (!still.includes(h)) await this.empty(h.seat);
	}
}

const MATCH = /^m[01]-[0-9a-f]{16}$/;
const SKIN = /^[a-z0-9_]{0,24}$/;
const WISHES = 45;                                    // messages a second a phone may send in a match

/**
 * DEAD ROYALE. The object named "gate" (one for each kind of aim) sends everybody who comes within the same few seconds
 * into the same match; every other object is a match: it alone counts it (server/royale.js), and tells each phone what
 * its player sees. Bots take the empty places, and the place of whoever is cut off until he is back.
 */
export class Royale extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.lines = new Map();                       // line -> {p, key, s, n}
		this.keys = new Map();
		this.match = null;
		this.open = null;
	}

	/** The gate: the match that still waits for players. */
	async seat(hand) {
		const now = Date.now();
		if (!this.open || now > this.open.until || this.open.n >= ROYALE.players) this.open = { id: `m${+hand}-${hex(crypto.getRandomValues(new Uint8Array(8)))}`, until: now + (ROYALE.wait - 2) * 1000, n: 0 };
		this.open.n++;
		return this.open.id;
	}

	send(ws, what) { try { ws.send(JSON.stringify(what)); } catch {} }

	async fetch(request) {
		const ask = new URL(request.url).searchParams;
		const key = KEY.test(ask.get("key") || "") ? ask.get("key") : "";
		const pair = new WebSocketPair(), ws = pair[1];
		ws.accept();
		const answer = new Response(null, { status: 101, webSocket: pair[0] });
		const old = key && this.keys.get(key);
		if (!this.match) {
			if (ask.get("match")) { this.send(ws, { t: "none" }); setTimeout(() => { try { ws.close(4000, "none"); } catch {} }, 1000); return answer; }
			const hand = ask.get("hand") === "1";
			this.match = new Match(ROYALE, crypto.getRandomValues(new Uint32Array(1))[0], hand);
			this.wait = ROYALE.wait;
			this.begun = false;
			this.alone = 0;
			this.last = Date.now();
			this.tick = setInterval(() => this.beat(), ROYALE.step * 1000);
		}
		if (!old && (this.begun || this.match.players.size >= ROYALE.players)) {
			this.send(ws, { t: "late" });
			setTimeout(() => { try { ws.close(4000, "late"); } catch {} }, 1000);
			return answer;
		}
		const nick = (ask.get("nick") || "").trim();
		const hero = ROYALE.bots.heroes.includes(ask.get("hero")) ? ask.get("hero") : "vesper";
		const p = old || this.match.join({ name: NICK.test(nick) ? nick : "", hero, skin: SKIN.test(ask.get("skin") || "") ? ask.get("skin") : "" });
		if (old) for (const [w, l] of this.lines) if (l.p === p) { this.lines.delete(w); try { w.close(4002, "again"); } catch {} }
		p.here = true;
		p.known = null;
		p.dir = 0;
		p.fire = false;
		if (key) this.keys.set(key, p);
		this.lines.set(ws, { p, s: 0, n: 0 });
		ws.addEventListener("message", (e) => this.heard(ws, e.data));
		for (const what of ["close", "error"]) ws.addEventListener(what, () => this.lost(ws));
		this.send(ws, { t: "hello", me: p.id, id: ask.get("room"), hand: this.match.hand, begun: this.begun });
		if (this.begun) this.send(ws, this.start());
		return answer;
	}

	heard(ws, text) {
		const l = this.lines.get(ws);
		if (!l) return;
		const s = Math.floor(Date.now() / 1000);
		l.n = l.s === s ? l.n + 1 : 1;
		l.s = s;
		if (typeof text !== "string" || text.length > 400 || l.n > WISHES) { this.lost(ws); try { ws.close(4001, "too much"); } catch {} return; }
		if (text === "ping") { try { ws.send("pong"); } catch {} return; }
		if (text === "bye") {
			if (this.begun && l.p.alive && !this.match.over) this.match.fall(l.p, null, "left");
			this.lost(ws);
			try { ws.close(1000, "bye"); } catch {}
			return;
		}
		let m;
		try { m = JSON.parse(text); } catch { return; }
		if (this.begun && m && typeof m === "object") this.match.wish(l.p, m);
	}

	lost(ws) {
		const l = this.lines.get(ws);
		if (!l) return;
		this.lines.delete(ws);
		l.p.here = false;
		if (!this.begun) { this.match.players.delete(l.p.id); for (const [k, p] of this.keys) if (p === l.p) this.keys.delete(k); }
	}

	start() { return { t: "start", who: [...this.match.players.values()].map((p) => [p.id, p.name, p.hero, p.skin, +p.bot]) }; }

	beat() {
		const now = Date.now(), dt = Math.min(0.2, (now - this.last) / 1000);
		this.last = now;
		const m = this.match;
		if (!this.begun) {
			const was = Math.ceil(this.wait);
			this.wait -= dt;
			if (!this.lines.size) return this.wait < 0 ? this.stop() : undefined;
			if (m.players.size >= ROYALE.players) this.wait = Math.min(this.wait, 1);
			if (this.wait > 0) {
				if (Math.ceil(this.wait) !== was) for (const ws of this.lines.keys()) this.send(ws, { t: "wait", n: m.players.size, left: Math.ceil(this.wait) });
				return;
			}
			m.fill();
			m.begin();
			this.begun = true;
			for (const ws of this.lines.keys()) this.send(ws, this.start());
		}
		m.step(dt);
		this.alone = this.lines.size ? 0 : this.alone + dt;
		this.odd = !this.odd;
		if (this.odd || m.over) for (const [ws, l] of this.lines) {
			if (l.told) continue;
			this.send(ws, m.view(l.p));
			if (!l.p.alive || m.over) {
				l.told = true;
				this.send(ws, { t: "end", rank: l.p.rank, pay: m.pay(l.p), table: m.table(), time: Math.round(m.t) });
			}
		}
		const waiting = [...this.keys.values()].some((p) => p.alive && !p.here) && this.alone < 25;
		if (m.over || !waiting && ![...this.lines.values()].some((l) => l.p.alive)) this.stop();
	}

	/** Nobody needs the match any more. */
	stop() {
		clearInterval(this.tick);
		const lines = [...this.lines.keys()];
		setTimeout(() => { for (const ws of lines) try { ws.close(1000, "end"); } catch {} }, 3000);
		this.match = null;
		this.lines.clear();
		this.keys.clear();
	}
}

const NICK = /^[\p{L}\p{N}](?:[\p{L}\p{N}_.\- ]{1,14})[\p{L}\p{N}]$/u;    // 3 to 16 letters and digits
const MAIL = /^[^\s@<>"']{1,64}@[^\s@<>"']{1,180}\.[^\s@<>"'.]{2,24}$/;
const ROUNDS = 3;                                     // times 100000, the most one call of PBKDF2 may take here
const SESSION = 180 * 86400;                          // s a phone stays signed in without being used
const SAVE_MAX = 200000;
const TRIES = { login: [8, 900], ip: [40, 900], join: [10, 3600], top: [60, 600], pal: [20, 3600], call: [40, 600], pic: [15, 3600] };    // [how many, in how many seconds]

/** The tables of the best: the most a number can honestly be, and whether it starts anew every Monday (UTC). */
const BOARDS = { wave: { most: 400, weekly: true }, timed: { most: 1500, weekly: true }, tower: { most: 2000, weekly: false } };
const ROWS = 10;
const KEEP_WEEKS = 3;

const PALS = 60;                                      // friends one can have
const AWAKE = 80;                                     // s since the last word of a phone that still counts as playing now
const CALL = 150;                                     // s an invitation into a lobby is good for
const DOING = ["menu", "lobby", "fight"];
const PIC = /^\/9j\/[A-Za-z0-9+/]{200,23990}={0,2}$/;    // a small JPEG in base64: the picture a player uploaded
const PIC_ID = /^pic_[a-z0-9]{8}$/;

const enc = new TextEncoder();
const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
const sha = async (t) => hex(await crypto.subtle.digest("SHA-256", enc.encode(t)));
const dice = (n) => hex(crypto.getRandomValues(new Uint8Array(n)));
const now = () => Math.floor(Date.now() / 1000);

/** A password is never kept: only this slow salted hash of it. */
async function mix(password, salt, rounds) {
	let secret = enc.encode(password.normalize("NFKC"));
	for (let i = 0; i < rounds; i++) {
		const key = await crypto.subtle.importKey("raw", secret, "PBKDF2", false, ["deriveBits"]);
		secret = new Uint8Array(await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: enc.encode(salt + ":" + i), iterations: 100000 }, key, 256));
	}
	return hex(secret);
}

function same(a, b) {
	let d = a.length ^ b.length;
	for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i % b.length);
	return d === 0;
}

/** All accounts in one small database: who they are, where they are signed in and the progress of each. */
export class Players extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.sql = ctx.storage.sql;
		this.sql.exec(`CREATE TABLE IF NOT EXISTS players (id TEXT PRIMARY KEY, nick TEXT NOT NULL, nick_key TEXT NOT NULL UNIQUE, mail TEXT NOT NULL UNIQUE,
			salt TEXT NOT NULL, hash TEXT NOT NULL, rounds INTEGER NOT NULL, made INTEGER NOT NULL, seen INTEGER NOT NULL, save TEXT NOT NULL DEFAULT '', rev INTEGER NOT NULL DEFAULT 0)`);
		this.sql.exec("CREATE TABLE IF NOT EXISTS sessions (key TEXT PRIMARY KEY, player TEXT NOT NULL, until INTEGER NOT NULL)");
		this.sql.exec("CREATE TABLE IF NOT EXISTS tries (who TEXT NOT NULL, at INTEGER NOT NULL)");
		this.sql.exec("CREATE INDEX IF NOT EXISTS tries_who ON tries (who, at)");
		this.sql.exec("CREATE INDEX IF NOT EXISTS sessions_player ON sessions (player)");
		this.sql.exec("CREATE TABLE IF NOT EXISTS best (board TEXT NOT NULL, week INTEGER NOT NULL, player TEXT NOT NULL, n INTEGER NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (board, week, player))");
		this.sql.exec("CREATE TABLE IF NOT EXISTS pals (a TEXT NOT NULL, b TEXT NOT NULL, ok INTEGER NOT NULL DEFAULT 0, at INTEGER NOT NULL, PRIMARY KEY (a, b))");    // a asked b
		this.sql.exec("CREATE INDEX IF NOT EXISTS pals_b ON pals (b)");
		this.sql.exec("CREATE TABLE IF NOT EXISTS live (player TEXT PRIMARY KEY, at INTEGER NOT NULL, face TEXT NOT NULL, level INTEGER NOT NULL, doing TEXT NOT NULL)");
		this.sql.exec("CREATE TABLE IF NOT EXISTS calls (a TEXT NOT NULL, b TEXT NOT NULL, room TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (a, b))");
		this.sql.exec("CREATE TABLE IF NOT EXISTS pics (player TEXT PRIMARY KEY, id TEXT NOT NULL, data TEXT NOT NULL)");
		this.sql.exec("CREATE INDEX IF NOT EXISTS best_order ON best (board, week, n DESC, at)");
	}

	one(query, ...args) { return this.sql.exec(query, ...args).toArray()[0]; }

	/** Counts an attempt; false when there have been too many. */
	may(kind, who) {
		const [most, span] = TRIES[kind];
		const key = kind + ":" + who;
		this.sql.exec("DELETE FROM tries WHERE at < ?", now() - 3600);
		if (this.one("SELECT COUNT(*) AS n FROM tries WHERE who = ? AND at > ?", key, now() - span).n >= most) return false;
		this.sql.exec("INSERT INTO tries VALUES (?, ?)", key, now());
		return true;
	}

	async open(id) {
		const token = dice(32);
		const key = await sha(token);
		this.sql.exec("DELETE FROM sessions WHERE until < ?", now());
		this.sql.exec("INSERT INTO sessions VALUES (?, ?, ?)", key, id, now() + SESSION);
		return token;
	}

	/** The owner of the game: their mail stands in the secret ADMINS (several with commas), never in the code. */
	admin(p) { return String(this.env.ADMINS || "").toLowerCase().split(",").map((m) => m.trim()).includes(p.mail); }

	card(p) { return { id: p.id, nick: p.nick, mail: p.mail, save: p.save, rev: p.rev, admin: this.admin(p) }; }

	/** Which place a player has in a table, 0 when none. */
	place(board, week, id) {
		const mine = this.one("SELECT n, at FROM best WHERE board = ? AND week = ? AND player = ?", board, week, id);
		if (!mine) return { place: 0, n: 0 };
		const ahead = this.one("SELECT COUNT(*) AS k FROM best WHERE board = ? AND week = ? AND (n > ? OR n = ? AND (at < ? OR at = ? AND player < ?))", board, week, mine.n, mine.n, mine.at, mine.at, id).k;
		return { place: ahead + 1, n: mine.n };
	}

	/** Takes the results a phone has ({week, wave, timed, tower}) and answers with the tables and the places of last week. */
	top(p, sent) {
		const week = Math.floor((Math.floor(now() / 86400) + 3) / 7);
		const theirs = Number.isInteger(sent.week) && Math.abs(sent.week - week) <= 1 ? sent.week : 0;     // Monday comes at different hours
		const boards = {}, last = {};
		for (const [id, b] of Object.entries(BOARDS)) {
			const n = sent[id], at = b.weekly ? week : 0, to = b.weekly ? theirs : 0;
			if (Number.isInteger(n) && n > 0 && n <= b.most && (to || !b.weekly))
				this.sql.exec("INSERT INTO best VALUES (?, ?, ?, ?, ?) ON CONFLICT (board, week, player) DO UPDATE SET n = excluded.n, at = excluded.at WHERE excluded.n > best.n", id, to, p.id, n, Date.now());
			boards[id] = {
				list: this.sql.exec("SELECT players.nick, best.n, best.player = ? AS me FROM best JOIN players ON players.id = best.player WHERE board = ? AND week = ? ORDER BY n DESC, at, best.player LIMIT ?", p.id, id, at, ROWS).toArray().map((r) => [r.nick, r.n, r.me]),
				all: this.one("SELECT COUNT(*) AS k FROM best WHERE board = ? AND week = ?", id, at).k,
				...this.place(id, at, p.id),
			};
			if (b.weekly) last[id] = this.place(id, week - 1, p.id).place;
		}
		this.sql.exec("DELETE FROM best WHERE week > 0 AND week < ?", week - KEEP_WEEKS);
		return { week, boards, last };
	}

	/** What two are to each other: undefined, or the row of who asked whom. */
	bond(a, b) { return this.one("SELECT * FROM pals WHERE a = ? AND b = ? OR a = ? AND b = ?", a, b, b, a); }

	/**
	 * Friends: a phone says that it is awake ({face, level, doing}), may do one thing with the player `who`
	 * (add, yes, no, drop, call into `room`, heard = the invitation was seen) and gets the whole list back.
	 * "paint" keeps the picture the player uploaded; "look" brings the picture of `who`: his own or an accepted friend's, nobody else's.
	 * Others are known by the nickname only.
	 */
	pals(p, body) {
		const str = (k) => (typeof body[k] === "string" ? body[k] : "");
		const t = now();
		let said = "", pic;
		if (DOING.includes(body.doing))
			this.sql.exec("INSERT INTO live VALUES (?, ?, ?, ?, ?) ON CONFLICT (player) DO UPDATE SET at = excluded.at, face = excluded.face, level = excluded.level, doing = excluded.doing",
				p.id, t, /^[a-z0-9_]{1,24}$/.test(str("face")) ? str("face") : "hero", Number.isInteger(body.level) ? Math.min(999, Math.max(1, body.level)) : 1, body.doing);
		if (str("do") === "paint") {
			if (!PIC.test(str("pic")) || !PIC_ID.test(str("id"))) said = "nobody";
			else if (!this.may("pic", p.id)) said = "often";
			else { this.sql.exec("INSERT OR REPLACE INTO pics VALUES (?, ?, ?)", p.id, str("id"), str("pic")); said = "painted"; }
		} else if (str("do")) {
			const q = this.one("SELECT id, nick FROM players WHERE nick_key = ?", str("who").normalize("NFKC").trim().replace(/ +/g, " ").toLowerCase());
			const bond = q && this.bond(p.id, q.id);
			switch (str("do")) {
				case "add":
					if (!this.may("pal", p.id)) said = "often";
					else if (!q) said = "nobody";
					else if (q.id === p.id) said = "self";
					else if (bond && bond.ok) said = "already";
					else if (this.one("SELECT COUNT(*) AS n FROM pals WHERE a = ? OR b = ? AND ok = 1", p.id, p.id).n >= PALS) said = "full";
					else if (bond && bond.b === p.id) { this.sql.exec("UPDATE pals SET ok = 1, at = ? WHERE a = ? AND b = ?", t, q.id, p.id); said = "friends"; }
					else { if (!bond) this.sql.exec("INSERT INTO pals VALUES (?, ?, 0, ?)", p.id, q.id, t); said = "asked"; }
					break;
				case "yes":
					if (bond && !bond.ok && bond.b === p.id) { this.sql.exec("UPDATE pals SET ok = 1, at = ? WHERE a = ? AND b = ?", t, q.id, p.id); said = "friends"; }
					break;
				case "no": case "drop":
					if (bond) {
						this.sql.exec("DELETE FROM pals WHERE a = ? AND b = ?", bond.a, bond.b);
						this.sql.exec("DELETE FROM calls WHERE a = ? AND b = ? OR a = ? AND b = ?", p.id, q.id, q.id, p.id);
					}
					break;
				case "call":
					if (!bond || !bond.ok || !CODE.test(str("room"))) said = "nobody";
					else if (!this.may("call", p.id)) said = "often";
					else { this.sql.exec("INSERT OR REPLACE INTO calls VALUES (?, ?, ?, ?)", p.id, q.id, str("room"), t); said = "called"; }
					break;
				case "look":
					if (q && (q.id === p.id || bond && bond.ok)) pic = this.one("SELECT id, data FROM pics WHERE player = ?", q.id);
					break;
				case "heard":
					if (q) this.sql.exec("DELETE FROM calls WHERE a = ? AND b = ?", q.id, p.id);
			}
		}
		const rows = this.sql.exec(`SELECT players.nick, players.seen, pals.ok, pals.a = ?1 AS mine, live.at, live.face, live.level, live.doing FROM pals
			JOIN players ON players.id = CASE WHEN pals.a = ?1 THEN pals.b ELSE pals.a END LEFT JOIN live ON live.player = players.id WHERE pals.a = ?1 OR pals.b = ?1 LIMIT 300`, p.id).toArray();
		const face = (r) => ({ nick: r.nick, face: r.face || "hero", level: r.level || 1 });
		return {
			said, pic,
			list: rows.filter((r) => r.ok).map((r) => ({ ...face(r), ago: Math.max(0, t - Math.max(r.seen, r.at || 0)), doing: r.at && t - r.at < AWAKE ? r.doing : "" })),
			asks: rows.filter((r) => !r.ok && !r.mine).map(face),
			sent: rows.filter((r) => !r.ok && r.mine).map((r) => r.nick),
			calls: this.sql.exec("SELECT players.nick, calls.room, live.face FROM calls JOIN players ON players.id = calls.a LEFT JOIN live ON live.player = calls.a WHERE calls.b = ? AND calls.at > ?", p.id, t - CALL).toArray(),
		};
	}

	/** [status, answer] for a request of the page. */
	async ask(what, body, token, ip) {
		const str = (k) => (typeof body[k] === "string" ? body[k] : "");
		const from = await sha("ip" + ip);                // the address itself is not written down
		if (what === "join") {
			const nick = str("nick").normalize("NFKC").trim().replace(/ +/g, " "), mail = str("mail").trim().toLowerCase(), pass = str("pass");
			if (!NICK.test(nick)) return [400, { error: "nick" }];
			if (!MAIL.test(mail)) return [400, { error: "mail" }];
			if (pass.length < 8 || pass.length > 128) return [400, { error: "pass" }];
			if (!this.may("join", from)) return [429, { error: "often" }];
			const taken = () => (this.one("SELECT 1 FROM players WHERE nick_key = ?", nick.toLowerCase()) ? "nick_taken" : this.one("SELECT 1 FROM players WHERE mail = ?", mail) ? "mail_taken" : "");
			if (taken()) return [409, { error: taken() }];
			const salt = dice(16), id = dice(12), hash = await mix(pass, salt, ROUNDS);
			if (taken()) return [409, { error: taken() }];        // someone was quicker while the hash was counted
			this.sql.exec("INSERT INTO players (id, nick, nick_key, mail, salt, hash, rounds, made, seen) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", id, nick, nick.toLowerCase(), mail, salt, hash, ROUNDS, now(), now());
			return [200, { token: await this.open(id), ...this.card(this.one("SELECT * FROM players WHERE id = ?", id)) }];
		}
		if (what === "in") {
			const who = str("who").normalize("NFKC").trim().replace(/ +/g, " ").toLowerCase(), pass = str("pass");
			if (!who || !pass || who.length > 250 || pass.length > 128) return [401, { error: "wrong" }];
			if (!this.may("ip", from) || !this.may("login", await sha(who))) return [429, { error: "often" }];
			const p = this.one(who.includes("@") ? "SELECT * FROM players WHERE mail = ?" : "SELECT * FROM players WHERE nick_key = ?", who);
			const hash = await mix(pass, p ? p.salt : "nobody", p ? p.rounds : ROUNDS);      // as slow when there is no such player
			if (!p || !same(hash, p.hash)) return [401, { error: "wrong" }];
			this.sql.exec("DELETE FROM tries WHERE who = ?", "login:" + (await sha(who)));
			this.sql.exec("UPDATE players SET seen = ? WHERE id = ?", now(), p.id);
			return [200, { token: await this.open(p.id), ...this.card(p) }];
		}
		const key = await sha(token);
		const p = this.one("SELECT players.*, sessions.until FROM sessions JOIN players ON players.id = sessions.player WHERE key = ? AND until > ?", key, now());
		if (!p) return [401, { error: "session" }];
		if (what === "me") {
			this.sql.exec("UPDATE sessions SET until = ? WHERE key = ?", now() + SESSION, key);
			this.sql.exec("UPDATE players SET seen = ? WHERE id = ?", now(), p.id);
			return [200, this.card(p)];
		}
		if (what === "save") {
			const save = str("save");
			if (!save || save.length > SAVE_MAX) return [400, { error: "save" }];
			if (body.rev !== p.rev) return [409, { error: "old", ...this.card(p) }];     // another phone has saved since
			this.sql.exec("UPDATE players SET save = ?, rev = rev + 1, seen = ? WHERE id = ?", save, now(), p.id);
			return [200, { rev: p.rev + 1 }];
		}
		if (what === "top") {
			if (!this.may("top", p.id)) return [429, { error: "often" }];
			return [200, this.top(p, body)];
		}
		if (what === "pals") return [200, this.pals(p, body)];
		if (what === "out") {
			this.sql.exec("DELETE FROM sessions WHERE key = ?", key);
			return [200, {}];
		}
		if (!this.may("login", p.id)) return [429, { error: "often" }];                 // the rest asks for the password again
		if (!same(await mix(str("pass").slice(0, 128), p.salt, p.rounds), p.hash)) return [403, { error: "wrong" }];
		if (what === "pass") {
			const fresh = str("fresh");
			if (fresh.length < 8 || fresh.length > 128) return [400, { error: "pass" }];
			const salt = dice(16), hash = await mix(fresh, salt, ROUNDS);
			this.sql.exec("UPDATE players SET salt = ?, hash = ?, rounds = ? WHERE id = ?", salt, hash, ROUNDS, p.id);
			this.sql.exec("DELETE FROM sessions WHERE player = ? AND key <> ?", p.id, key);   // every other phone has to sign in again
			return [200, {}];
		}
		this.sql.exec("DELETE FROM sessions WHERE player = ?", p.id);                    // forget
		this.sql.exec("DELETE FROM best WHERE player = ?", p.id);
		this.sql.exec("DELETE FROM pals WHERE a = ? OR b = ?", p.id, p.id);
		this.sql.exec("DELETE FROM calls WHERE a = ? OR b = ?", p.id, p.id);
		this.sql.exec("DELETE FROM live WHERE player = ?", p.id);
		this.sql.exec("DELETE FROM pics WHERE player = ?", p.id);
		this.sql.exec("DELETE FROM players WHERE id = ?", p.id);
		return [200, {}];
	}
}
