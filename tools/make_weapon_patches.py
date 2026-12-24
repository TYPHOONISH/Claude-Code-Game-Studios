#!/usr/bin/env python3
"""Painted weapons for every hero: the weapon alone, cut out of the hunter's pictures (assets/sprites/cast/hunter/<skin>.png)
and laid over anybody who holds the plain one. The weapon is what all looks have in common in the same pose.
Writes assets/sprites/cast/skins/<skin>.png and assets/data/cast_skins.json. Usage: python3 tools/make_weapon_patches.py
"""
import json, os
from multiprocessing import Pool
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

CAST = "assets/sprites/cast/"
SIZE, O = (1000, 900), (430, 560)          # a common canvas; O = the belt buckle on it
LOOKS = ["lisa", "mefody", "grom", "yuki", "bear", "fire", "frost", "kitsune", "kraken", "moss", "shogun", "volt"]
VIOLET = ("plasma_abyss", "minigun_octo")
_cache = {}


def sheet(look, name):
    if (look, name) not in _cache:
        d = json.load(open("assets/data/cast_%s.json" % look))["sheets"][name]
        _cache[look, name] = d, Image.open(CAST + "%s/%s.png" % (look, name)).convert("RGBA")
    return _cache[look, name]


def frame(look, name, i):
    d, im = sheet(look, name)
    x, y, w, h = d[i]["rect"]
    c = Image.new("RGBA", SIZE)
    c.paste(im.crop((x, y, x + w, y + h)), (round(O[0] - d[i]["at"][0]), round(O[1] - d[i]["at"][1])))
    return np.asarray(c).astype(np.float32)


def flat(a):
    return cv2.GaussianBlur(a[..., :3] * a[..., 3:] / 255 + (255 - a[..., 3:]) * 0.5, (5, 5), 0)


def big(m, least):
    lab, n = ndimage.label(m)
    size = ndimage.sum(m, lab, range(1, n + 1))
    return np.isin(lab, [j + 1 for j in range(n) if size[j] >= least])


def cut(skin, i):
    plain = skin.split("_")[0]
    a, b = frame("hunter", plain, i), frame("hunter", skin, i)
    fa, fb = flat(a), flat(b)
    off = np.stack([np.abs(flat(frame(l, plain, i)) - fa).max(2) for l in LOOKS])
    common = (np.partition(off, 7, 0)[7] < 70) & (a[..., 3] > 128)       # most looks agree: the weapon and the fists
    common = big(ndimage.binary_opening(ndimage.binary_closing(common, iterations=2), iterations=2), 250)
    near = ndimage.binary_dilation(common, iterations=9)
    new = (b[..., 3] > 100) & (a[..., 3] < 60)                            # grew out of the old outline
    diff = (np.abs(fa - fb).max(2) > 30) & (b[..., 3] > 100)
    m = diff & (near | new)
    if plain != "katana" or i == 2:
        m[O[1] - 62:O[1] + 6, :O[0] - 34] &= new[O[1] - 62:O[1] + 6, :O[0] - 34]   # the cartridges on his belt stay his
    if skin in VIOLET and i == 0:                                         # here the whole man was drawn anew: go by the colour
        hsv = cv2.cvtColor(b[..., :3].astype(np.uint8), cv2.COLOR_RGB2HSV)
        tone = (hsv[..., 0] > 92) & (hsv[..., 0] < 168) & (hsv[..., 1] > 110) & (hsv[..., 2] > 60) & (b[..., 3] > 100)
        m &= ndimage.binary_dilation(ndimage.binary_closing(big(tone, 60), iterations=5), iterations=5)
    m = ndimage.binary_closing(m, iterations=3) & (near | new)
    m = ndimage.binary_opening(m, iterations=2)
    m = big(m, 350)
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=4))
    size = ndimage.sum(m, lab, range(1, n + 1))
    keep = np.zeros_like(m)
    for j in range(n):                                                      # the weapon, and the magazine in the other hand
        part = (lab == j + 1) & m
        if size[j] == size.max() or (size[j] > 600 and (part & common).sum() > 0.45 * size[j]):
            keep |= part
    m = ndimage.binary_fill_holes(keep)
    m = ndimage.binary_dilation(m, iterations=2) & (b[..., 3] > 0) & (ndimage.binary_dilation(near, iterations=2) | new)
    soft = cv2.GaussianBlur(m.astype(np.float32), (3, 3), 0)
    out = b.copy()
    out[..., 3] *= np.where(m, np.maximum(soft, 0.5), 0)
    return out.astype(np.uint8)


