#!/usr/bin/env python3
"""Build the CrazyGames edition out of a copy of the game; the game itself is not touched.

What differs is in portal/crazygames/: edits.py (changes in the copy), portal.gd and portal.js (adverts, saves, loading).
The game is cut in two: what a new player needs until the end of the first fight, and the rest, fetched meanwhile.
Usage: python3 tools/pack_crazygames.py   (needs what tools/pack_web.py needs, and xvfb-run)
Output: build/crazygames/ (the files) and build/vesperrot-crazygames.zip
"""
import glob, gzip, hashlib, io, json, multiprocessing, os, re, shutil, subprocess, sys, zipfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
here = os.path.join(root, "portal", "crazygames")
copy = os.path.join(root, "build", "crazygames_copy")
out = os.path.join(root, "build", "crazygames")
sys.path[:0] = [here, os.path.dirname(os.path.abspath(__file__))]
sys.dont_write_bytecode = True
import edits, loader_page
QUALITY = 0.45                      # of the pictures; the game's own are 0.7 to 0.9
START_MAX, ALL_MAX = 20e6, 250e6    # bytes, the site's limits: what is loaded before the first fight (for its front page on phones) and all


def lighter(job):
    """The same picture with fewer steps of transparency: packed, that takes up to a third less. (source, copy, steps)"""
    import numpy as np
    from PIL import Image
    src, to, steps = job
    im = Image.open(src)
    if "A" in im.getbands() or "transparency" in im.info:
        a = np.array(im.convert("RGBA"))
        q = 255.0 / steps
        a[..., 3] = np.round(np.round(a[..., 3] / q) * q)
        if steps < 20:
            a[a[..., 3] == 0] = 0
        im = Image.fromarray(a)
        b = io.BytesIO()
        im.save(b, "PNG", compress_level=1) if to.endswith(".png") else im.save(b, "WEBP", lossless=True, quality=20, method=1, exact=True)
        data = b.getvalue()
    else:
        data = open(src, "rb").read()
    open(to, "wb").write(data)


def godot(*args, before=(), secs=280):
    return subprocess.run([*before, "godot", "--path", copy, *args], capture_output=True, text=True, timeout=secs)


# ---- the copy: sources anew, the imported pictures of the last build stay when their settings are the same
os.makedirs(copy, exist_ok=True)
open(os.path.join(root, "build", ".gdignore"), "a").close()
stamps_at = os.path.join(root, "build", "crazygames_stamps.json")
stamps = json.load(open(stamps_at)) if os.path.exists(stamps_at) else {}
pictures = []
for part in ("src", "assets"):
    keep = {}
    dst = os.path.join(copy, part)
    for f in glob.glob(os.path.join(root, part, "**", "*"), recursive=True):
        if os.path.isdir(f) or "/cast/toy/" in f or "/sprites/mutants/" in f or f.endswith("cast_toy.json") \
                or re.search(r"/enemies/\w+_(bits|torn)\.png", f):        # gore of the 18+ mode, which this edition has not
            continue
        rel = os.path.relpath(f, root)
        to = os.path.join(copy, rel)
        keep[to] = 1
        data = open(f, "rb").read()
        if rel.endswith(".import"):
            t = data.decode()
            if "compress/mode=" in t and "/backgrounds/live/" not in rel:
                t = re.sub(r"compress/mode=\d", "compress/mode=1", t)
                t = re.sub(r"compress/lossy_quality=[\d.]+", "compress/lossy_quality=%s" % QUALITY, t)
            for spare in ("ensure_tangents", "generate_lods", "create_shadow_meshes"):      # the guns of the showroom do without
                t = t.replace("meshes/%s=true" % spare, "meshes/%s=false" % spare)
            data = t.encode()
        elif rel in edits.EDITS:
            t = data.decode()
            for old, new in edits.EDITS[rel]:
                if t.count(old) != 1:
                    sys.exit("%s has changed, this edit does not fit any more: %s" % (rel, old[:90]))
                t = t.replace(old, new)
            data = t.encode()
        elif rel == "assets/data/meta.json":
            data = json.dumps(edits.meta(json.loads(data)), ensure_ascii=False).encode()
        elif rel == "assets/data/en.json":
            data = json.dumps({**json.loads(data), **edits.PHRASES}, ensure_ascii=False).encode()
        if rel.startswith("assets/data/") and rel.endswith(".json"):
            data = json.dumps(json.loads(data), ensure_ascii=False, separators=(",", ":")).encode()
        os.makedirs(os.path.dirname(to), exist_ok=True)
        if rel.endswith((".png", ".webp")) and rel.startswith(("assets/sprites", "assets/world", "assets/ui")):
            stamp = hashlib.md5(data).hexdigest()
            if stamps.get(rel) != stamp or not os.path.exists(to):
                pictures.append((f, to, 31 if "/world/" in rel else 15))
                stamps[rel] = stamp
            continue
        if not os.path.exists(to) or open(to, "rb").read() != data:
            open(to, "wb").write(data)
    for f in glob.glob(os.path.join(dst, "**", "*"), recursive=True):
        if os.path.isfile(f) and f not in keep and not f.endswith(".uid"):
            os.remove(f)
with multiprocessing.Pool() as pool:
    pool.map(lighter, pictures)
json.dump(stamps, open(stamps_at, "w"))
for name in ("portal.gd", "account.gd"):
    shutil.copy(os.path.join(here, name), os.path.join(copy, "src", name))
