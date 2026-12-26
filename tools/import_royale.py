#!/usr/bin/env python3
"""Cuts the painted sheets of DEAD ROYALE (design/art/sources/royale_<sheet>.webp, flat magenta) into single pictures
assets/sprites/royale/<id>.webp for src/royale_look.gd (heights: HIGH there).

    python3 tools/import_royale.py [sheet ...]"""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_hero import key, figures

SRC = "design/art/sources/royale_"
OUT = "assets/sprites/royale/"
SHEETS = {
    "cover1": ["stone", "bin", "tyres", "bags"], "cover2": ["crate", "block", "cart", "vend"], "cover3": ["cargo", "bed", "ticket", "pipe"],
    "exit1": ["gate", "tunnel", "bridge"], "exit2": ["metro", "door", "shut", "burst"],
    "things1": ["bush", "tarp", "nest", "radio"], "things2": ["truck", "parachute", "supply", "hole", "growth"],
    "chests": ["chest", "chest_open", "vault", "vault_open"], "legend": ["legend", "legend_open"],
    "hatches": ["hatch", "hatch_iron", "hatch_snow"],
    "decks": ["scaffold", "roof", "gallery", "balcony"], "steps": ["span", "car", "van", "boxes"], "tools": ["ladder", "lift", "hatch_old", "low", "high"], "cellars": ["cellar", "basement"],
}
PX = {"scaffold": 340, "roof": 340, "gallery": 340, "balcony": 340, "span": 360, "car": 170, "van": 250, "boxes": 150, "ladder": 400, "lift": 420, "hatch": 200, "hatch_iron": 200, "hatch_snow": 200, "low": 130, "high": 300, "cellar": 390, "basement": 390,
      "truck": 460, "gate": 520, "tunnel": 520, "bridge": 520, "metro": 480, "door": 500, "shut": 420, "burst": 420, "bush": 360, "tarp": 380,
      "nest": 300, "radio": 380, "parachute": 420, "supply": 210, "hole": 120, "growth": 240, "chest": 190, "chest_open": 260, "vault": 190, "vault_open": 260, "legend": 220, "legend_open": 280}      # height, px; everything else 300


CUT = {"span": [[0.66, 0.84], [0.16, 0.36]], "cellar": [[0.44, 0.74]], "basement": [[0.30, 0.60]]}
TOP = {"lift": 0.255, "high": 0.24}                  # the ropes are drawn as long as they have to be; no painted steam


def shorter(im, a, b, soft=40):
    """Takes the columns a..b out and blends the two edges into each other."""
    p = np.asarray(im).astype(float)
    left, right = p[:, :a + soft], p[:, b:]
    k = np.linspace(0, 1, soft)[None, :, None]
    mid = left[:, -soft:] * (1 - k) + right[:, :soft] * k
    return Image.fromarray(np.concatenate([left[:, :-soft], mid, right[:, soft:]], 1).astype("uint8"))


def main(names):
    os.makedirs(OUT, exist_ok=True)
    for s in names:                                  # repainted in the manner of the backgrounds: no thick line, volume, night light
        figs = figures(key(SRC + s + ".webp"), len(SHEETS[s]), row=s not in ["things2", "decks", "steps", "cellars"])
        for name, f in zip(SHEETS[s], figs):
            if s in ["decks", "steps", "tools", "cellars"]:          # nothing here is violet: that is the background shining through
                f = f.copy()
                rgb = f[..., :3].astype(int)
                over = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1], 0, 255)
                f[..., 0] = rgb[..., 0] - over
                f[..., 2] = rgb[..., 2] - over
                f[..., 3] = np.where(over > 70, f[..., 3] * 0.3, f[..., 3])
            im = Image.fromarray(f)
            for a, b in CUT.get(name, []):           # a piece out of the middle that only makes it longer
                im = shorter(im, round(a * im.width), round(b * im.width))
            if name in TOP:
                im = im.crop((0, round(TOP[name] * im.height), im.width, im.height))
            k = min(1.0, PX.get(name, 300) / im.height)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            if name == "hatch_old":                    # the wooden box of the first days: "hatches" has better ones
                continue
            im.save(OUT + name + ".webp", quality=88, method=6)
            print("%-10s %s %d KB" % (name, im.size, os.path.getsize(OUT + name + ".webp") // 1024))


if __name__ == "__main__":
    main(sys.argv[1:] or [s for s in SHEETS if os.path.exists(SRC + s + ".webp")])
