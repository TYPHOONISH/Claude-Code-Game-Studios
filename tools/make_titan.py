#!/usr/bin/env python3
"""Cuts the painted sheets of a titan of the boss hunt for src/titan_art.gd.

    python3 tools/make_titan.py butcher [stoker ...]

Sources: design/art/sources/titan_<id>_{head,torso,arm}.webp on flat magenta: three heads in a row (calm, open, hurt),
one torso without head and arms, four arms in a row (open, fist, flat, stump), each with the hand at the bottom.
Output: assets/sprites/titan/<id>_{head,torso,arm}.webp and the rectangles in assets/data/titan.json."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_hero import key, figures

SRC = "design/art/sources/titan_"
OUT = "assets/sprites/titan/"
DATA = "assets/data/titan.json"
WIDE = {"head": 1400, "torso": 1280, "arm": 1200}      # px of the finished sheets
# world units: how tall the calm head is, how wide the torso and where its top is, how wide the open hand's sheet cell is
SIZE = {"head": {"tall": 3.7}, "torso": {"wide": 12.6, "top": 4.0}, "arm": {"wide": 2.7, "wrist": 0.56}}
NAMES = {"head": ["calm", "open", "hurt"], "torso": ["all"], "arm": ["open", "fist", "flat", "stump"]}


def sheet(who, part, own):
    figs = figures(key(SRC + "%s_%s.webp" % (who, part)), len(NAMES[part]))
    k = min(1.0, WIDE[part] / sum(f.shape[1] + 4 for f in figs))
    ims = [Image.fromarray(f) for f in figs]
    ims = [im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS) for im in ims]
    out = Image.new("RGBA", (sum(im.width + 4 for im in ims), max(im.height for im in ims)))
    d = dict(SIZE[part], **own.get(part, {}))
    x = 0
    for name, im in zip(NAMES[part], ims):
        out.paste(im, (x, 0))
        d[name] = [x, 0, im.width, im.height]
        if part == "arm":                                  # where the hand begins, px from the top of the cell
            d[name].append(round(im.height * (d["wrist"] if name != "stump" else 0.8)))
        x += im.width + 4
    os.makedirs(OUT, exist_ok=True)
    out.save(OUT + "%s_%s.webp" % (who, part), quality=88, method=6)
    print("%-8s %-6s %s %s" % (who, part, out.size, os.path.getsize(OUT + "%s_%s.webp" % (who, part))))
    return d


if __name__ == "__main__":
    data = json.load(open(DATA)) if os.path.exists(DATA) else {}
    for who in sys.argv[1:]:
        own = data.get("_own", {}).get(who, {})
        data[who] = {part: sheet(who, part, own) for part in NAMES}
    json.dump(data, open(DATA, "w"), ensure_ascii=False, indent=1)
