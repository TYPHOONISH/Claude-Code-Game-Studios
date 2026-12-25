#!/usr/bin/env python3
"""The hero as whole drawn poses: the upper body (head, both arms, the weapon in the hands) is one picture per pose,
the lower body (belt, coat tails, legs) another; the game lays one over the other at the belt buckle, so he can shoot
while he runs and no arm is ever a loose part.
Sources: design/art/sources/<look>_<sheet>.webp on magenta. Output: assets/sprites/cast/<look>/<sheet>.png and
assets/data/cast_<look>.json (px of the finished pictures; buckle = the joint).
usage: python3 tools/make_hero.py [look ...]"""
import json, os, sys
import cv2
import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage
from bare_belt import clean

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "design/art/sources/")
OUT = os.path.join(ROOT, "assets/sprites/cast/")
LOWER = {"legs": 8, "stand": 6}
UPPER = 6
UP = 290              # every upper body is scaled so that it stands this many px over its buckle
STRAY = 18            # a buckle found further than this from the hunter's is some other bright thing (standing legs are drawn anew, there it may move)
LOW = 262             # and the standing legs so many below it; the run cycle keeps the scale of its own sheet


def key(path, pink=False):
    """Takes the flat magenta away. A glowing pink thing inside a figure stays: only the backdrop's own colour goes."""
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    bg = np.median(a[:12].reshape(-1, 3), 0)
    k = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    lab, n = ndimage.label(k > (170 if pink else 110))
    size = ndimage.sum(k > (170 if pink else 110), lab, range(1, n + 1))
    dist = np.abs(a - bg).max(2)
    pure = ndimage.sum(dist < 40, lab, range(1, n + 1)) / np.maximum(size, 1)
    hard = np.isin(lab, [i + 1 for i in range(n) if size[i] > 4000 or (size[i] > (20 if pink else 5) and pure[i] > (0.55 if pink else -1))])
    if pink:                                                  # what is shut inside a purple weapon is paint, unless it is a real gap
        out = np.unique(lab[[0, -1]]).tolist() + np.unique(lab[:, [0, -1]]).tolist()
        hard &= np.isin(lab, [i + 1 for i in range(n) if i + 1 in out or (size[i] > 90 and pure[i] > 0.8)])
    near = ndimage.binary_dilation(hard, iterations=4)
    al = np.ones(k.shape)
    al[near] = np.clip(1 - (k[near] - 8) / 190, 0, 1)
    al[hard] = 0
    for c in (0, 2):
        a[..., c] = np.where(near, np.minimum(a[..., c], a[..., 1] + 18), a[..., c])
    e = near & ~hard
    a[e] = a[e] * 0.45 + 6
    return np.dstack([a, al * 255]).clip(0, 255).astype(np.uint8)


def figures(a, count, corners=False, row=False):
    """The figures of a sheet in reading order; row: all of them stand in one."""
    lab, n = ndimage.label(ndimage.binary_dilation(a[..., 3] > 40, iterations=3))
    size = ndimage.sum(a[..., 3] > 40, lab, range(1, n + 1))
    big = sorted(np.argsort(-size)[:count] + 1)
    boxes = ndimage.find_objects(lab)
    out = []
    for i in big:
        s = boxes[i - 1]
        p = a[s].copy()
        p[lab[s] != i, 3] = 0
        out.append((p, s[1].start, s[0].start, s[0].stop))
    assert len(out) == count, "%d figures" % len(out)
    mid = (min(f[2] for f in out) + max(f[3] for f in out)) / 2
    out.sort(key=lambda f: (not row and (f[2] + f[3]) / 2 > mid, f[1]))
    return [(f[1], f[2]) for f in out] if corners else [f[0] for f in out]


def base_of(name, fixes):
    """The sheet of the plain weapon a weapon skin was painted over; "" for the plain weapons themselves."""
    over = fixes.get("hunter", {}).get(name, {}).get("over", name.split("_")[0])
    return over if over != name else ""


