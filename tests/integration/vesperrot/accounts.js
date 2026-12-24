// The accounts of the server from outside: node accounts.js <address>. Makes two throwaway players and deletes them.
const at = process.argv[2].replace(/\/$/, ""), tag = Math.random().toString(36).slice(2, 8);
let bad = 0, n = 0;
const ok = (c, what) => { n++; if (!c) { bad++; console.log("FAIL", what); } };
const ask = async (what, body = {}, token = "", head = {}) => {
	const r = await fetch(at + "/api/" + what, { method: "POST", headers: { "Content-Type": "application/json", Authorization: "Bearer " + token, ...head }, body: JSON.stringify(body) });
	return { status: r.status, ...(await r.json()) };
};
(async () => {
	const pass = "пароль-" + tag, nick = "Тест " + tag, mail = `Test.${tag}@example.com`;
	ok((await (await fetch(at + "/api/ping")).json()).game === "vesperrot", "ping");
	for (const [b, e] of [[{ nick: "ab", mail, pass }, "nick"], [{ nick: "<b>x</b>", mail, pass }, "nick"], [{ nick, mail: "nope", pass }, "mail"], [{ nick, mail, pass: "short" }, "pass"], [{ nick: 5 }, "nick"]])
		ok((await ask("join", b)).error === e, "join refuses a bad " + e);
	const t = Date.now(), a = await ask("join", { nick, mail, pass });
	console.log("join", a.status, Date.now() - t, "ms");
	ok(a.status === 200 && a.token.length === 64 && a.nick === nick && a.mail === mail.toLowerCase() && a.save === "" && a.rev === 0, "join");
	ok(a.admin === false, "a player is not the owner");
	if (process.argv[3]) {                                // the mail in ADMINS of a server run for the test
		const o = await ask("join", { nick: "О " + tag, mail: process.argv[3].toUpperCase(), pass });
		ok(o.admin === true && (await ask("me", {}, o.token)).admin === true, "the owner is known by the mail");
		ok((await ask("forget", { pass }, o.token)).status === 200, "forget the owner of the test");
	}
	ok(!("hash" in a) && !("salt" in a), "no hash leaves the server");
	ok((await ask("join", { nick: nick.toUpperCase(), mail: "x" + mail, pass })).error === "nick_taken", "a nick is one, whatever the case");
	ok((await ask("join", { nick: "Б " + tag, mail: mail.toUpperCase(), pass })).error === "mail_taken", "a mail is one");
	const race = await Promise.all([1, 2].map(() => ask("join", { nick: "Гонка " + tag, mail: `race.${tag}@example.com`, pass })));
	ok(race.map((r) => r.status).sort().join() === "200,409", "two at once: one gets the nick");
	ok((await ask("in", { who: mail, pass: "wrong-one" })).error === "wrong" && (await ask("in", { who: "нет такого", pass })).error === "wrong", "a wrong password and a stranger look the same");
	const b = await ask("in", { who: mail.toUpperCase(), pass }), c = await ask("in", { who: nick.toLowerCase(), pass });
	ok(b.status === 200 && c.status === 200 && b.id === a.id && b.token !== a.token, "in by mail and by nick");
	ok((await ask("me", {}, "f".repeat(64))).status === 401 && (await ask("save", { save: "x", rev: 0 })).status === 401, "no token, no entry");
	ok((await ask("save", { save: "[wallet]\ncoins=5", rev: 0 }, a.token)).rev === 1, "save");
	const old = await ask("save", { save: "older", rev: 0 }, b.token);
	ok(old.status === 409 && old.save.includes("coins=5") && old.rev === 1, "an old save is refused and the new one comes back");
	ok((await ask("me", {}, b.token)).save.includes("coins=5"), "another phone sees the save");
	ok((await ask("save", { save: "x".repeat(200001), rev: 1 }, a.token)).status === 400 && (await ask("save", { save: "x".repeat(300000), rev: 1 }, a.token)).status === 413, "a huge save is refused");
	ok((await ask("me", {}, a.token, { Origin: "https://evil.example" })).status === 403, "another page is refused");
	const itch = "https://html-classic.itch.zone", pre = await fetch(at + "/api/me", { method: "OPTIONS", headers: { Origin: itch, "Access-Control-Request-Method": "POST", "Access-Control-Request-Headers": "authorization,content-type" } });
	ok(pre.status === 204 && pre.headers.get("Access-Control-Allow-Origin") === itch && /Authorization/.test(pre.headers.get("Access-Control-Allow-Headers")), "the page on itch.io may ask");
	ok((await ask("me", {}, a.token, { Origin: itch })).nick === nick, "and gets an answer");
	for (const o of ["https://itch.zone.evil.example", "http://html.itch.zone", "https://evilitch.zone"]) ok((await ask("me", {}, a.token, { Origin: o })).status === 403, "not itch.io: " + o);
	// the tables of the best
	const week = Math.floor((Math.floor(Date.now() / 864e5) + 3) / 7), other = race.find((x) => x.status === 200);
	ok((await ask("top", {})).status === 401, "the tables are for those who are signed in");
	const t1 = await ask("top", { week, wave: 390, timed: 9, tower: 1990 }, a.token);
	ok(t1.status === 200 && t1.week === week && t1.boards.wave.n === 390 && t1.boards.wave.place >= 1 && t1.boards.tower.n === 1990, "results are taken");
	ok(t1.boards.wave.list.some((r) => r[0] === nick && r[1] === 390 && r[2] === 1), "and stand in the table");
	const t2 = await ask("top", { week, wave: 391, timed: 9, tower: 5 }, other.token);
	ok(t2.boards.wave.place < (await ask("top", { week, wave: 3 }, a.token)).boards.wave.place, "a better one stands higher, a worse one changes nothing");
	ok(t2.boards.timed.place === t1.boards.timed.place + 1, "of two equal ones the first stands higher");
	const t3 = await ask("top", { week: week - 5, wave: 399, timed: 1e9, tower: "9" }, a.token);
	ok(t3.boards.wave.n === 390 && t3.boards.timed.n === 9 && t3.boards.tower.n === 1990, "an old week and impossible numbers are not taken");
	ok((await ask("top", { week: week - 1, wave: 7 }, a.token)).last.wave >= 1, "a place of last week");
	ok(!JSON.stringify(t2).includes("@") && !JSON.stringify(t2).includes(a.id), "neither mail nor id of others is shown");
	ok((await ask("pass", { pass: "wrong", fresh: "new-pass-1" }, a.token)).status === 403, "a new password needs the old one");
	ok((await ask("pass", { pass, fresh: "new-pass-1" }, a.token)).status === 200, "new password");
	ok((await ask("me", {}, b.token)).status === 401 && (await ask("me", {}, a.token)).status === 200, "the other phones are signed out");
	ok((await ask("in", { who: mail, pass })).status === 401, "the old password is dead");
	let last; for (let i = 0; i < 9; i++) last = await ask("in", { who: "guess" + tag, pass: "guess-" + i });
	ok(last.status === 429, "guessing is stopped");
	await ask("out", {}, a.token);
	ok((await ask("me", {}, a.token)).status === 401, "out");
	const d = await ask("in", { who: mail, pass: "new-pass-1" });
	ok((await ask("forget", { pass: "new-pass-1" }, d.token)).status === 200 && (await ask("me", {}, d.token)).status === 401, "forget");
	const r = race.find((x) => x.status === 200);
	ok((await ask("forget", { pass }, r.token)).status === 200, "forget the second");
	ok((await ask("in", { who: mail, pass: "new-pass-1" })).status === 401, "nothing is left");
	console.log(n + " checks, " + bad + " failed"); process.exit(bad ? 1 : 0);
})();
