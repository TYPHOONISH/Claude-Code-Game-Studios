#!/usr/bin/env python3
"""Export the Godot project to the web and pack it for the artifact page host.

The host serves only some file types and caps a file at 32 MiB, so the game's wasm (gzipped) and
pck travel inside .js files as base64 and fetch() for them is answered from there. The game's own site gets them
as plain pieces instead: a quarter less to download, and no copy of the game stays in the phone's memory as text.
Usage: python3 tools/pack_web.py   (needs `godot` on PATH and the 4.7.2 web export templates)
Output: build/web/ (ready to publish as the page's files) and build/site/ (for the Cloudflare worker)
"""
import base64, glob, gzip, hashlib, json, os, re, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import loader_page

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(root, "build", "web")
os.makedirs(out, exist_ok=True)
subprocess.run(["godot", "--headless", "--path", root, "--import"], check=False, capture_output=True)
# what is downloaded later: the places of acts II to IV and the costumes, a pack for each (src/packs.gd)
later = {}
told = json.load(open(os.path.join(root, "assets", "data", "packs.json"), encoding="utf-8"))
for key, places in told["acts"].items():
    later[key] = [f for p in places for f in sorted(glob.glob(os.path.join(root, "assets", "world", p + "_*.webp")))]
for key, wagon in told["trains"].items():
    later[key].append(os.path.join(root, "assets", "world", wagon + ".webp"))
for key, kinds in told["foes"].items():
    later[key] = [f for k in kinds for f in sorted(glob.glob(os.path.join(root, "assets", "sprites", "cast", "enemies", k + "_*.webp")))]
for key, one in told["art"].items():
    later[key] = sorted(glob.glob(os.path.join(root, "assets", "sprites", os.path.dirname(one), "*.webp")))
for key, scenes in told.get("story", {}).items():
    later[key] = [os.path.join(root, "assets", "ui", "story", "s_%s.webp" % s) for s in scenes]
for look in told["looks"]:
    later["look_" + look] = sorted(glob.glob(os.path.join(root, "assets", "sprites", "cast", look, "*.png")))
# the crouching and crawling poses are worn in the royale only
later["royale"] += [f for f in sorted(glob.glob(os.path.join(root, "assets", "sprites", "cast", "*", "l[eo][aw]*.png"))) if os.path.basename(os.path.dirname(f)) not in told["looks"]]
later = {k: [os.path.relpath(f, root) for f in v] for k, v in later.items()}
presets = os.path.join(root, "export_presets.cfg")
plain_presets = open(presets, encoding="utf-8").read()
gone = ",".join(f for v in later.values() for f in v)
text = plain_presets.replace('exclude_filter="', 'exclude_filter="%s,' % gone, 1)
for n, (key, files) in enumerate(later.items()):
    if not files:
        sys.exit("nothing to put into " + key)
    text += """
[preset.%d]
name="%s"
platform="Web"
runnable=false
export_filter="resources"
export_files=PackedStringArray(%s)
include_filter=""
exclude_filter=""
export_path=""
[preset.%d.options]
variant/thread_support=false
""" % (n + 1, key, ", ".join('"res://%s"' % f for f in files), n + 1)
try:
    open(presets, "w", encoding="utf-8").write(text)
    r = subprocess.run(["godot", "--headless", "--path", root, "--export-release", "Web", "build/web/index.html"],
                       capture_output=True, text=True)
    for key in later:
        x = subprocess.run(["godot", "--headless", "--path", root, "--export-pack", key, "build/web/%s.pck" % key], capture_output=True, text=True)
        if x.returncode != 0 or not os.path.exists(os.path.join(out, key + ".pck")):
            sys.exit("export of %s failed:\n" % key + x.stdout[-1500:] + x.stderr[-1500:])
finally:
    open(presets, "w", encoding="utf-8").write(plain_presets)
if r.returncode != 0 or not os.path.exists(os.path.join(out, "index.wasm")):
    sys.exit("export failed:\n" + r.stdout[-1500:] + r.stderr[-1500:])
