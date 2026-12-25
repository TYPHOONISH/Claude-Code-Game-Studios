#!/usr/bin/env python3
"""Cuts the sheets of four illustrations (white lines between them) and the full pictures of menus.
usage: python3 tools/import_moments.py story    design/art/sources/st_<n>.webp -> assets/ui/story/s_<scene>.webp, packs.json "story"
       python3 tools/import_moments.py menus    ev1, ev2, bg_trail, bg_lobby -> assets/ui/events, trail.webp, lobby.webp
       python3 tools/import_moments.py modes    modes_1 (2 x 2), modes_2, modes_3 (3 x 2), modes_4 -> assets/world/thumb_m_<mode or event>.webp"""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_world import STUB

SRC = "design/art/sources/"
EVENTS = {"ev1": ["fire", "chest", "card", "doctor"], "ev2": ["vend", "train", "mirror", "kids"]}

MODES = {"rogue": (1, 0, 0), "tower": (1, 1, 0), "bosses": (1, 0, 1),        # sheet, column, row; the small ones: where the strip begins
         "daily": (2, 0, 0, 0.36), "gold": (2, 1, 0, 0.22), "timed": (2, 2, 0, 0.2), "escape": (2, 0, 1, 0.32), "escort": (2, 1, 1, 0.17), "defend": (2, 2, 1, 0.24),
         "dogs": (3, 0, 0, 0.26), "wedding": (3, 1, 0, 0.13), "parade": (3, 2, 0, 0.18), "army": (3, 0, 1, 0.26), "storm": (3, 1, 1, 0.24), "choir": (3, 2, 1, 0.14),
         "flood": (4, 0, 0, 0.2), "royale": (5, 0, 0)}


def modes():
    """The cards of the arena: a big one keeps its whole panel, a small one is a strip of it."""
    for name, (sheet, x, y, *strip) in MODES.items():
        path = SRC + "modes_%d.webp" % sheet
        if not os.path.exists(path):
            continue
        im = Image.open(path).convert("RGB")
        cols, rows = {1: (2, 2), 2: (3, 2), 3: (3, 2), 4: (1, 1), 5: (1, 1)}[sheet]
        w, h, e = im.width / cols, im.height / rows, 9 if sheet < 4 else 0
        im = im.crop((round(x * w) + e, round(y * h) + e, round((x + 1) * w) - e, round((y + 1) * h) - e))
        size = (690, 460)
        if strip:
            size = (480, 250)
            tall = im.width * size[1] / size[0]
            im = im.crop((0, round(strip[0] * im.height), im.width, round(strip[0] * im.height + tall)))
        save(im, "assets/world/thumb_m_%s.webp" % name, size)


def four(path):
    """The four pictures without the white line; the line is looked for near the middle."""
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(int).min(2)
    h, w = a.shape

    def line(m, n):
        lo, hi = int(n * 0.44), int(n * 0.56)
        at = [i for i in range(lo, hi) if m[i] > 215]
        return (min(at) - 4, max(at) + 5) if at else (n // 2 - 8, n // 2 + 8)
    x0, x1 = line(np.median(a, 0), w)
    y0, y1 = line(np.median(a, 1), h)
    e = 6
    return [im.crop(b) for b in ((e, e, x0, y0), (x1, e, w - e, y0), (e, y1, x0, h - e), (x1, y1, w - e, h - e))]


def save(im, path, size, quality=84, lossy=0.8):
    k = max(size[0] / im.width, size[1] / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - size[0]) // 2, int((im.height - size[1]) * 0.35)
    im.crop((x, y, x + size[0], y + size[1])).save(path, quality=quality, method=6)
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w").write(STUB % lossy)


def story():
    home = {i: c["act"] for c in json.load(open("assets/data/meta.json", encoding="utf-8"))["chapters"] for i in c["missions"]}
    after = {h["id"]: h.get("after") for h in json.load(open("assets/data/meta.json", encoding="utf-8"))["heroes"]}
    packs = json.load(open("assets/data/packs.json", encoding="utf-8"))
    parts = {}
    for sheet, scenes in json.load(open(SRC + "story_sheets.json")):
        if not os.path.exists(SRC + sheet + ".webp"):
            continue
        for scene, im in zip(scenes, four(SRC + sheet + ".webp")):
            save(im, "assets/ui/story/s_%s.webp" % scene, (800, 450))
            mission = after[scene[5:]] if scene.startswith("meet_") else scene.replace("after_", "")
            parts.setdefault("story%d" % home.get(mission, 1), []).append(scene)
    packs["story"] = dict(sorted(parts.items()))
    json.dump(packs, open("assets/data/packs.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print({k: len(v) for k, v in parts.items()})


def menus():
    os.makedirs("assets/ui/events", exist_ok=True)
    for sheet, names in EVENTS.items():
        for name, im in zip(names, four(SRC + sheet + ".webp")):
            save(im, "assets/ui/events/%s.webp" % name, (640, 400))
    for name in ("trail", "lobby"):
        save(Image.open(SRC + "bg_%s.webp" % name).convert("RGB"), "assets/ui/%s.webp" % name, (1440, 810))


if __name__ == "__main__":
    {"story": story, "menus": menus, "modes": modes}[sys.argv[1]]()
