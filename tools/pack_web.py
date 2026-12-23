#!/usr/bin/env python3
"""Export the Godot project to the web and pack it for the artifact page host.

The host serves only some file types and caps a file at 32 MiB, so the game's wasm (gzipped) and
pck travel inside .js files as base64 and fetch() for them is answered from there.
Usage: python3 tools/pack_web.py   (needs `godot` on PATH and the 4.7.2 web export templates)
Output: build/web/ (ready to publish as the page's files)
"""
import base64, gzip, os, re, subprocess, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(root, "build", "web")
os.makedirs(out, exist_ok=True)
subprocess.run(["godot", "--headless", "--path", root, "--import"], check=False, capture_output=True)
r = subprocess.run(["godot", "--headless", "--path", root, "--export-release", "Web", "build/web/index.html"],
                   capture_output=True, text=True)
if r.returncode != 0 or not os.path.exists(os.path.join(out, "index.wasm")):
    sys.exit("export failed:\n" + r.stdout[-1500:] + r.stderr[-1500:])
b64 = lambda b: base64.b64encode(b).decode()
wasm = open(os.path.join(out, "index.wasm"), "rb").read()
pck = open(os.path.join(out, "index.pck"), "rb").read()
open(os.path.join(out, "data_wasm.js"), "w").write('window.__GD_WASM_GZ="%s";' % b64(gzip.compress(wasm, 9)))
whole = b64(pck)                                       # in two files, each under the cap
half = len(whole) // 8 * 4                             # a cut at 4 characters keeps both halves valid base64
open(os.path.join(out, "data_pck.js"), "w").write('window.__GD_PCK=["%s"];' % whole[:half])
open(os.path.join(out, "data_pck2.js"), "w").write('window.__GD_PCK.push("%s");' % whole[half:])
os.remove(os.path.join(out, "index.wasm")); os.remove(os.path.join(out, "index.pck"))
page = open(os.path.join(out, "index.html"), encoding="utf-8").read()
patch = '''<meta name="claude:search" content="Vesperrot is a side-view run-and-gun zombie shooter built with Godot. Move left and right along one lane, auto-aim and shoot waves of mutants, keep a combo going. Playable on a phone with touch buttons or with a keyboard. 3D characters with thick black outlines under a red moon.">
<style>
body{overscroll-behavior:none;-webkit-user-select:none;user-select:none}
#rot{display:none;position:fixed;top:0;left:0;right:0;bottom:0;z-index:99;background:#12000a;color:#fff;font:600 24px sans-serif;align-items:center;justify-content:center;text-align:center;flex-direction:column;padding:24px}
@media (orientation:portrait){#rot{display:flex}}
</style>
<div id="rot"><div style="font-size:64px;margin-bottom:16px">&#8635;</div>Поверни телефон горизонтально<div style="font-size:16px;opacity:.6;margin-top:12px">Vesperrot играется в ландшафте</div></div>
<script src="data_wasm.js"></script>
<script src="data_pck.js"></script>
<script src="data_pck2.js"></script>
<script>
(function () {
  const realFetch = window.fetch.bind(window);
  const bytes = b64 => Uint8Array.from(atob(b64), c => c.charCodeAt(0));
  window.fetch = function (url, opts) {
    const u = typeof url === 'string' ? url : (url && url.url) || '';
    if (/index\\.wasm(\\?.*)?$/.test(u)) {
      const body = new Blob([bytes(window.__GD_WASM_GZ)]).stream().pipeThrough(new DecompressionStream('gzip'));
      return Promise.resolve(new Response(body, { status: 200, headers: { 'Content-Type': 'application/wasm' } }));
    }
    if (/index\\.pck(\\?.*)?$/.test(u)) {
      const b = new Blob(window.__GD_PCK.map(bytes));
      return Promise.resolve(new Response(b, { status: 200, headers: { 'Content-Type': 'application/octet-stream', 'Content-Length': String(b.size) } }));
    }
    return realFetch(url, opts);
  };
})();
</script>
'''
page = page.replace('<script src="index.js"></script>', patch + '<script src="index.js"></script>', 1)
open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(page)
for f in sorted(os.listdir(out)):
    print("%9d  %s" % (os.path.getsize(os.path.join(out, f)), f))