b64 = lambda b: base64.b64encode(b).decode()
wasm = open(os.path.join(out, "index.wasm"), "rb").read()
pck = open(os.path.join(out, "index.pck"), "rb").read()
packed = gzip.compress(wasm, 9, mtime=0)
open(os.path.join(out, "data_wasm.js"), "w").write('window.__GD_WASM_GZ="%s";' % b64(packed))
whole = b64(pck)
PARTS = 6                                              # Cloudflare takes no file above 25 MiB
part = len(whole) // (PARTS * 4) * 4 + 4               # a cut at 4 characters keeps every part valid base64
for k in range(PARTS):
    text = whole[k * part:(k + 1) * part]
    name = "data_pck%s.js" % ("" if k == 0 else k + 1)
    open(os.path.join(out, name), "w").write(('window.__GD_PCK=["%s"];' if k == 0 else 'window.__GD_PCK.push("%s");') % text)
    if len(text) > 25 << 20:
        sys.exit(name + " is above 25 MiB, raise PARTS")
for f in glob.glob(os.path.join(out, "data_*.js")):
    if f != os.path.join(out, "data_wasm.js") and not re.search(r"data_pck[2-%d]?\.js$" % PARTS, f):
        os.remove(f)
packs = {}
for key in later:
    packs[key] = open(os.path.join(out, key + ".pck"), "rb").read()
    os.remove(os.path.join(out, key + ".pck"))
    open(os.path.join(out, "data_%s.js" % key), "w").write('(window.__PACK=window.__PACK||{}).%s="%s";' % (key, b64(packs[key])))
    if len(packs[key]) > 23 << 20:
        sys.exit(key + " is too big for one file")