def pouch(f, q, b, t):
    """The cartridges on the belt belong to the coat, whose picture lies under this one: they stay as on the plain sheet."""
    f = f.copy()
    for y in range(-26, 44):
        for x in range(-104, -36):
            sx, sy, dx, dy = round(t[0]) + x, round(t[1]) + y, round(q[0]) + x, round(q[1]) + y
            if 0 <= dx < f.shape[1] and 0 <= dy < f.shape[0]:
                inside = 0 <= sx < b.shape[1] and 0 <= sy < b.shape[0]
                f[dy, dx] = b[sy, sx] if inside else 0
    return f


def carry(sheet, name, blades):
    """A costume is painted over the hunter's sheet, so its blades lie where the hunter's do: their places on the hunter's
    sheet, moved into the cut-outs of this one, with the tip pulled to where the steel really ends."""
    old = figures(key(SRC + "hunter_%s.webp" % name), UPPER, True)
    new = figures(sheet, UPPER, True)
    figs = figures(sheet, UPPER)
    out = []
    for (ox, oy), (nx, ny), f, (bx, by, tx, ty) in zip(old, new, figs, blades):
        bx, tx, by, ty = bx + ox - nx, tx + ox - nx, by + oy - ny, ty + oy - ny
        n = np.hypot(tx - bx, ty - by)
        ys, xs = np.nonzero(f[..., 3] > 120)
        t = ((xs - bx) * (tx - bx) + (ys - by) * (ty - by)) / n
        d = np.abs((xs - bx) * (ty - by) - (ys - by) * (tx - bx)) / n
        ok = (d < 22) & (t > n * 0.7) & (t < n + 40)
        i = np.argmax(np.where(ok, t, -1))
        out.append([int(bx), int(by), int(xs[i]), int(ys[i])] if ok.any() else [int(bx), int(by), int(tx), int(ty)])
    return out


def buckle(p, low):
    """The middle of the light square of the belt: near the bottom of an upper body, the top of a lower one."""
    h, w = p.shape[:2]
    grey = (p[..., 3] > 200) & (p[..., :3].min(2) > 135) & (np.ptp(p[..., :3].astype(int), 2) < 30)
    band = np.zeros((h, w), bool)
    if low:
        band[round(h * 0.84):] = True
    else:
        band[:round(h * 0.2)] = True
    lab, n = ndimage.label(ndimage.binary_dilation(grey & band, iterations=1))
    best = None
    for i, s in enumerate(ndimage.find_objects(lab)):
        if not low and s[0].start > 34:                        # the white hem of a coat, not the belt
            continue
        bh, bw = s[0].stop - s[0].start, s[1].stop - s[1].start
        area = (lab[s] == i + 1).sum()
        if bw < 9 or bh < 9 or not 0.6 < bw / bh < 1.7:
            continue
        if best is None or area > best[0]:
            best = (area, (s[1].start + s[1].stop) / 2, (s[0].start + s[0].stop) / 2)
    return best and best[1:]


