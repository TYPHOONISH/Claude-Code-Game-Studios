#!/usr/bin/env python3
"""Paint the motion maps of the living pictures (assets/data/living.json -> assets/backgrounds/live/).

<name>_a.png  R sway weight, G slime, B light amount
<name>_b.png  R,G flow direction (128 = still, +-127 = 40 px), B lamp number * 16
Maps are half the picture's size. Usage: python3 tools/make_living.py
"""
import json, os
import cv2
import numpy as np
from scipy import ndimage
from PIL import Image

OUT = "assets/backgrounds/live/"


def region(shape, area):
    """0..1 mask of a polygon [[x,y]..] or a soft ellipse [cx,cy,rx,ry]."""
    m = np.zeros(shape, np.float32)
    if isinstance(area[0], list):
        cv2.fillPoly(m, [np.array(area, np.int32)], 1.0)
        return m
    y, x = np.mgrid[:shape[0], :shape[1]]
    d = ((x - area[0]) / area[2]) ** 2 + ((y - area[1]) / area[3]) ** 2
    return np.clip((1.0 - d) * 1.8, 0, 1).astype(np.float32)


def soft_poly(shape, poly, edge):
    """Polygon whose weight climbs from 0 at its border to 1 at `edge` px inside; picture borders do not count."""
    m = np.pad(region(shape, poly), edge, mode="edge")
    d = ndimage.distance_transform_edt(m > 0.5)[edge:-edge, edge:-edge]
    t = np.clip(d / edge, 0, 1)
    return (t * t * (3 - 2 * t)).astype(np.float32)


def paint(name, c):
    im = Image.open(c["file"].replace("res://", "")).convert("RGB")
    im = np.asarray(im.resize(c["size"]) if "size" in c else im)
    shape = im.shape[:2]
    y, x = np.mgrid[:shape[0], :shape[1]].astype(np.float32)
    lum = ndimage.gaussian_filter(im.max(2).astype(np.float32), 1.0)
    sway = np.zeros(shape, np.float32)
    for s in c.get("sway", []):
        p = np.array(s["poly"], np.float32)
        (x0, y0), (x1, y1) = p.min(0), p.max(0)
        t = {"top": (y - y0) / (y1 - y0), "bottom": (y1 - y) / (y1 - y0),
             "left": (x - x0) / (x1 - x0), "right": (x1 - x) / (x1 - x0)}[s["pin"]]
        size = min(x1 - x0, y1 - y0)
        w = soft_poly(shape, s["poly"], max(6, int(size * 0.16))) * np.clip(t, 0, 1) ** 1.3 * s["amp"] / 8.0
        sway = np.maximum(sway, w)
    goo = np.zeros(shape, np.float32)
    if "goo" in c:
        hsv = cv2.cvtColor(im, cv2.COLOR_RGB2HSV)
        g = (hsv[..., 0] > 30) & (hsv[..., 0] < 56) & (hsv[..., 1] > 150) & (hsv[..., 2] > 110)
        only = np.zeros(shape, bool)
        for a in c["goo"]:
            only |= (x >= a[0]) & (x < a[0] + a[2]) & (y >= a[1]) & (y < a[1] + a[3])
        goo = ndimage.gaussian_filter((g & only).astype(np.float32), 1.5)
    light = np.zeros(shape, np.float32)
    lamp = np.zeros(shape, np.float32)
    best = np.zeros(shape, np.float32)
    for i, l in enumerate(c.get("lamps", [])):
        for a in l["areas"]:
            m = region(shape, a)
            m = ndimage.gaussian_filter(m, 7 if isinstance(a[0], list) else 2)
            lamp = np.where(m > best, i, lamp)
            best = np.maximum(best, m)
            light = np.maximum(light, m)
    fx, fy = np.zeros(shape, np.float32), np.zeros(shape, np.float32)
    for f in c.get("flow", []):
        p = np.array(f["poly"])
        size = min(p.max(0) - p.min(0))
        w = soft_poly(shape, f["poly"], max(5, int(size * 0.3)))
        if "static_below" in f:                                 # dark silhouettes in front of the sky stay put
            still = lum < f["static_below"]
            w = w * np.clip(ndimage.distance_transform_edt(~still) / 14.0, 0, 1)
        fx += w * f["v"][0]
        fy += w * f["v"][1]
    half = lambda a: cv2.resize(a, (shape[1] // 2, shape[0] // 2), interpolation=cv2.INTER_AREA)
    near = cv2.resize(lamp, (shape[1] // 2, shape[0] // 2), interpolation=cv2.INTER_NEAREST)
    a = np.dstack([half(sway), half(goo), half(light)]) * 255
    b = np.dstack([128 + half(fx) / 40 * 127, 128 + half(fy) / 40 * 127, near * 16 + 8])
    os.makedirs(OUT, exist_ok=True)
    for k, m in (("a", a), ("b", b)):
        Image.fromarray(np.clip(np.round(m), 0, 255).astype(np.uint8)).save(OUT + "%s_%s.png" % (name, k), optimize=True)


for name, c in json.load(open("assets/data/living.json")).items():
    paint(name, c)
    print(name)
