// Vesperrot: serves the game files, keeps the players' accounts with their progress, and joins two players in a room.
// The room only passes messages between them, the fight itself is counted on the phones (src/coop.gd).
import { DurableObject } from "cloudflare:workers";

const CODE = /^\d{5}$/;
const MAX = 24000;                                    // the longest message, characters
const ASKS = ["join", "in", "me", "save", "out", "pass", "forget"];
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
			const code = url.searchParams.get("code") || "";
			if (request.headers.get("Upgrade") !== "websocket" || !CODE.test(code)) return new Response("room?", { status: 400 });
			const origin = request.headers.get("Origin");
			if (origin && !welcome(origin, url.host)) return new Response("wrong page", { status: 403 });
			return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
		}
		if (url.pathname.startsWith("/api/")) return open(request.headers.get("Origin"), await api(request, env, url));
		return env.ASSETS.fetch(request);
	},
};

export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.rate = new Map();
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	seated() { return this.ctx.getWebSockets("in").filter((w) => w.readyState === 1); }

	async fetch(request) {
		const make = new URL(request.url).searchParams.get("make") === "1";
		const here = this.seated();
		const pair = new WebSocketPair();
		const why = make ? (here.length ? "taken" : "") : here.length === 0 ? "none" : here.length > 1 ? "full" : "";
		if (why) {                                        // the answer needs an open line, so it is opened and shut
			pair[1].accept();
			pair[1].send(JSON.stringify({ sys: why }));
			pair[1].close(4000, why);
			return new Response(null, { status: 101, webSocket: pair[0] });
		}
		this.ctx.acceptWebSocket(pair[1], ["in"]);
		pair[1].send(JSON.stringify({ sys: "in", host: make }));
		if (here.length) for (const w of [here[0], pair[1]]) w.send(JSON.stringify({ sys: "both" }));
		return new Response(null, { status: 101, webSocket: pair[0] });
	}

	webSocketMessage(ws, text) {
		const now = Math.floor(Date.now() / 1000);
		const r = this.rate.get(ws);
		const n = r && r.s === now ? r.n + 1 : 1;
		this.rate.set(ws, { s: now, n });
		if (typeof text !== "string" || text.length > MAX || n > PER_SECOND) return ws.close(4001, "too much");
		for (const w of this.seated()) if (w !== ws) w.send(text);
	}

	webSocketClose(ws) { this.gone(ws); }
	webSocketError(ws) { this.gone(ws); }

	gone(ws) {
		this.rate.delete(ws);
		try { ws.close(); } catch {}
		for (const w of this.seated()) if (w !== ws) w.send(JSON.stringify({ sys: "gone" }));
	}
}

const NICK = /^[\p{L}\p{N}](?:[\p{L}\p{N}_.\- ]{1,14})[\p{L}\p{N}]$/u;    // 3 to 16 letters and digits
const MAIL = /^[^\s@<>"']{1,64}@[^\s@<>"']{1,180}\.[^\s@<>"'.]{2,24}$/;
const ROUNDS = 3;                                     // times 100000, the most one call of PBKDF2 may take here
const SESSION = 180 * 86400;                          // s a phone stays signed in without being used
const SAVE_MAX = 200000;
const TRIES = { login: [8, 900], ip: [40, 900], join: [10, 3600] };    // [how many, in how many seconds]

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
		this.sql.exec("DELETE FROM players WHERE id = ?", p.id);
		return [200, {}];
	}
}