def longer(p, q, blade, long, wide):
    """Stretches the steel from its root towards the tip, under the hands and the body; returns the picture and the moved joint.
    Holes that the key ate into a glowing blade are closed first."""
    bx, by, tx, ty = blade
    n = np.hypot(tx - bx, ty - by)
    ux, uy = (tx - bx) / n, (ty - by) / n
    pad = int(n * long) + 40
    p = np.pad(p, ((pad, pad), (pad, pad), (0, 0)))
    bx, by = bx + pad, by + pad
    yy, xx = np.mgrid[:p.shape[0], :p.shape[1]]
    t = (xx - bx) * ux + (yy - by) * uy
    s = -(xx - bx) * uy + (yy - by) * ux
    zone = (t > 0) & (np.abs(s) < np.minimum(20 + 0.3 * t, 46)) & (t < n + 30)
    solid = zone & (p[..., 3] > 60)
    lab, k = ndimage.label(solid)
    solid = lab == 1 + np.argmax(ndimage.sum(solid, lab, range(1, k + 1)))
    shut = ndimage.binary_fill_holes(ndimage.binary_closing(solid, ndimage.generate_binary_structure(2, 1), iterations=16)) & zone
    holes = shut & (p[..., 3] < 200)
    core = ndimage.binary_erosion(shut, iterations=5)
    eaten = holes & core
    if eaten.sum() > 150:                                     # the lost glow is painted back from what is left around it
        near = ndimage.binary_dilation(eaten, iterations=2)
        p[..., :3] = np.where(near[..., None], cv2.inpaint(p[..., :3].copy(), near.astype(np.uint8), 9, cv2.INPAINT_TELEA), p[..., :3])
        p[..., 3] = np.where(near, 255, p[..., 3])
    steel = ndimage.binary_dilation(shut, iterations=2) & zone
    layer = p.copy()
    layer[~steel, 3] = 0
    rest = p.copy()
    rest[steel, 3] = 0
    # output (t, s) -> input (t / long, s / wide), turned back into pixels; the root slides a little under the guard
    m = np.zeros((2, 3), np.float32)
    T = np.array([[ux, uy], [-uy, ux]])                       # px -> (t, s)
    M = np.linalg.inv(T) @ np.diag([1 / long, 1 / wide]) @ T
    root = np.array([bx, by])
    out0 = root - np.array([ux, uy]) * 5
    m[:, :2], m[:, 2] = M, root - M @ out0
    f = layer.astype(np.float32)
    f[..., :3] *= f[..., 3:] / 255
    f = cv2.warpAffine(f, m, (p.shape[1], p.shape[0]), flags=cv2.INTER_CUBIC | cv2.WARP_INVERSE_MAP).clip(0, 255)
    top = rest.astype(np.float32)
    ta = top[..., 3:] / 255
    a = top[..., 3:] + f[..., 3:] * (1 - ta)
    rgb = (top[..., :3] * ta + f[..., :3] * (1 - ta)) / np.maximum(a / 255, 1e-3)
    out = np.dstack([rgb, a]).clip(0, 255).astype(np.uint8)
    ys, xs = np.nonzero(out[..., 3] > 8)
    x0, y0 = xs.min(), ys.min()
    return out[y0:ys.max() + 1, x0:xs.max() + 1], (q[0] + pad - x0, q[1] + pad - y0)


