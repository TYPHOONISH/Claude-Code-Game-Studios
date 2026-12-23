# Room server of Vesperrot

One Cloudflare Worker (`vesperrot`) serves the web build and joins two phones in a room.
It passes messages on and stores nothing. Live at https://vesperrot.romabraslavsk.workers.dev

- **Local run:** copy `build/web` to `build/site` (without `*.import`), then
  `npx wrangler dev -c server/wrangler.jsonc --port 8790`
- **Release:** same copy, then `npx wrangler deploy -c server/wrangler.jsonc` from a machine with a Cloudflare login.
  No file may be above 25 MiB, `tools/pack_web.py` checks that.
- **Check:** `bash tests/integration/vesperrot/coop.sh ws://127.0.0.1:8790 <empty folder>`
