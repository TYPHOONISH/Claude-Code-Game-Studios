// Vesperrot: serves the game files, keeps the players' accounts with their progress, and joins two players in a room.
// The room only passes messages between them, the fight itself is counted on the phones (src/coop.gd).
import { DurableObject } from "cloudflare:workers";

const CODE = /^\d{5,6}$/;                            // five digits for friends, six for two who were brought together
const KEY = /^[0-9a-f]{8,40}$/;
const KEEP = 25000;                                   // ms a broken line keeps its seat in a room for two
const KEEP_ALONE = 240000;                            // the same while nobody has come yet: he is in another app, sending the link
const ASLEEP = 14000;                                 // ms without a sign of life of one who looks for a partner
const MAX = 24000;                                    // the longest message, characters
const ASKS = ["join", "in", "me", "save", "top", "out", "pass", "forget"];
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
		if (url.pathname.startsWith("/api/")) return open(request.headers.get("Origin"), await api(request, env, url));
		return env.ASSETS.fetch(request);
	},
};

/**
 * A room for two. A line that breaks by itself keeps its seat for a while: whoever comes back with the same key sits
 * down again and the other one only waits; "bye" gives the seat up at once. The room named "find" brings two strangers
 * together: both get the number of a room of their own.
 */
export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.rate = new Map();
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	/** What is written on a line: {key, host, pair, at, left}. */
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
		const met = (await this.ctx.storage.get("met")) === true;
		const here = this.seated();
		const old = key && here.find((w) => this.who(w).key === key);
		const kept = key && held.find((h) => h.key === key);
		if (old || kept) {                                // back again; the old line may not know yet that it is dead
			const host = (old ? this.who(old) : kept).host;
			if (old) {
				this.mark(old, { left: true });
				try { old.close(4002, "again"); } catch {}
			}
			await this.hold(held.filter((h) => h.key !== key));
			const other = here.find((w) => w !== old);
			const answer = this.sit(pair, { key, host });
			this.send(pair[1], { sys: "in", host, back: true, met });
			if (other && met) for (const w of [other, pair[1]]) this.send(w, { sys: "back" });
			else if (other) await this.both(other, pair[1]);
			return answer;
		}
		const host = ask.get("make") === "1", friendly = ask.get("pair") === "1";
		const many = here.length + held.length;
		if (host && many && !friendly) return this.refuse(pair, "taken");
		if (!host && !many && !friendly) return this.refuse(pair, "none");
		if (many > 1) return this.refuse(pair, "full");
		const answer = this.sit(pair, { key, host });
		this.send(pair[1], { sys: "in", host });
		if (here.length) await this.both(here[0], pair[1]);
		return answer;
	}

	async both(a, b) {
		await this.ctx.storage.put("met", true);
		for (const w of [a, b]) this.send(w, { sys: "both" });
	}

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
		const code = String(100000 + crypto.getRandomValues(new Uint32Array(1))[0] % 900000);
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
		if (!card.key || card.host === undefined) return this.gone(ws);
		this.mark(ws, { left: true });
		const met = (await this.ctx.storage.get("met")) === true;
		const held = (await this.held()).filter((h) => h.key !== card.key);
		await this.hold([...held, { key: card.key, host: card.host, until: Date.now() + (met ? KEEP : KEEP_ALONE) }]);
		for (const w of this.seated()) if (w !== ws && met) this.send(w, { sys: "lost" });
	}

	/** Left for good. */
	async gone(ws) {
		this.rate.delete(ws);
		if (this.who(ws).left) return;
		this.mark(ws, { left: true });
		await this.empty(ws);
	}

	/** A seat is free again: whoever still sits hears of it. */
	async empty(but) {
		const left = this.seated().filter((w) => w !== but);
		await this.ctx.storage.delete("met");
		for (const w of left) this.send(w, { sys: "gone" });
	}

	/** Those who were waited for in vain. */
	async alarm() {
		const all = (await this.ctx.storage.get("held")) || [];
		const still = all.filter((h) => h.until > Date.now());
		await this.hold(still);
		if (still.length < all.length) await this.empty(null);
	}
}

const NICK = /^[\p{L}\p{N}](?:[\p{L}\p{N}_.\- ]{1,14})[\p{L}\p{N}]$/u;    // 3 to 16 letters and digits
const MAIL = /^[^\s@<>"']{1,64}@[^\s@<>"']{1,180}\.[^\s@<>"'.]{2,24}$/;
const ROUNDS = 3;                                     // times 100000, the most one call of PBKDF2 may take here
const SESSION = 180 * 86400;                          // s a phone stays signed in without being used
const SAVE_MAX = 200000;
const TRIES = { login: [8, 900], ip: [40, 900], join: [10, 3600], top: [60, 600] };    // [how many, in how many seconds]

/** The tables of the best: the most a number can honestly be, and whether it starts anew every Monday (UTC). */
const BOARDS = { wave: { most: 400, weekly: true }, timed: { most: 1500, weekly: true }, tower: { most: 2000, weekly: false } };
const ROWS = 10;
const KEEP_WEEKS = 3;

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
		this.sql.exec("DELETE FROM players WHERE id = ?", p.id);
		return [200, {}];
	}
}