def down(look, fixes):
    """The whole hero knocked down: knees give way, on the knees, seated with a pistol, seated and tired, lying still,
    getting up, helping a friend. The first figure of the sheet only gives the scale. at = the middle of the seat on the floor."""
    figs = figures(key(SRC + look + "_down.webp", look in ("kraken", "volt")), 8)
    k = (UP + LOW) / figs[0].shape[0] * fixes.get("down", {}).get("scale", 1.0)
    cells = []
    for i, f in enumerate(figs[1:]):
        im = Image.fromarray(f)
        cells.append((im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS), i))
    x = y = row = 0
    at = []
    for im, _ in cells:
        if x + im.width + 2 > 1024:
            x, y, row = 0, y + row + 2, 0
        at.append((x, y))
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (1024, y + row))
    out = []
    for (im, i), (rx, ry) in zip(cells, at):
        sheet.paste(im, (rx, ry))
        a = np.asarray(im)[..., 3] > 120
        foot = (0.5, 0.52, 0.34, 0.36, 0.42, 0.5, 0.42)[i]          # share of the width where the hero's place on the lane is
        tip = int(np.nonzero(a[:im.height // 2].any(0))[0].max())    # the muzzle, for the seated shot
        ys = np.nonzero(a[:im.height // 2, tip - 6:tip + 1].any(1))[0]
        out.append({"rect": [rx, ry, im.width, im.height], "at": [round(im.width * foot, 1), im.height], "tip": [round(tip - im.width * foot, 1), round(float(ys.mean()) - im.height, 1)]})
    sheet.save(OUT + look + "/down.png")
    print("%-8s down scale %.2f sheet %dx%d" % (look, k, *sheet.size))
    return out


def palm(im, foot, bar):
    """The top of the open front hand, where the fore end of a gun lies: px from the foot, y up."""
    a = np.asarray(im)[..., 3] > 120
    x0, y0, long = int(foot + bar[0]), int(im.height - bar[1]), int(bar[2])
    tops = []
    for x in range(x0 + int(long * 0.3), min(im.width, x0 + int(long * 0.75))):
        c = np.nonzero(a[y0 - 6:y0 + 60, x])[0]
        if len(c):
            tops.append((x, y0 - 6 + c[0]))
    assert tops, "no hand under the bar"
    return [round(float(np.median([t[0] for t in tops]) - foot), 1), round(float(im.height - np.median([t[1] for t in tops])), 1)]


def low(look, fixes):
    """The whole hero keeping low: crouching still, three steps of sneaking, lying still, three of crawling. In his hands
    a flat green bar, which goes away here: the game draws the weapon behind the picture, so his fingers stay over it.
    at = the middle of the body on the floor; bar = [rear end x, middle y, length], px from `at`, y up;
    palm = the top of the open hand."""
    a = np.asarray(Image.open(SRC + look + "_low.webp").convert("RGB")).astype(float)
    green = (a[..., 1] - np.maximum(a[..., 0], a[..., 2])) > 90
    b = key(SRC + look + "_low.webp", look in ("kraken", "volt"))
    lab, n = ndimage.label(ndimage.binary_dilation(b[..., 3] > 40, iterations=3))
    size = ndimage.sum(b[..., 3] > 40, lab, range(1, n + 1))
    boxes = ndimage.find_objects(lab)
    big = [i + 1 for i in np.argsort(-size)[:8]]
    mid = np.median([(boxes[i - 1][0].start + boxes[i - 1][0].stop) / 2 for i in big])
    big.sort(key=lambda i: ((boxes[i - 1][0].start + boxes[i - 1][0].stop) / 2 > mid, boxes[i - 1][1].start))
    soft = ndimage.binary_dilation(green, iterations=2)
    b[soft, 3] = 0
    own = fixes.get("low", {})
    crouch = boxes[big[0] - 1][0]
    k = (UP + LOW) * own.get("crouch", 0.7) / (crouch.stop - crouch.start)      # a crouching hero is so much of a standing one
    cells = []
    for i in big:
        s = boxes[i - 1]
        p = b[s].copy()
        p[lab[s] != i, 3] = 0
        g = green[s] & (lab[s] == i)
        ys, xs = np.nonzero(g)
        assert len(xs) > 100, "no bar in figure %d" % i
        im = Image.fromarray(p)
        cells.append((im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS), [np.percentile(xs, 1) * k, np.median(ys) * k, (np.percentile(xs, 99) - np.percentile(xs, 1)) * k]))
    x = y = row = 0
    at = []
    for im, _ in cells:
        if x + im.width + 2 > 1400:
            x, y, row = 0, y + row + 2, 0
        at.append((x, y))
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (1400, y + row))
    out = []
    for i, ((im, bar), (rx, ry)) in enumerate(zip(cells, at)):
        sheet.paste(im, (rx, ry))
        foot = im.width * (0.5 if i < 4 else own.get("prone", 0.55))
        out.append({"rect": [rx, ry, im.width, im.height], "at": [round(foot, 1), im.height], "bar": [round(bar[0] - foot, 1), round(im.height - bar[1], 1), round(bar[2], 1)]})
        out[-1]["palm"] = palm(im, foot, out[-1]["bar"])
    sheet.save(OUT + look + "/low.png")
    print("%-8s low scale %.2f sheet %dx%d" % (look, k, *sheet.size))
    return out


def toe(im, i):
    """Where the figure stands by itself: the front toe of a kneeling one, the boots of a lying one, px of the cell."""
    a = np.asarray(im)[..., 3] > 120
    return float(np.nonzero(a.any(0))[0].min() if i in (4, 5) else np.nonzero(a[int(im.height * 0.92):].any(0))[0].max())


def sly(look, fixes, base):
    """The whole hero keeping low with a sword, and with empty hands: on guard on one knee, wind-up, cut, follow-through,
    lying, the cut of a lying one, searching a chest, looking at what he found. Instead of the sword a thin green rod, which goes away.
    rod = [x, y, angle]: where it leaves the fists, px from `at`, y up, and its slope in rad; base = the "low" pictures of the same hero."""
    path = SRC + look + "_sly.webp"
    raw = np.asarray(Image.open(path).convert("RGB")).astype(float)
    green = (raw[..., 1] - np.maximum(raw[..., 0], raw[..., 2])) > 90
    b = key(path, look in ("kraken", "volt"))
    lab, _ = ndimage.label(ndimage.binary_dilation(b[..., 3] > 40, iterations=3))
    size = ndimage.sum(b[..., 3] > 40, lab, range(1, lab.max() + 1))
    boxes = ndimage.find_objects(lab)
    big = [i + 1 for i in np.argsort(-size)[:8]]
    mid = np.median([boxes[i - 1][0].stop for i in big])
    big.sort(key=lambda i: (boxes[i - 1][0].stop > mid, boxes[i - 1][1].start))
    b[ndimage.binary_dilation(green, iterations=2), 3] = 0
    first = np.nonzero((b[boxes[big[0] - 1]][..., 3] > 120).any(1))[0]
    k = (UP + LOW) * fixes.get("low", {}).get("crouch", 0.7) / (first.max() - first.min() + 1)
    lows = Image.open(OUT + look + "/low.png")
    marks = []
    for i in (0, 4):
        x, y, w, h = base[i]["rect"]
        marks.append(toe(lows.crop((x, y, x + w, y + h)), i) - base[i]["at"][0])
    cells = []
    for n, i in enumerate(big):
        s = boxes[i - 1]
        p = b[s].copy()
        p[lab[s] != i, 3] = 0
        ys, xs = np.nonzero(p[..., 3] > 40)
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        rod = None
        if n < 6:
            seg, _ = ndimage.label(ndimage.binary_dilation(green[s] & (lab[s] == i), iterations=1))
            gy, gx = np.nonzero((seg == np.argmax(np.bincount(seg.ravel())[1:]) + 1) & green[s])      # not the stump below the fists
            assert len(gx) > 60, "%s: no rod in figure %d" % (look, n)
            c = np.array([gx.mean(), gy.mean()])
            q = np.stack([gx, gy], 1) - c
            d = np.linalg.eigh(q.T @ q)[1][:, 1]
            body = np.array([np.median(xs), np.median(ys)])
            if n != 1 and d[0] < 0 or n == 1 and d[1] > 0:       # out of the fists: ahead, and up in the wind-up
                d = -d
            t = q @ d
            e = c + d * np.percentile(t, 2)
            rod = [(e[0] - x0) * k, (y1 - e[1]) * k, max(-0.44, float(np.arctan2(-d[1], d[0])))]      # its point stays out of the ground
        im = Image.fromarray(p[y0:y1, x0:x1])
        cells.append((im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS), rod))
    x = y = row = 0
    at = []
    for im, _ in cells:
        if x + im.width + 2 > 1400:
            x, y, row = 0, y + row + 2, 0
        at.append((x, y))
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (1400, y + row))
    out = []
    for n, ((im, rod), (rx, ry)) in enumerate(zip(cells, at)):
        sheet.paste(im, (rx, ry))
        foot = toe(im, n) - marks[1 if n in (4, 5) else 0]
        out.append({"rect": [rx, ry, im.width, im.height], "at": [round(foot, 1), im.height]})
        if rod:
            out[-1]["rod"] = [round(float(rod[0] - foot), 1), round(float(rod[1]), 1), round(rod[2], 3)]
        if n == 7:                                   # the open palm: the top of what he stretches out farthest
            a = np.asarray(im)[..., 3] > 120
            out[-1]["palm"] = float(im.height - np.nonzero(a[:, im.width - 50:im.width - 10].any(1))[0].min())
    sheet.save(OUT + look + "/sly.png")
    print("%-8s sly scale %.2f sheet %dx%d" % (look, k, *sheet.size), [o.get("rod") for o in out])
    return out


def leap(look, fixes, tall):
    """The whole hero off the flat ground. Seen from behind on a ladder: right arm up, hands level, the mirrored first one,
    heaving himself over an edge (hold = the height of his palms, px from the soles). Then from the side with the green bar
    of the "low" pictures: about to spring, leaping, falling, sliding.
    at = the middle of the back or of the body, the lowest point; head = the top of the hair over it."""
    path = SRC + look + "_leap.webp"
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    green = (a[..., 1] - np.maximum(a[..., 0], a[..., 2])) > 90
    b = key(path, look in ("kraken", "volt"))
    lab, _ = ndimage.label(ndimage.binary_dilation(b[..., 3] > 40, iterations=3))
    size = ndimage.sum(b[..., 3] > 40, lab, range(1, lab.max() + 1))
    boxes = ndimage.find_objects(lab)
    big = [i + 1 for i in np.argsort(-size)[:8]]
    mid = np.median([boxes[i - 1][0].stop for i in big])
    big.sort(key=lambda i: (boxes[i - 1][0].stop > mid, boxes[i - 1][1].start))
    gone = ndimage.binary_dilation(green, iterations=2)
    b[gone, 3] = 0
    # the bar crosses his chest: what a slim gun leaves open there is filled with the dark of his coat, behind the gun
    cells, backs = [], []
    for n, i in enumerate(big):
        s = boxes[i - 1]
        p = b[s].copy()
        p[lab[s] != i, 3] = 0
        ys, xs = np.nonzero(p[..., 3] > 40)
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        bar = None
        if n > 3:                                    # as far as there is coat both over and under the bar
            gy, gx = np.nonzero(green[s] & (lab[s] == i))
            top, low_ = int(np.percentile(gy, 1)), int(np.percentile(gy, 99))
            solid = p[..., 3] > 120
            both = solid[max(0, top - 12):top - 2].any(0) & solid[low_ + 3:low_ + 13].any(0)
            both[:int(np.percentile(gx, 1)) - 6] = False
            ends = np.nonzero(~both[int(np.percentile(gx, 1)):])[0]
            stop = int(np.percentile(gx, 1)) + (int(ends[0]) if len(ends) else 0)
            q = np.zeros_like(p)
            q[top - 6:low_ + 7, int(np.percentile(gx, 1)) - 8:stop] = (24, 22, 27, 255)
            backs.append(Image.fromarray(q[y0:y1, x0:x1]))
        if n > 3:
            gy, gx = np.nonzero(green[s] & (lab[s] == i))
            assert len(gx) > 100, "%s: no bar in figure %d" % (look, n)
            bar = [np.percentile(gx, 1) - x0, y1 - np.median(gy), np.percentile(gx, 99) - np.percentile(gx, 1)]
        cells.append([Image.fromarray(p[y0:y1, x0:x1]), bar])
    cells[0][0] = ImageOps.mirror(cells[2][0])       # the generator raises the same arm in both
    solid = [np.asarray(im)[..., 3] > 120 for im, _ in cells]
    neck = solid[1].shape[0]                         # hands level: from the hair to the soles he is as tall as standing, knees a little bent
    middle = solid[1][:, solid[1].shape[1] // 2 - 12:solid[1].shape[1] // 2 + 12]
    head = np.nonzero(middle.any(1))[0].min()
    k = tall * fixes.get("leap", {}).get("scale", 0.93) / (neck - head)
    cells = [(im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS), bar and [v * k for v in bar]) for im, bar in cells]
    x = y = row = 0
    at = []
    for im, _ in cells:
        if x + im.width + 2 > 1400:
            x, y, row = 0, y + row + 2, 0
        at.append((x, y))
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (1400, y + row))
    out = []
    for n, ((im, bar), (rx, ry)) in enumerate(zip(cells, at)):
        sheet.paste(im, (rx, ry))
        full = np.asarray(im)[..., 3] > 120
        if n < 4:                                    # the belt is the middle of his back
            belt = full[int(im.height * 0.42):int(im.height * 0.5)] if n < 3 else full[int(im.height * 0.25):int(im.height * 0.35)]
            foot = float(np.median(np.nonzero(belt)[1]))
        else:
            foot = float(np.median(np.nonzero(full)[1]))
        out.append({"rect": [rx, ry, im.width, im.height], "at": [round(foot, 1), im.height]})
        q = max(0, int(foot) - 14)
        out[-1]["head"] = float(im.height - np.nonzero(full[:, q:q + 28].any(1))[0].min())
        if n == 3:                                   # the palms: the lowest of what he spreads to both sides
            side = np.nonzero(full[:, :int(im.width * 0.12)].any(1))[0]
            out[-1]["hold"] = float(im.height - side.max())
        if bar:
            out[-1]["bar"] = [round(bar[0] - foot, 1), round(bar[1], 1), round(bar[2], 1)]
            out[-1]["palm"] = palm(im, foot, out[-1]["bar"])
            back = backs[n - 4].resize(im.size, Image.LANCZOS)
            box = back.getbbox()
            if box:
                out[-1]["back"] = [round(box[0] - foot, 1), round(float(im.height - box[1]), 1), box[2] - box[0], box[3] - box[1]]
    sheet.save(OUT + look + "/leap.png")
    print("%-8s leap scale %.2f sheet %dx%d hold %d" % (look, k, *sheet.size, out[3]["hold"]))
    return out