def one(skin):
    cells, x, y, row, wide = [], 0, 0, 0, 0
    for i in range(6):
        a = cut(skin, i)
        ys, xs = np.nonzero(a[..., 3] > 8)
        cells.append((Image.fromarray(a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]), O[0] - int(xs.min()), O[1] - int(ys.min())))
    page, out = Image.new("RGBA", (2048, 2048)), []
    for n, (im, ax, ay) in enumerate(cells):
        if n == 3:
            x, y, row = 0, row + 2, 0
        page.paste(im, (x, y))
        out.append({"rect": [x, y, im.width, im.height], "at": [ax, ay]})
        x += im.width + 2
        row, wide = max(row, y + im.height), max(wide, x)
    os.makedirs(CAST + "skins", exist_ok=True)
    page.crop((0, 0, wide, row)).save(CAST + "skins/%s.png" % skin, optimize=True)
    stub = CAST + "skins/%s.png.import" % skin
    if not os.path.exists(stub):
        open(stub, "w").write(open(CAST + "hunter/katana.png.import").read().split("[deps]")[0].split("path=")[0].split("uid=")[0]
                              + "\n[params]\n" + open(CAST + "hunter/katana.png.import").read().split("[params]")[1])
    return skin, out


def blades(look):
    """Where the plain blade of a look is, frame by frame: [x0, y0, x1, y1, half width], px from the buckle, from the guard
    (or from the last bit of the body beside it) to beyond the tip. src/hero_cast.gd hides it under a painted sword."""
    out = []
    for i in range(6):
        paint = cut("katana_wave", i)
        r, g, b = (paint[..., c].astype(int) for c in range(3))
        blue = big(ndimage.binary_closing((paint[..., 3] > 200) & (b > r + 50) & (b > 120), iterations=3), 400)
        ys, xs = np.nonzero(blue)
        mid = np.array([xs.mean(), ys.mean()])
        way = np.linalg.svd(np.stack([xs, ys], 1) - mid, full_matrices=False)[2][0]
        grip = np.array(O) + (0, -60)
        way = way if (mid - grip) @ way > 0 else -way
        own = frame(look, "katana", i)[..., 3] > 40
        s = (xs - mid[0]) * way[0] + (ys - mid[1]) * way[1]
        first, last = np.percentile(s, 6), s.max() + 60
        disc = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (45, 45))
        body = cv2.dilate(cv2.morphologyEx(own.astype(np.uint8), cv2.MORPH_OPEN, disc), np.ones((13, 13), np.uint8)) > 0
        yy, xx = np.mgrid[0:SIZE[1], 0:SIZE[0]]
        along, off = (xx - mid[0]) * way[0] + (yy - mid[1]) * way[1], np.abs((xx - mid[0]) * -way[1] + (yy - mid[1]) * way[0])
        near = body & (off < HALF) & (along > first)
        start = max(first, along[near].max() + 2) if near.any() else first
        a, z = mid + way * start - O, mid + way * last - O
        out.append([round(float(v), 1) for v in (*a, *z, HALF)])
    return look, out


HALF = 46


if __name__ == "__main__":
    skins = sorted(k for k in json.load(open("assets/data/cast_hunter.json"))["sheets"] if "_" in k)
    with Pool(4) as p:
        out = dict(p.map(one, skins))
        out["blades"] = dict(p.map(blades, LOOKS))
        json.dump(out, open("assets/data/cast_skins.json", "w"), separators=(",", ":"))
