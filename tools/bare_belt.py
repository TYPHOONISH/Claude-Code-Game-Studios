#!/usr/bin/env python3
"""Takes the cartridges (and Mefody's lantern) off the lower bodies: the upper body, laid over them at the buckle, carries the
same things itself, and both together showed every one of them twice. The cloth under them is drawn on upwards.
Called by tools/make_hero.py; works on the finished pictures."""
import numpy as np
from PIL import Image

LEGS = [(-79, -30), (-74, -16), (-26, -15), (-26, 14), (-31, 29), (-79, 24)]          # the outline of the thing, px from the buckle
STAND = [(-90, -30), (-84, -16), (-37, -15), (-38, 14), (-42, 33), (-91, 28)]
LAMP = [(-96, -16), (-54, -16), (-50, 24), (-49, 64), (-102, 64), (-102, 24)]
SPOTS = {("lisa", "legs"): None, ("moss", "legs"): None, ("shogun", "stand"): None, ("mefody", "legs"): LAMP, ("mefody", "stand"): None}
CLOTH = {"hunter": [(53, 70, 74), (53, 68, 74)], "lisa": [(47, 65, 66)] * 2, "fire": [(78, 52, 52), (80, 46, 52)], "frost": [(206, 214, 240), (52, 95, 168)],
    "kraken": [(40, 88, 100), (36, 76, 92)], "moss": [(163, 195, 45)] * 2, "shogun": [(76, 66, 72)] * 2, "volt": [(46, 45, 56), (47, 55, 74)],
    "mefody": [(87, 55, 47)] * 2}                          # the coat of every look, running and standing
LOOKS = ("hunter", "lisa", "mefody", "fire", "frost", "kraken", "moss", "shogun", "volt")


def inside(poly, x, y):
    """Is the point in the polygon."""
    hit = False
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
    return hit


def bare(p, at, poly, cloth, hem=19):
    """One lower body without the thing in the polygon: plain cloth on the left, the hem carried on upwards on the right."""
    out = p.copy()
    h, w = p.shape[:2]
    bx, by = round(at[0]), round(at[1])
    x0, x1 = min(q[0] for q in poly), max(q[0] for q in poly)
    for x in range(min(q[0] for q in poly), max(q[0] for q in poly) + 1):
        ys = [y for y in range(-30, 70) if inside(poly, x + 0.5, y + 0.5) and 0 <= by + y < h]
        if not ys or not 0 <= bx + x < w:
            continue
        low = min(by + ys[-1] + 2, h - 1)
        edge = p[low, bx + x]
        flat = x < x1 - hem and not (x < x0 + 11 and (edge[3] < 200 or int(edge[:3].sum()) < 95))
        for y in ys:
            out[by + y, bx + x] = 0 if y <= -13 or (hem and y < 7 and x < -60) else (*cloth, 255) if flat else edge
    return out


def clean(look, sheet, image, frames):
    """The sheet of lower bodies with bare belts."""
    if look not in LOOKS:
        return image
    poly = SPOTS.get((look, sheet), LEGS if sheet == "legs" else STAND)
    if poly is None:
        return image
    a = np.asarray(image.convert("RGBA")).copy()
    for f in frames:
        x, y, w, h = f["rect"]
        a[y:y + h, x:x + w] = bare(a[y:y + h, x:x + w].copy(), f["at"], poly, CLOTH[look][sheet == "stand"], 0 if poly is LAMP else 19)
    return Image.fromarray(a)