def build(look, fixes):
    os.makedirs(OUT + look, exist_ok=True)
    out = {"_note": "written by tools/make_hero.py; px of the pictures; at = the belt buckle inside the cell; tall = head to sole", "tall": UP + LOW, "sheets": {}}
    names = sorted(f[len(look) + 1:-5] for f in os.listdir(SRC) if f.startswith(look + "_") and f.endswith(".webp"))
    if "down" in names:
        names.remove("down")
        out["down"] = down(look, fixes)
    if "low" in names:
        names.remove("low")
        out["low"] = low(look, fixes)
    if "sly" in names:
        names.remove("sly")
        out["sly"] = sly(look, fixes, out["low"])
    if "leap" in names:
        names.remove("leap")
        out["leap"] = leap(look, fixes, UP + LOW)
    for n in names:
        lower = n in LOWER
        fix = (fixes["hunter"] if look == "hunter" else fixes).get(n, {})
        sheet = key(SRC + "%s_%s.webp" % (look, n), fix.get("pink", look in ("kraken", "volt") or n == "plasma"))
        figs = figures(sheet, LOWER.get(n, UPPER))
        pts = [fix.get("at", {}).get(str(i)) or buckle(f, not lower) for i, f in enumerate(figs)]
        plain = base_of(n, fixes) if look == "hunter" and not lower else n
        if look != "toy" and plain and (look != "hunter" or not lower):       # painted over the hunter's sheet: the buckle is where the hunter's is
            base = key(SRC + "hunter_%s.webp" % plain, fixes["hunter"].get(plain, {}).get("pink", plain == "plasma"))
            old, mine = figures(base, LOWER.get(n, UPPER), True), figures(sheet, LOWER.get(n, UPPER), True)
            was = [fixes["hunter"].get(plain, {}).get("at", {}).get(str(i)) or buckle(f, not lower) for i, f in enumerate(figures(base, LOWER.get(n, UPPER)))]
            there = [(w[0] + o[0] - m[0], w[1] + o[1] - m[1]) for w, o, m in zip(was, old, mine)]
            for i, (q, t) in enumerate(zip(pts, there)):
                if str(i) not in fix.get("at", {}) and (not q or np.hypot((q[0] - t[0]) * (0.15 if lower else 1), q[1] - t[1]) > STRAY):
                    print("  %s_%s %d: buckle %s, taken from the hunter %s" % (look, n, i, q and tuple(round(v) for v in q), tuple(round(v) for v in t)))
                    pts[i] = t
        if fix.get("pouch"):
            figs = [pouch(f, q, b, t) for f, q, b, t in zip(figs, pts, figures(base, UPPER), was)]
        tall = [f.shape[0] - q[1] if lower else q[1] for f, q in zip(figs, pts) if q]
        k = (LOW / max(tall) if lower else UP / np.median(tall)) * fix.get("scale", 1.0)
        assert all(pts), "%s: no buckle in %s" % (n, [i for i, q in enumerate(pts) if not q])
        if "blade" not in fix and "blade" in fixes["hunter"].get(plain or n, {}):
            fix["blade"] = carry(sheet, plain or n, fixes["hunter"][plain or n]["blade"])
        if "blade" in fix:
            figs, pts = zip(*[longer(f, q, b, fixes["hunter"]["blade_long"], fixes["hunter"]["blade_wide"]) for f, q, b in zip(figs, pts, fix["blade"])])
        cells = []
        for f, q in zip(figs, pts):
            im = Image.fromarray(f)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            cells.append((im, (q[0] * k, q[1] * k)))
        x = y = row = 0
        W = 1024
        rects = []
        for im, q in cells:
            if x + im.width + 2 > W:
                x, y, row = 0, y + row + 2, 0
            rects.append((x, y))
            x, row = x + im.width + 2, max(row, im.height)
        sheet = Image.new("RGBA", (W, y + row))
        frames = []
        for (im, q), (rx, ry) in zip(cells, rects):
            sheet.paste(im, (rx, ry))
            a = np.asarray(im)[..., 3] > 120
            tip = int(np.nonzero(a.any(0))[0].max())
            ys = np.nonzero(a[:, max(0, tip - 6):tip + 1].any(1))[0]
            frames.append({"rect": [rx, ry, im.width, im.height], "at": [round(q[0], 1), round(q[1], 1)],
                "tip": [round(tip - q[0], 1), round(float(ys.mean()) - q[1], 1)]})
        if lower:
            sheet = clean(look, n, sheet, frames)
        sheet.save(OUT + "%s/%s.png" % (look, n))
        out["sheets"][n] = frames
        print("%-8s %-14s scale %.2f sheet %dx%d buckles %s" % (look, n, k, *sheet.size, [tuple(round(v) for v in q) for q in pts]))
    json.dump(out, open(os.path.join(ROOT, "assets/data/cast_%s.json" % look), "w"), indent=1)