shutil.copy(os.path.join(here, "first_run.gd"), copy)
shutil.copy(os.path.join(root, "project.godot"), copy)
godot("--headless", "--import")

# ---- which files the first fight needs
seen = godot("--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3", "--resolution", "640x360", "--time-scale", "6", "--verbose",
             "-s", "first_run.gd", "--", "--first", before=("xvfb-run", "-a", "-s", "-screen 0 1280x720x24"))
log = seen.stdout + seen.stderr
if re.search(r"SCRIPT ERROR|Parse Error", log) or "FIRST MISSION WON" not in log:
    sys.exit("the first run failed:\n" + "\n".join(l for l in log.split("\n") if re.search("ERROR|Error|at:", l))[:3000])
used = set(re.findall(r"Loading resource: res://(assets/\S+)", log))
every = [os.path.relpath(f[:-7], copy) for f in glob.glob(os.path.join(copy, "assets", "**", "*.import"), recursive=True)]
LUCK = ("assets/sprites/props/", "assets/ui/load/")   # what falls out of the enemies is up to the dice; how long the loading ring shows, to the machine
later = sorted(f for f in every if f not in used and not f.startswith(LUCK))
if len(used) < 100 or len(later) < 100:
    sys.exit("the first run named %d files, %d are left: that cannot be right" % (len(used), len(later)))

# ---- two packs
PRESET = """[preset.%d]
name="%s"
platform="Web"
runnable=true
export_filter="%s"
%sinclude_filter="%s"
exclude_filter="%s"
export_path=""
[preset.%d.options]
variant/thread_support=false
"""
open(os.path.join(copy, "export_presets.cfg"), "w").write(
    PRESET % (0, "Start", "all_resources", "", "", ",".join(["first_run.gd"] + later), 0)
    + PRESET % (1, "More", "resources", "export_files=PackedStringArray(%s)\n" % ", ".join('"res://%s"' % f for f in later), "", "", 1))
shutil.rmtree(out, ignore_errors=True)
os.makedirs(out)
for args, made in ((("--export-release", "Start", os.path.join(out, "index.html")), "index.wasm"),
                   (("--export-pack", "More", os.path.join(out, "more.pck")), "more.pck")):
    r = godot("--headless", *args)
    if r.returncode != 0 or not os.path.exists(os.path.join(out, made)):
        sys.exit("export failed:\n" + r.stdout[-1500:] + r.stderr[-1500:])
os.rename(os.path.join(out, "more.pck"), os.path.join(out, "more.bin"))
wasm = os.path.join(out, "index.wasm")
open(os.path.join(out, "engine.bin"), "wb").write(gzip.compress(open(wasm, "rb").read(), 9, mtime=0))
os.remove(wasm)
for f in glob.glob(os.path.join(out, "*.import")) + [os.path.join(out, n) for n in ("index.icon.png", "index.apple-touch-icon.png", "index.png")]:
    os.path.exists(f) and os.remove(f)

# ---- the page
page = open(os.path.join(out, "index.html"), encoding="utf-8").read()


def swap(text, old, new):
    if text.count(old) != 1:
        sys.exit("the page has changed: " + old[:80])
    return text.replace(old, new)


head = """<script src="https://sdk.crazygames.com/crazygames-sdk-v3.js"></script>
<style>html,body{position:fixed;inset:0;width:100%;height:100%;overscroll-behavior:none;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}#canvas{touch-action:none}</style>
"""
body = """<script>
(function () {
  const real = window.fetch.bind(window);                      // the engine travels zipped
  window.fetch = async (url, how) => {
    const u = typeof url === 'string' ? url : (url && url.url) || '';
    if (!/index\\.wasm(\\?.*)?$/.test(u)) return real(url, how);
    const r = await real('engine.bin');
    return new Response(r.body.pipeThrough(new DecompressionStream('gzip')), { status: r.status, headers: { 'Content-Type': 'application/wasm' } });
  };
  window.__MORE_SIZE = %d;
})();
</script>
<script src="portal.js"></script>
<script src="index.js"></script>""" % os.path.getsize(os.path.join(out, "more.bin"))
page = loader_page.dress(page, loader_page.picture())
page = re.sub(r'\s*<link id="-gd-engine-icon".*?>|\s*<link rel="(?:icon|apple-touch-icon)".*?>', "", page)
page = swap(page, "</head>", head + "</head>")
page = swap(page, '<script src="index.js"></script>', body)
page = swap(page, "engine.startGame({", "window.__portal.prepare(engine).then(() => engine.startGame({")
page = swap(page, """		}).then(() => {
			setStatusMode('hidden');""", """		})).then(() => {
			setStatusMode('hidden');""")
open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(page)
shutil.copy(os.path.join(here, "portal.js"), out)

# ---- the archive and the site's limits
total, start = 0, 0
with zipfile.ZipFile(os.path.join(root, "build", "vesperrot-crazygames.zip"), "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(os.listdir(out)):
        size = os.path.getsize(os.path.join(out, f))
        total += size
        start += size if f != "more.bin" else 0
        z.write(os.path.join(out, f), f)
        print("%9d  %s" % (size, f))
print("start %.1f MB, all %.1f MB, %d files for the start, %d for later" % (start / 1e6, total / 1e6, len(used), len(later)))
if start > START_MAX or total > ALL_MAX:
    sys.exit("too big for the site: the start may be %d MB, all %d MB" % (START_MAX / 1e6, ALL_MAX / 1e6))
