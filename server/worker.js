// Vesperrot: serves the game files and joins two players in a room. The room only passes messages between them,
// the fight itself is counted on the phones (src/coop.gd). Nothing is stored.
import { DurableObject } from "cloudflare:workers";

const CODE = /^\d{5}$/;
const MAX = 24000;                                    // the longest message, characters
const PER_SECOND = 90;                                // a player who sends more is cut off

function home(origin, host) {
	try { return new URL(origin).host === host; } catch { return false; }
}

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname === "/ws") {
			const code = url.searchParams.get("code") || "";
			if (request.headers.get("Upgrade") !== "websocket" || !CODE.test(code)) return new Response("room?", { status: 400 });
			const origin = request.headers.get("Origin");
			if (origin && !home(origin, url.host)) return new Response("wrong page", { status: 403 });
			return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
		}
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