GLOW = {"hunter": (0x8c, 0x23, 0x38), "lisa": (0xb8, 0x6a, 0x1c), "mefody": (0x3c, 0x6b, 0x4a), "grom": (0x9a, 0x55, 0x1a), "yuki": (0x4a, 0x35, 0x9a)}


SIDE = {"yuki": 58}      # px the window moves right, so that a long ponytail does not push the face out


def faces(look):
    """The round portrait of a hero, cut from the first rifle pose (costumes: tools/import_show.py)."""
    f = figures(key(SRC + look + "_rifle.webp"), UPPER)[0]
    im = Image.fromarray(f).crop((-8 + SIDE.get(look, 0), -14, 232 + SIDE.get(look, 0), 226)).resize((192, 192), Image.LANCZOS)
    a = np.asarray(im).astype(float) / 255
    yy, xx = np.mgrid[:192, :192]
    glow = np.clip(1 - np.hypot(xx - 96, yy - 90) / 130, 0, 1)[..., None]
    b = np.array(GLOW[look]) / 255 * (0.35 + 0.85 * glow)
    out = b * (1 - a[..., 3:]) + a[..., :3] * a[..., 3:]
    Image.fromarray((out.clip(0, 1) * 255).astype(np.uint8)).save(os.path.join(ROOT, "assets/ui/avatars/%s.png" % ("hero" if look == "hunter" else look)))


