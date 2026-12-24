# Server of Vesperrot

One Cloudflare Worker (`vesperrot`) serves the web build, keeps the accounts and joins up to three phones in a room.
The room passes messages on and stores nothing. Live at https://vesperrot.romabraslavsk.workers.dev

- **Local run:** copy `build/web` to `build/site` (without `*.import`), then
  `npx wrangler dev -c server/wrangler.jsonc --port 8790`
- **Release:** same copy, then `npx wrangler deploy -c server/wrangler.jsonc` from a machine with a Cloudflare login.
  No file may be above 25 MiB, `tools/pack_web.py` checks that.
- **Check:** `bash tests/integration/vesperrot/coop.sh ws://127.0.0.1:8790 <empty folder>`
- **Check of the accounts:** `node tests/integration/vesperrot/accounts.js http://127.0.0.1:8790`

## Accounts

The owner of the game is known by the secret `ADMINS` (a mail, or several with commas): `npx wrangler secret put ADMINS`.
They get the golden pass of every season and a million of coins and crystals at each start (`main.gd` `crown()`).
Whoever uploads the worker through the API has to pass `{"type": "inherit", "name": "ADMINS"}` in the bindings, or it is lost.
Its check: run the server with `--var ADMINS:boss@example.com`, then `node …/accounts.js <address> boss@example.com`.

One Durable Object `Players` holds a small SQLite database: nick, mail, a salted PBKDF2 hash of the password
(300 000 rounds, the password itself is never stored), the text of the save and its number `rev`.
Signed-in phones are kept as a hash of their token. The address of a visitor is kept as a hash for an hour, to count attempts.

`POST /api/<what>` with JSON: `join` {nick, mail, pass}, `in` {who, pass}, and with `Authorization: Bearer <token>`:
`me`, `save` {save, rev}, `pals` (below), `out`, `pass` {pass, fresh}, `forget` {pass}. A save with an old `rev` is refused (409)
and the newer one comes back. No letters are sent yet, so a mail is not confirmed and a lost password cannot be restored.
The page's side is `src/web/gate.js`, the game's side `src/account.gd`.

## Friends and lobbies

`pals` {face, level, doing: menu|lobby|fight, do?, who?, room?} says that the phone is awake and brings the friends with the
seconds since they were seen, who asks to be a friend, who was asked, and the invitations into a lobby. `do`: `add`, `yes`,
`no`, `drop`, `call` (into `room`), `heard`. Others are known by the nickname only; when somebody was seen is told to friends only.

A room has three seats; one leads (his phone moves the enemies). System words: `in` {seat, lead, here, away}, `come`, `lost`,
`back`, `gone` {seat, lead}, `taken`, `none`, `full`, `seek`, `meet` {code, make}.
