#!/usr/bin/env python3
"""Cuts the moving and breaking things of the Dead City (design/art/sources/alive.webp, 4 x 4 on flat magenta) into
assets/sprites/royale/alive/<id>.webp for src/alive.gd. Wheels are centred on their hubs.

    python3 tools/import_alive.py"""
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from make_hero import key

OUT = "assets/sprites/royale/alive/"
IDS = ["gear", "cog", "rotor", "cage", "lamp", "hook", "ladle", "window", "window_broken", "cabinet", "cabinet_broken", "tank", "tank_broken", "zombie", "man", "crow"]
TALL = {"gear": 260, "cog": 190, "rotor": 200, "cage": 230, "ladle": 300, "crow": 60}
ROUND = ("gear", "cog", "rotor", "cage")

os.makedirs(OUT, exist_ok=True)
a = key("design/art/sources/alive.webp").copy()
rgb = a[..., :3].astype(float)
over = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1] - 12, 0, 255) * 0.75
a[..., 0], a[..., 2] = rgb[..., 0] - over, rgb[..., 2] - over
H, W = a.shape[:2]
def runs(on, n):                                     # the n widest stretches with something in them
    e = np.flatnonzero(np.diff(np.r_[0, on.astype(int), 0]))
    r = sorted(zip(e[::2], e[1::2]), key=lambda q: q[0] - q[1])[:n]
    return sorted(r)
i = 0
for y0, y1 in runs((a[..., 3] > 60).sum(1) > 2, 4):
    for x0, x1 in runs((a[y0:y1, :, 3] > 60).sum(0) > 1, 4):
        f = a[y0:y1, x0:x1]
        ys = np.flatnonzero((f[..., 3] > 60).any(1)); f = f[ys[0]:ys[-1] + 1]
        name = IDS[i]; i += 1
        if name in ("window", "window_broken", "zombie", "man"):      # painted, not used
            continue
        im = Image.fromarray(f.astype("uint8"))
        if name in ROUND:                            # a square about the hub
            s = max(im.size); q = Image.new("RGBA", (s, s)); q.paste(im, ((s - im.width) // 2, (s - im.height) // 2)); im = q
        h = min(TALL.get(name, 230), im.height)
        im = im.resize((round(im.width * h / im.height), h), Image.LANCZOS)
        im.save(OUT + name + ".webp", quality=86, method=6)
        print(name, im.size)