HEROES = {"hunter": "vesper", "lisa": "lisa", "mefody": "mefody", "grom": "grom", "yuki": "yuki"}


def card(look):
    """The hero as he is in the game, down to the belt, for the small cards: assets/ui/story/card_<hero>.webp."""
    d = json.load(open(os.path.join(ROOT, "assets/data/cast_%s.json" % look)))["sheets"]
    out = Image.new("RGBA", (700, 900))
    for sheet in ("stand", "pistol"):
        f = d[sheet][0]
        x, y, w, h = f["rect"]
        part = Image.open(os.path.join(ROOT, "assets/sprites/cast/%s/%s.png" % (look, sheet))).convert("RGBA").crop((x, y, x + w, y + h))
        full = Image.new("RGBA", out.size)
        full.paste(part, (round(300 - f["at"][0]), round(500 - f["at"][1])))
        out = Image.alpha_composite(out, full)
    x0, y0, x1, _ = out.getbbox()
    out.crop((x0, y0, x1, 516)).save(os.path.join(ROOT, "assets/ui/story/card_%s.webp" % HEROES[look]), quality=88)


if __name__ == "__main__":
    fx = json.load(open(SRC + "hero_fixes.json")) if os.path.exists(SRC + "hero_fixes.json") else {}
    for l in sys.argv[1:] or ["hunter"]:
        build(l, {**fx.get(l, {}), "hunter": fx["hunter"]})
        if l in GLOW:
            faces(l)
        if l in HEROES:
            card(l)
