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
    "chests": ["chest", "chest_open", "vault", "vault_open"],
}
PX = {"truck": 460, "gate": 520, "tunnel": 520, "bridge": 520, "metro": 480, "door": 500, "shut": 420, "burst": 420, "bush": 360, "tarp": 380,
      "nest": 300, "radio": 380, "parachute": 420, "supply": 210, "hole": 120, "growth": 240, "chest": 190, "chest_open": 260, "vault": 190, "vault_open": 260}      # height, px; everything else 300


def main(names):
    os.makedirs(OUT, exist_ok=True)
    for s in names:                                  # repainted in the manner of the backgrounds: no thick line, volume, night light
        figs = figures(key(SRC + s + ".webp"), len(SHEETS[s]), row=s != "things2")
        for name, f in zip(SHEETS[s], figs):
            im = Image.fromarray(f)
            k = min(1.0, PX.get(name, 300) / im.height)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            im.save(OUT + name + ".webp", quality=88, method=6)
            print("%-10s %s %d KB" % (name, im.size, os.path.getsize(OUT + name + ".webp") // 1024))


if __name__ == "__main__":
    main(sys.argv[1:] or [s for s in SHEETS if os.path.exists(SRC + s + ".webp")])