os.remove(os.path.join(out, "index.wasm")); os.remove(os.path.join(out, "index.pck"))
page = open(os.path.join(out, "index.html"), encoding="utf-8").read()
patch = '''<meta name="claude:search" content="Vesperrot is a side-view run-and-gun zombie shooter built with Godot. Move left and right along one lane, auto-aim and shoot waves of mutants, keep a combo going. Playable on a phone with touch buttons or with a keyboard. Cartoon characters with thick black outlines, a world map with story missions, cutscenes, a bestiary, heroes, skills and a shop.">
<style>
html,body{position:fixed;inset:0;width:100%;height:100%;overscroll-behavior:none;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}
#canvas{position:absolute;left:0;top:0;touch-action:none}
body.turned #canvas{transform-origin:0 0;left:100% !important;transform:rotate(90deg)}
#view{position:fixed;inset:0;visibility:hidden;pointer-events:none}
#inset{position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)}
</style>
<div id="view"></div><div id="inset"></div>
<script>
// The game fills the whole view. A phone held upright gets the picture turned by a quarter, so it always
// plays in landscape; index.js reads __turned for the canvas size and for the touches (see the patch below).
(function () {
  const phone = matchMedia('(pointer: coarse)').matches;
  // iPhones report an old innerWidth while they start and turn, and at times send no resize at all: the size is
  // measured on a real box, and every frame, so the picture can never stay lying on its side
  const box = document.getElementById('view');
  const turn = () => {
    const w = box.clientWidth || innerWidth, h = box.clientHeight || innerHeight, at = document.activeElement;
    if (window.__view && at && at.tagName === 'INPUT') return;      // the keyboard squeezes the view, the phone has not moved
    if (window.__view && window.__view.w === w && window.__view.h === h) return;
    window.__view = { w, h };
    window.__turned = phone && h > w;
    document.body.classList.toggle('turned', window.__turned);
  };
  turn();
  for (const e of ['resize', 'orientationchange', 'pageshow', 'focus']) addEventListener(e, turn);
  const watch = () => { turn(); requestAnimationFrame(watch); };
  watch();
  // the parts under the phone's bars, as fractions of the game's height: left, top, right, bottom of the game
  window.__insets = () => {
    const c = getComputedStyle(document.getElementById('inset'));
    const [t, r, b, l] = ['Top', 'Right', 'Bottom', 'Left'].map(n => parseFloat(c['padding' + n]) || 0);
    const h = window.__turned ? window.__view.w : window.__view.h;
    return (window.__turned ? [t, r, b, l] : [l, t, r, b]).map(v => (v / h).toFixed(4)).join(',');
  };
  const lock = () => { try { screen.orientation.lock('landscape').catch(() => {}); } catch (e) {} };
  const on = () => document.fullscreenElement || document.webkitFullscreenElement;
  const go = () => {
    const el = document.documentElement, f = el.requestFullscreen || el.webkitRequestFullscreen;
    if (!f) return 'no';
    try {
      const p = f.call(el, { navigationUI: 'hide' });
      if (p) p.then(lock, () => {}); else lock();
    } catch (e) { return 'no'; }
    return 'yes';
  };
  window.__full = () => {
    if (on()) { (document.exitFullscreen || document.webkitExitFullscreen).call(document); return 'off'; }
    return go();
  };
  let asked = false;                                  // the first touch on a phone asks by itself, once
  addEventListener('touchend', (e) => { if (!asked && phone && !(e.target.closest && e.target.closest('#gate'))) { asked = true; if (!on()) go(); } }, true);
})();
</script>
<script src="gate.js"></script>
%FILES%
<script>
(function () {
  const realFetch = window.fetch.bind(window);
  const answer = (body, type, size) => new Response(body, { status: 200, headers: Object.assign({ 'Content-Type': type }, size ? { 'Content-Length': String(size) } : {}) });
%LOADER%
  window.fetch = function (url, opts) {
    const u = typeof url === 'string' ? url : (url && url.url) || '';
    if (/index\\.wasm(\\?.*)?$/.test(u)) return wasm();
    if (/index\\.pck(\\?.*)?$/.test(u)) return pck();
    return realFetch(url, opts);
  };
  // what comes later (src/packs.gd): get() starts it, part() says how many % are here, 100 = in the engine's files
  const state = {}, sleep = ms => new Promise(go => setTimeout(go, ms));
  let line = Promise.resolve();                       // one at a time
%LATER%
  window.__packs = {
    part: k => state[k] | 0,
    get(k) {
      if (state[k] !== undefined) return;
      state[k] = 0;
      line = line.then(async () => {
        for (;;) {
          try { const b = await bring(k, n => { state[k] = Math.min(99, n | 0); }); window.__engine.copyToFS('/' + k + '.pck', b); state[k] = 100; return; }
          catch (e) { state[k] = 0; await sleep(3000); }
        }
      });
    }
  };
})();
</script>
'''
inside = '''  const bytes = b64 => Uint8Array.from(atob(b64), c => c.charCodeAt(0));
  const wasm = async () => {
    const z = bytes(window.__GD_WASM_GZ); window.__GD_WASM_GZ = '';      // the text is let go as soon as it is read
    return answer(new Blob([z]).stream().pipeThrough(new DecompressionStream('gzip')), 'application/wasm');
  };
  const pck = async () => {
    const list = window.__GD_PCK, parts = [];
    while (list.length) parts.push(new Blob([bytes(list.shift())]));
    const b = new Blob(parts);
    return answer(b, 'application/octet-stream', b.size);
  };'''
inside_later = '''  const bring = (k) => new Promise((yes, no) => {
    const s = document.createElement('script');
    s.src = 'data_' + k + '.js';
    s.onerror = () => { s.remove(); no(new Error(k)); };
    s.onload = () => { const t = window.__PACK[k]; delete window.__PACK[k]; s.remove(); yes(bytes(t).buffer); };
    document.head.appendChild(s);
  });'''
