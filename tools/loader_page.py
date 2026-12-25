"""Puts our own loading picture (src/web/loader.html) into an exported index.html, in place of the engine's logo and bar."""
import base64, io, json, os, re

from PIL import Image

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _inline(im, **how):
    b = io.BytesIO()
    im.save(b, "WEBP", **how)
    return "data:image/webp;base64," + base64.b64encode(b.getvalue()).decode()


def title():
    """The first picture of the game with its logo on it, as the game shows it (tools/make_title_logo.py keeps them apart)."""
    ui, at = os.path.join(root, "assets", "ui"), json.load(open(os.path.join(root, "assets", "data", "living.json"), encoding="utf-8"))["title"]["scene"]
    back, logo = Image.open(os.path.join(ui, "title.jpg")).convert("RGB"), Image.open(os.path.join(ui, "title_logo.webp"))
    logo = logo.resize((round(logo.width / at["fine"]), round(logo.height / at["fine"])), Image.LANCZOS)
    back.paste(logo, tuple(at["logo"]), logo)
    return back


def picture():
    """The loader with its pictures inside, so it is up before anything else has come."""
    ring = json.load(open(os.path.join(root, "assets", "data", "loader.json"), encoding="utf-8"))

    def painted(name, px):
        w, h = ring.get(name, [0, 0, 1, 1])[2:]
        return _inline(Image.open(os.path.join(root, "assets", "ui", "load", name + ".webp")).resize((px, int(px * h / w)), Image.LANCZOS), quality=84)

    back = title()
    put = {"BACK": _inline(back.resize((640, round(640 * back.height / back.width)), Image.LANCZOS), quality=45),
           "RING": painted("ring", 480), "UPPER": painted("skull", 230), "LOWER": painted("jaw", 230),
           "R": "%.2f" % (ring["radius"] * 200), "BAND": "%.2f" % (ring["band"] * 200)}
    for letter, part in (("U", "skull"), ("J", "jaw")):
        for i, side in enumerate(("L", "T", "W")):
            put[letter + side] = "%.2f%%" % (ring[part][i] * 100)
    html = open(os.path.join(root, "src", "web", "loader.html"), encoding="utf-8").read()
    for name, to in put.items():
        html = html.replace("%" + name + "%", to)
    return html


def dress(page, html):
    """The page with the loader in it; stops when the engine's page is not the one we know."""
    was = re.findall(r'<div id="status">.*?</div>\s*</div>', page, re.S)
    if len(was) != 1 or page.count("statusOverlay.remove();") != 1:
        raise SystemExit("index.html has changed, the loading picture does not fit")
    return page.replace(was[0], html).replace("statusOverlay.remove();", "").replace("setStatusMode('notice');", "window.__failed(); setStatusMode('notice');")
