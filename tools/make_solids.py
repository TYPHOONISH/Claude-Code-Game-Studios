#!/usr/bin/env python3
"""Volume for the weapons of the showroom: from the big side picture (assets/ui/art/<id>.webp) come a height map (how thick
the weapon is at every point: thin at the outline, round towards the middle) and its outline.
src/solid.gd builds a closed 3D body of them. Output: assets/ui/solid/<id>.png and assets/data/solids.json.
usage: python3 tools/make_solids.py"""
import glob, json, os
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

GRID = 112                    # columns of the height map
out = {}
os.makedirs("assets/ui/solid", exist_ok=True)
for p in sorted(glob.glob("assets/ui/art/*.webp")):
    n = os.path.basename(p)[:-5]
    if n.startswith("hero_") or n in ("coins", "gems"):
        continue
    im = Image.open(p).convert("RGBA")
    a = np.asarray(im)[..., 3] > 110
    a = ndimage.binary_opening(a, iterations=1)
    d = ndimage.distance_transform_edt(np.pad(a, 1))[1:-1, 1:-1]
    r = 0.055 * im.width                                     # the rounding ends this far from the outline
    t = np.clip(d / r, 0, 1)
    h = np.sqrt(1 - (1 - t) ** 2)
    lum = np.asarray(im.convert("L")).astype(float) / 255    # bright parts stand out a little, dark lines are grooves
    h = ndimage.gaussian_filter(h * 0.86 + 0.14 * ndimage.gaussian_filter(lum, 3) * h, 2.5)
    rows = round(GRID * im.height / im.width)
    small = cv2.resize(h.astype(np.float32), (GRID + 1, rows + 1), interpolation=cv2.INTER_AREA)
    Image.fromarray((small.clip(0, 1) * 255).astype(np.uint8)).save("assets/ui/solid/%s.png" % n)
    # the skin of the sides: the paint next to the outline is pulled over the black line, so the walls have the colours of the parts
    rgb = np.asarray(im)[..., :3]
    ink = (rgb.max(2) < 70) | ~a | (d < 5)
    if ink.all():
        ink = ~a
    near = ndimage.distance_transform_edt(ink, return_distances=False, return_indices=True)
    side = Image.fromarray(ndimage.median_filter(rgb[near[0], near[1]], size=(9, 9, 1)))
    side.resize((400, round(400 * im.height / im.width)), Image.LANCZOS).save("assets/ui/solid/%s_side.png" % n)
    rims = []
    cs, _ = cv2.findContours(a.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    for c in cs:
        if cv2.contourArea(c) < 60:
            continue
        q = cv2.approxPolyDP(c, 1.1, True)[:, 0]
        if len(q) >= 3:
            rims.append([v for x, y in q.tolist() for v in (round(x / im.width, 4), round(y / im.height, 4))])
    out[n] = rims
    print(n, im.size, (GRID, rows), sum(len(r) // 2 for r in rims))
json.dump(out, open("assets/data/solids.json", "w"), separators=(",", ":"))