mark = hashlib.sha256(packed + pck).hexdigest()[:10]      # new files have new names: an old page never gets half of a new game
PIECE = 20 << 20
pieces = ["game.%s.%d.bin" % (mark, k) for k in range((len(pck) + PIECE - 1) // PIECE)]
plain = '''  const get = async (name) => {
    for (let k = 0; ; k++) {                          // a phone on the move loses the line: three more tries
      try { const r = await realFetch(name); if (r.ok) return r; throw new Error(name + ' ' + r.status); }
      catch (e) { if (k >= 3) throw e; await new Promise(go => setTimeout(go, 700 * (k + 1))); }
    }
  };
  const wasm = async () => answer((await get('%s')).body.pipeThrough(new DecompressionStream('gzip')), 'application/wasm');
  const names = %s, next = get(names[0]);
  const pck = async () => {
    let k = 0, from = (await next).body.getReader();
    return answer(new ReadableStream({
      async pull(to) {
        for (;;) {
          const { done, value } = await from.read();
          if (!done) return to.enqueue(value);
          if (++k >= names.length) return to.close();
          from = (await get(names[k])).body.getReader();
        }
      }
    }), 'application/octet-stream', %d);
  };''' % ("game.%s.wasm.bin" % mark, json.dumps(pieces), len(pck))
later_names = {k: ["pack.%s.%s.bin" % (k, hashlib.sha256(v).hexdigest()[:10]), len(v)] for k, v in packs.items()}
plain_later = '''  const LATER = %s;
  const bring = async (k, tell) => {
    const [name, all] = LATER[k], r = await get(name), got = new Uint8Array(all), from = r.body.getReader();
    for (let n = 0; ;) {
      const { done, value } = await from.read();
      if (done) { if (n !== all) throw new Error(name + ' is cut'); return got.buffer; }
      got.set(value, n); n += value.length; tell(n * 100 / all);
    }
  };''' % json.dumps(later_names)
if page.count("const engine = new Engine(GODOT_CONFIG);") != 1:
    sys.exit("index.html has changed, the engine is not found")
page = page.replace("const engine = new Engine(GODOT_CONFIG);", "const engine = window.__engine = new Engine(GODOT_CONFIG);")
page = page.replace('<script src="index.js"></script>', patch + '<script src="index.js"></script>', 1)
page = page.replace("user-scalable=no, initial-scale=1.0", "user-scalable=no, initial-scale=1.0, viewport-fit=cover", 1)
page = page.replace("<title>", """<meta name="mobile-web-app-capable" content="yes">
		<meta name="apple-mobile-web-app-capable" content="yes">
		<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
		<meta name="apple-mobile-web-app-title" content="Vesperrot">
		<meta name="theme-color" content="#0d0618">
		<link rel="manifest" href="app.webmanifest">
		<title>""", 1)
names = ["data_wasm.js"] + ["data_pck%s.js" % ("" if k == 0 else k + 1) for k in range(PARTS)]
site_page = page.replace("%FILES%\n", "").replace("%LOADER%", plain).replace("%LATER%", plain_later)
page = page.replace("%FILES%", "\n".join('<script src="%s"></script><script>window.__got=%.3f</script>' % (n, (k + 1) / len(names)) for k, n in enumerate(names))).replace("%LOADER%", inside).replace("%LATER%", inside_later)
open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(page)
# the door with the nick and the password (src/web), one file with its pictures inside: it is up before the game is loaded
from PIL import Image
import io
import shutil
def web(path, **how):
    b = io.BytesIO()
    Image.open(os.path.join(root, "assets", "ui", path)).save(b, "WEBP", **how)
    return "data:image/webp;base64," + b64(b.getvalue())
SITE = json.load(open(os.path.join(root, "assets", "data", "meta.json"), encoding="utf-8"))["coop"]["site"]
css = open(os.path.join(root, "src", "web", "gate.css"), encoding="utf-8").read()
for name, data in (("TITLE", loader_page._inline(loader_page.title(), quality=80)), ("PANEL", web("frames_art/panel.png", quality=88)),
                   ("GOLD", web("frames_art/gold.png", quality=88)), ("GREY", web("frames_art/grey.png", quality=88)),
                   ("FONT", "data:font/ttf;base64," + b64(open(os.path.join(root, "assets", "fonts", "RussoOne-Regular.ttf"), "rb").read()))):
    css = css.replace("%" + name + "%", data)
# our own loading picture in place of the engine's logo and bar, up before anything else has come
loader = loader_page.picture()
page, site_page = loader_page.dress(page, loader), loader_page.dress(site_page, loader)
open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(page)
gate = "(function(){var s=document.createElement('style');s.textContent=%s;document.head.appendChild(s)})();\n" % json.dumps(css, ensure_ascii=False)
open(os.path.join(out, "gate.js"), "w", encoding="utf-8").write(gate + open(os.path.join(root, "src", "web", "gate.js"), encoding="utf-8").read().replace("%SITE%", SITE))
shutil.copy(os.path.join(root, "src", "web", "privacy.html"), out)
# the picture on the phone's home screen, drawn for it (design/art/sources/app_icon.webp)
face = Image.open(os.path.join(root, "design", "art", "sources", "app_icon.webp")).convert("RGB")
for name, px in (("index.apple-touch-icon.png", 180), ("index.icon.png", 192), ("app_512.png", 512)):
    face.resize((px, px), Image.LANCZOS).quantize(255, dither=Image.Dither.NONE).save(os.path.join(out, name), optimize=True)
json.dump({"name": "Vesperrot", "short_name": "Vesperrot", "start_url": "./", "display": "fullscreen", "orientation": "landscape",
           "background_color": "#0d0618", "theme_color": "#0d0618", "lang": "ru",
           "icons": [{"src": "index.icon.png", "sizes": "192x192", "type": "image/png"},
                     {"src": "app_512.png", "sizes": "512x512", "type": "image/png", "purpose": "any maskable"}]},
          open(os.path.join(out, "app.webmanifest"), "w"))
engine = open(os.path.join(out, "index.js"), encoding="utf-8").read()
for old, new in (
    ("width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)",
     "const tw=window.__turned,vw=window.__view;width=Math.floor((tw?vw.h:vw.w)*scale);height=Math.floor((tw?vw.w:vw.h)*scale)"),
    ("getPixelRatio:function(){return GodotDisplayScreen.hidpi?window.devicePixelRatio||1:1}",   # src/quality.gd sets __lines
     "getPixelRatio:function(){const v=window.__view,r=window.devicePixelRatio||1;return GodotDisplayScreen.hidpi?Math.min(r,(window.__lines||1080)/Math.min(v.w,v.h)):1}"),
    ("const csw=`${Math.floor(width/scale)}px`;const csh=`${Math.floor(height/scale)}px`;",
     "const csw=`${Math.ceil(width/scale)}px`;const csh=`${Math.ceil(height/scale)}px`;"),
    ("computePosition:function(evt,rect){const canvas=GodotConfig.canvas;",
     "computePosition:function(evt,rect){const canvas=GodotConfig.canvas;if(window.__turned){return[(evt.clientY-rect.y)*canvas.width/rect.height,(rect.right-evt.clientX)*canvas.height/rect.width]}")):
    if engine.count(old) != 1:
        sys.exit("index.js has changed, the full-screen patch does not fit: " + old[:60])
    engine = engine.replace(old, new)
open(os.path.join(out, "index.js"), "w", encoding="utf-8").write(engine)
# the site: the same page with plain files
site = os.path.join(root, "build", "site")
os.makedirs(site, exist_ok=True)
for f in glob.glob(os.path.join(site, "data_*.js")) + glob.glob(os.path.join(site, "game.*.bin")) + glob.glob(os.path.join(site, "pack.*.bin")):
    os.remove(f)
for f in os.listdir(out):
    if not f.startswith("data_") and not f.endswith(".import"):
        shutil.copy(os.path.join(out, f), site)
open(os.path.join(site, "index.html"), "w", encoding="utf-8").write(site_page)
open(os.path.join(site, "game.%s.wasm.bin" % mark), "wb").write(packed)
for k, f in enumerate(pieces):
    open(os.path.join(site, f), "wb").write(pck[k * PIECE:(k + 1) * PIECE])
for key, (name, _size) in later_names.items():
    open(os.path.join(site, name), "wb").write(packs[key])
open(os.path.join(site, "_headers"), "w").write("".join("/%s.*\n  Cache-Control: public, max-age=31536000, immutable\n" % n for n in ("game", "pack")))
for f in sorted(os.listdir(out)):
    print("%9d  %s" % (os.path.getsize(os.path.join(out, f)), f))
