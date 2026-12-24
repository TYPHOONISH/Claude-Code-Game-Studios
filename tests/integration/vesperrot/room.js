// The rooms of the server without the game: node room.js ws://127.0.0.1:8790 [slow]   (slow: also waits until a kept seat is given up)
// Joining, passing on, a broken line that comes back, leaving, strangers brought together.
const at = process.argv[2], slow = process.argv[3] === "slow";
let bad = 0;
const check = (ok, what) => { if (!ok) bad++; console.log(ok ? "ok  " : "FAIL", what); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const key = () => [...crypto.getRandomValues(new Uint8Array(8))].map((x) => x.toString(16).padStart(2, "0")).join("");
function line(query) {
	const ws = new WebSocket(`${at}/ws?${query}`);
	const got = [];
	ws.onmessage = (m) => got.push(m.data === "pong" ? { pong: 1 } : JSON.parse(m.data));
	const saw = async (test, ms = 4000) => { for (let i = 0; i < ms / 25; i++) { const f = got.find(test); if (f) return f; await wait(25); } return null; };
	return { ws, got, saw, sys: (w, ms) => saw((m) => m.sys === w, ms), shut: () => ws.close() };
}
(async () => {
	const code = String(10000 + Math.floor(Math.random() * 89999)), a = key(), b = key();
	const lone = line(`code=${code}&key=${b}`);
	check(await lone.sys("none"), "no room, no entry");
	let host = line(`code=${code}&make=1&key=${a}`);
	const h1 = await host.sys("in");
	check(h1.seat === 0 && h1.lead === 0 && !h1.here.length, "a room is made, its maker leads");
	check(await line(`code=${code}&make=1&key=${key()}`).sys("taken"), "its number is taken");
	host.shut();                                       // the host is in the messenger, sending the link
	await wait(400);
	let guest = line(`code=${code}&key=${b}`);
	const g1 = await guest.sys("in");
	check(g1 && g1.seat === 1 && g1.away.join() === "0", "the friend comes while the host is away");
	host = line(`code=${code}&make=1&key=${a}`);
	const h2 = await host.sys("in");
	check(h2.back === true && h2.seat === 0 && h2.here.join() === "1", "the host sits down again and sees who is there");
	check((await guest.sys("back")).seat === 0, "the friend hears of it");
	const c = key(), third = line(`code=${code}&key=${c}`), g3 = await third.sys("in");
	check(g3 && g3.seat === 2 && g3.here.sort().join() === "0,1", "a third one sits down too");
	check((await host.sys("come")).seat === 2 && (await guest.sys("come")).seat === 2, "both hear that he came");
	check(await line(`code=${code}&key=${key()}`).sys("full"), "a fourth one finds no seat");
	host.ws.send(JSON.stringify({ f: 0, e: [["x", 1]] }));
	check(await guest.saw((m) => m.e && m.e[0][1] === 1) && await third.saw((m) => m.e && m.f === 0), "words are passed on to everybody");
	guest.shut();
	check((await host.sys("lost")).seat === 1 && (await third.sys("lost")).seat === 1, "they hear whose line broke");
	guest = line(`code=${code}&key=${b}`);
	const back = await guest.sys("in");
	check(back && back.back && back.seat === 1 && back.lead === 0, "he comes back to his seat");
	check((await host.sys("back")).seat === 1, "the others hear of it");
	const twin = line(`code=${code}&key=${b}`);           // the old line has not noticed yet that it is dead
	check((await twin.sys("in")).seat === 1, "a new line takes the place of the old one");
	host.got.length = 0;
	twin.ws.send(JSON.stringify({ f: 1, e: [["y", 2]] }));
	check(await host.saw((m) => m.e && m.e[0][0] === "y") && !host.got.some((m) => m.sys === "lost" || m.sys === "gone"), "and nobody was missed");
	host.ws.send("bye");
	const g4 = await twin.sys("gone"), g5 = await third.sys("gone");
	check(g4.seat === 0 && g4.lead === 1 && g5.lead === 1, "the leader says bye: the next seat leads");
	const next = line(`code=${code}&key=${key()}`);
	const n1 = await next.sys("in");
	check(n1.seat === 0 && n1.lead === 1, "the seat is free, the new one does not lead");
	if (slow) {
		next.shut();
		twin.got.length = 0;
		check(await twin.sys("lost") && !(await twin.sys("gone", 20000)), "a seat is kept for 20 s");
		check(await twin.sys("gone", 12000), "but not for ever");
	}
	const one = line(`find=1&key=${key()}`);
	check(await one.sys("seek"), "somebody looks for a partner");
	const two = line(`find=1&key=${key()}`);
	const m1 = await one.sys("meet"), m2 = await two.sys("meet");
	check(m1 && m2 && m1.code === m2.code && m1.make !== m2.make && /^\d{5}$/.test(m1.code), "two strangers get one room");
	const p2 = line(`code=${m2.code}&pair=1&key=${key()}`);                    // the guest may be the quicker one
	check(await p2.sys("in"), "the first one waits in it");
	const p1 = line(`code=${m1.code}&pair=1&make=1&key=${key()}`);
	check((await p1.sys("in")).here.join() === "0" && (await p2.sys("come")).seat === 1, "and they are together");
	const three = line(`find=1&key=${key()}`);
	check(await three.sys("seek"), "the next one waits for the next");
	console.log(bad ? `${bad} FAILED` : "all well");
	process.exit(bad ? 1 : 0);
})();
