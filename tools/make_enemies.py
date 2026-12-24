#!/usr/bin/env python3
"""The enemies as whole drawn poses. Sources: design/art/sources/e_<name>_{walk,act}.webp (eight figures each) and
e_parts_<names>.webp (a row of head, arm, leg, torso per enemy) on magenta or green.
Output: assets/sprites/cast/enemies/<kind>_{walk,act,parts}.png and assets/data/cast_enemies.json
(px of the finished pictures; at = the foot point, for a part its middle; tall = height of the standing figure).
usage: python3 tools/make_enemies.py [name ...]"""
import json, os, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image
from scipy import ndimage
from make_hero import ROOT, SRC, key
import foes_extra

OUT = os.path.join(ROOT, "assets/sprites/cast/enemies/")
# name of the source: kind in the game, height of the pictures in px, one gait cycle in world units, and how it moves
CAST = {
    "walker": {"kind": "walker", "px": 300, "stride": 1.05, "strike_time": 0.5, "breath": 2.2, "bob": 0.03, "rock": 0.03},
    "runner": {"kind": "runner", "px": 300, "stride": 1.9, "strike_time": 0.4, "breath": 4.0, "bob": 0.07, "rock": 0.02},
    "builder": {"kind": "sieve", "px": 330, "stride": 1.0, "strike_time": 0.55, "breath": 2.0, "bob": 0.03, "rock": 0.03},
    "digger": {"kind": "hooded", "px": 340, "stride": 0.95, "strike_time": 0.6, "breath": 1.8, "bob": 0.03, "rock": 0.025},
    "spitter": {"kind": "spitter", "px": 300, "stride": 1.0, "strike_time": 0.5, "breath": 2.6, "bob": 0.03, "rock": 0.045},
    "butcher": {"kind": "krasnukh", "px": 370, "stride": 1.05, "strike_time": 0.8, "breath": 1.6, "bob": 0.05, "rock": 0.025},
    "boss": {"kind": "boss", "px": 430, "stride": 1.15, "strike_time": 0.7, "breath": 1.5, "bob": 0.04, "rock": 0.015},
    "hound": {"kind": "hound", "px": 210, "stride": 2.1, "strike_time": 0.5, "breath": 3.6, "bob": 0.06, "rock": 0.03},
    "diver": {"kind": "diver", "px": 380, "stride": 1.15, "strike_time": 0.8, "breath": 1.6, "bob": 0.03, "rock": 0.02},
    "soldier": {"kind": "soldier", "px": 320, "stride": 1.3, "strike_time": 0.4, "breath": 2.2, "bob": 0.03, "rock": 0.02},
    "third": {"kind": "third", "px": 440, "stride": 1.6, "strike_time": 0.7, "breath": 1.8, "bob": 0.0, "rock": 0.0, "float": 0.1},
    "coffin": {"kind": "coffin", "px": 350, "stride": 1.3, "strike_time": 0.6, "breath": 1.8, "bob": 0.06, "rock": 0.05},
    "bride": {"kind": "bride", "px": 370, "stride": 2.0, "strike_time": 0.6, "breath": 2.0, "bob": 0.0, "rock": 0.02, "float": 0.28},
    "granny": {"kind": "granny", "px": 260, "stride": 1.2, "strike_time": 0.5, "breath": 2.4, "bob": 0.03, "rock": 0.015},
    "guard": {"kind": "guard", "px": 330, "stride": 1.2, "strike_time": 0.5, "breath": 2.0, "bob": 0.03, "rock": 0.02},
    "screamer": {"kind": "screamer", "px": 310, "stride": 1.6, "strike_time": 0.8, "breath": 3.4, "bob": 0.05, "rock": 0.02},
    "gasman": {"kind": "gasman", "px": 320, "stride": 1.4, "strike_time": 0.45, "breath": 2.8, "bob": 0.04, "rock": 0.03},
    "survivor": {"kind": "survivor", "px": 300, "stride": 2.3, "strike_time": 0.4, "breath": 3.0, "bob": 0.05, "rock": 0.0},
    "mech": {"kind": "mech", "px": 500, "recoil": 60, "return": 0.3, "stride": 2.6, "strike_time": 0.3, "breath": 2.0, "bob": 0.05, "rock": 0.012},      # the robot of src/gear.gd
}
PARTS = (("walker", "runner", "builder"), ("digger", "butcher"), ("boss", "bride"), ("guard", "screamer", "gasman"), ("digger", "coffin"), ("spitter", "suitcase"), ("hound", "soldier"), ("diver", "third"), ("bride", "granny")) + foes_extra.PARTS
CAST.update({k: dict(f["gait"], kind=k, px=f["px"]) for k, f in foes_extra.FOES.items()})
FIXES = os.path.join(SRC, "enemy_fixes.json")
SIZES = os.path.join(SRC, "enemy_sizes.json")


def cut(path):
    """The picture without its flat magenta or green ground."""
    im = Image.open(path).convert("RGB")
    a = np.asarray(im)
    bg = np.median(a[:12].reshape(-1, 3), 0)
    if bg[1] < 128:
        return key(path)
    f = a.astype(float)
    k = f[..., 1] - np.maximum(f[..., 0], f[..., 2])
    lab, n = ndimage.label(k > 90)
    size = ndimage.sum(k > 90, lab, range(1, n + 1))
    hard = np.isin(lab, np.nonzero(size > 5)[0] + 1)
    near = ndimage.binary_dilation(hard, iterations=4)
    al = np.where(near, np.clip(1 - (k - 8) / 190, 0, 1), 1.0)
    al[hard] = 0
    f[..., 1] = np.where(near, np.minimum(f[..., 1], np.maximum(f[..., 0], f[..., 2]) + 6), f[..., 1])
    e = near & ~hard
    f[e] = f[e] * 0.45 + 6
    return np.dstack([f, al * 255]).clip(0, 255).astype(np.uint8)


def cut_green(path):
    """A picture with green things in it on the green ground: only the ground's own flat colour goes, joined to the edge or a clean hole."""
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    dist = np.abs(a - np.array([0, 255, 0])).max(2)
    lab, n = ndimage.label(dist < 70)
    ids = range(1, n + 1)
    size, wild = ndimage.sum(dist < 70, lab, ids), ndimage.maximum(ndimage.uniform_filter(dist, 9), lab, ids)
    rim = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])))
    calm = ndimage.mean(dist, lab, ids)
    hard = np.isin(lab, [i for i in ids if i in rim or (size[i - 1] > 60 and calm[i - 1] < 16)])
    near = ndimage.binary_dilation(hard, iterations=3) & ~hard
    al = np.where(near, np.clip(dist / 200, 0, 1), 1.0)
    al[hard] = 0
    a[near] = a[near] * 0.25 + 6                       # the rim of the figure is its black line
    return np.dstack([a, al * 255]).clip(0, 255).astype(np.uint8)


def no_floor(a):
    """Rubs out the thin ground line that some walks came with: dark pixels with nothing right above or below them."""
    solid = a[..., 3] > 60
    lone = solid & ~np.roll(solid, 6, 0) & ~np.roll(solid, -6, 0)
    rows = np.nonzero(ndimage.binary_opening(lone, np.ones((1, 40))).sum(1) > a.shape[1] * 0.12)[0]
    for y in rows:
        a[y, :, 3] = 0
    for y in sorted({q for r in rows for q in (r - 2, r - 1, r + 1, r + 2)} - set(rows)):
        a[y, lone[y] | (a[y, :, 3] < 200), 3] = 0
    return a


def figures(a, count, rows):
    """The figures in reading order with their top and bottom on the sheet; crumbs go to the figure next to them."""
    solid = a[..., 3] > 40
    lab, n = ndimage.label(ndimage.binary_dilation(solid, iterations=3))
    size = ndimage.sum(solid, lab, range(1, n + 1))
    big = np.argsort(-size)[:count] + 1
    boxes = ndimage.find_objects(lab)
    own = np.zeros(n + 1, int)
    own[big] = big
    for i in range(1, n + 1):
        if own[i] or size[i - 1] < 12:
            continue
        s = boxes[i - 1]
        def gap(j):
            t = boxes[j - 1]
            return max(0, s[1].start - t[1].stop, t[1].start - s[1].stop) + max(0, s[0].start - t[0].stop, t[0].start - s[0].stop)
        j = min(big, key=gap)
        if gap(j) < 40:
            own[i] = j
    who = own[lab]
    out = []
    for j in big:
        ys, xs = np.nonzero((who == j) & (a[..., 3] > 8))
        s = (slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1))
        p = a[s].copy()
        p[who[s] != j, 3] = 0
        out.append((p, s[1].start, s[0].start, s[0].stop))
    out.sort(key=lambda f: (f[2] + f[3]) / 2)
    per = count // rows
    return [f for r in range(rows) for f in sorted(out[r * per:(r + 1) * per], key=lambda f: f[1])]


def middle(p, top, bottom):
    """Mean x of the opaque pixels between two shares of the height."""
    m = p[round(p.shape[0] * top):max(1, round(p.shape[0] * bottom)), :, 3] > 120
    return float(np.nonzero(m)[1].mean())


def pack(cells, path, W=1024):
    x = y = row = 0
    at = []
    for im in cells:
        if x + im.width + 2 > W:
            x, y, row = 0, y + row + 2, 0
        at.append((x, y))
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (W, y + row))
    for im, p in zip(cells, at):
        sheet.paste(im, p)
    sheet.save(path, **({"quality": 93, "method": 6} if path.endswith("webp") else {}))
    return at


def small(p, k):
    im = Image.fromarray(p)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def face(name, p):
    """A round portrait for the boss bar and the shop, cut from the standing figure."""
    h = p.shape[0]
    top = Image.fromarray(p)
    q = middle(p, 0.02, 0.2)
    r = h * 0.17
    im = top.crop((round(q - r), round(-h * 0.02), round(q + r), round(r * 2 - h * 0.02))).resize((192, 192), Image.LANCZOS)
    yy, xx = np.mgrid[:192, :192]
    glow = (0.35 + 0.85 * np.clip(1 - np.hypot(xx - 96, yy - 90) / 130, 0, 1))[..., None]
    back = Image.fromarray((np.array([22, 84, 88]) * glow).clip(0, 255).astype(np.uint8)).convert("RGBA")
    back.alpha_composite(im)
    back.convert("RGB").save(os.path.join(ROOT, "assets/ui/avatars/%s.png" % name))


def head(name, p):
    """The head for the bestiary, from the sheet of the loose parts: 128 px on clear ground."""
    im = Image.fromarray(p)
    im.thumbnail((124, 124), Image.LANCZOS)
    out = Image.new("RGBA", (128, 128))
    out.paste(im, ((128 - im.width) // 2, 128 - im.height - 2))
    out.save(os.path.join(ROOT, "assets/ui/heads/%s.png" % name))


def barrels(im):
    """Where the two barrels of the robot lie on a picture: their root (the edge of the red housing), top, gap, bottom."""
    a = np.asarray(im).astype(int)
    solid = a[..., 3] > 120
    w = a.shape[1]
    rows = np.nonzero(solid[:, w - 26:w - 8].any(1))[0]
    top, bottom = rows.min(), rows.max() + 1
    red = (a[..., 0] > 130) & (a[..., 1] < 70) & (a[..., 2] < 80) & solid
    cols = np.nonzero(red[top:bottom, w // 2:].sum(0) > 3)[0]
    inner = solid[top:bottom, w - 26:w - 8].sum(1)
    mid = len(inner) // 4 + int(np.argmin(inner[len(inner) // 4:len(inner) * 3 // 4]))
    return [int(cols.max() + w // 2 + 5), int(top - 3), int(top + mid), int(bottom + 3)]


def build(name):
    c = dict(CAST[name])
    kind, px = c.pop("kind"), c.pop("px")
    fix = json.load(open(FIXES)).get(name, {}) if os.path.exists(FIXES) else {}
    sizes = json.load(open(SIZES)).get(kind, {}) if os.path.exists(SIZES) else {}       # measured by check_sizes.py: how much too big
    out = dict(c, tall=px)
    ext = "webp" if name in foes_extra.FOES else "png"         # the later ones are kept small in the repository too
    if ext != "png":
        out["ext"] = ext
    for sheet in ("walk", "act"):
        a = cut(SRC + "e_%s_%s.webp" % (name, sheet))
        figs = figures(no_floor(a) if sheet == "walk" else a, 8, 2)
        if sheet == "act" and name in ("builder", "digger", "spitter", "boss"):
            face(name, figs[0][0])
        order = fix.get(sheet, list(range(8)))
        figs = [figs[i] for i in order]
        tall = np.median([f[0].shape[0] for f in figs]) if sheet == "walk" else figs[0][0].shape[0]
        k = px / tall * fix.get(sheet + "_scale", 1.0)
        ks = [k / sizes.get(sheet + str(i), 1.0) for i in range(8)]
        cells = [small(f[0], q) for f, q in zip(figs, ks)]
        frames = []
        for i, ((p, _, _, _), im) in enumerate(zip(figs, cells)):
            lying = sheet == "act" and i in (4, 5, 7)
            if name == "bride":                              # hangs by the shoulders: only the rags wave
                q = middle(p, 0.15, 0.5) if not lying else p.shape[1] / 2
            elif lying:
                q = p.shape[1] / 2
            elif sheet == "walk":
                q = middle(p, 0.1, 0.6)
            else:
                q = middle(p, 0.55, 1.0)
            frames.append({"at": [round(q * ks[i], 1), im.height]})
        for f, im, (x, y) in zip(frames, cells, pack(cells, OUT + "%s_%s.%s" % (kind, sheet, ext))):
            f["rect"] = [x, y, im.width, im.height]
            if name == "mech":
                f["gun"] = barrels(im)
        out[sheet] = frames
    if os.path.exists(SRC + "e_%s_torn.webp" % name):        # 18+: battered, but still coming
        figs = figures(cut(SRC + "e_%s_torn.webp" % name), 8, 2)
        if fix.get("lone_foot"):                             # the dead one: a shoe drawn apart from its leg goes
            q = figs[7][0]
            lab, _ = ndimage.label(ndimage.binary_dilation(q[..., 3] > 40, iterations=2))
            q[lab != np.argmax(np.bincount(lab.ravel())[1:]) + 1, 3] = 0
            q = q[:, np.nonzero(q[..., 3].any(0))[0].min():np.nonzero(q[..., 3].any(0))[0].max() + 1]
            figs[7] = (q[np.nonzero(q[..., 3].any(1))[0].min():np.nonzero(q[..., 3].any(1))[0].max() + 1],) + figs[7][1:]
        tall = np.median([f[0].shape[0] for f in figs[:4]])
        k = px / tall * fix.get("torn_scale", 1.0)
        ks = [k / sizes.get("torn" + str(i), 1.0) for i in range(8)]
        cells = [small(f[0], q) for f, q in zip(figs, ks)]
        out["torn"] = [{"at": [round((middle(f[0], 0.1, 0.6) if i in (0, 1, 2, 3, 6) else f[0].shape[1] / 2) * ks[i], 1), im.height], "rect": [x, y, im.width, im.height]}
                       for i, (f, im, (x, y)) in enumerate(zip(figs, cells, pack(cells, OUT + kind + "_torn.png")))]
        figs = figures(cut(SRC + "e_%s_bits.webp" % name), 5, 1)
        k = px * fix.get("bits", 0.34) / figs[1][0].shape[0] / sizes.get("bits", 1.0)      # an arm is a third of the figure
        cells = [small(f[0], k * sizes.get("bits", 1.0) / sizes.get("bits%d" % i, sizes.get("bits", 1.0))) for i, f in enumerate(figs)]
        out["bits"] = [{"at": [im.width / 2, im.height / 2], "rect": [x, y, im.width, im.height]}
                       for im, (x, y) in zip(cells, pack(cells, OUT + kind + "_bits.png", 512))]
    if os.path.exists(SRC + "e_%s_feed.webp" % name):        # on its knees over the fallen; the first figure only gives the scale
        figs = figures(cut(SRC + "e_%s_feed.webp" % name), 4, 1)
        k = px / figs[0][0].shape[0] / sizes.get("act0", 1.0) * fix.get("feed_scale", 1.0)
        cells = [small(f[0], k) for f in figs[1:]]
        out["feed"] = [{"at": [round(middle(f[0], 0.8, 1.0) * k, 1), im.height], "rect": [x, y, im.width, im.height]}
                       for f, im, (x, y) in zip(figs[1:], cells, pack(cells, OUT + kind + "_feed.png"))]
    group = next((g for g in PARTS if name in g), None)
    if group is None:                                        # a survivor never comes to pieces
        return kind, out
    figs = figures(cut(SRC + "e_parts_%s.webp" % "_".join(group)), 4 * len(group), len(group))
    mine = figs[group.index(name) * 4:][:4]
    head(kind, mine[0][0])
    k = px * fix.get("parts", 0.36) / max(mine[0][0].shape[0], mine[0][0].shape[1]) / sizes.get("parts", 1.0)      # the head gives the scale
    cells = [small(f[0], k * sizes.get("parts", 1.0) / sizes.get("parts%d" % i, sizes.get("parts", 1.0))) for i, f in enumerate(mine)]
    out["parts"] = [{"at": [im.width / 2, im.height / 2], "rect": [x, y, im.width, im.height]}
                    for im, (x, y) in zip(cells, pack(cells, OUT + kind + "_parts." + ext, 512))]
    return kind, out


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(ROOT, "assets/data/cast_enemies.json")
    data = json.load(open(path)) if os.path.exists(path) else {}
    with Pool(4) as pool:
        for kind, d in pool.imap_unordered(build, sys.argv[1:] or list(CAST)):
            data[kind] = d
            print(kind)
    for k, (big, _, _, _, _) in foes_extra.SMALL.items():      # the small ones wear the pictures of the big
        data[k] = {"as": big}
    json.dump(dict(sorted(data.items())), open(path, "w"), separators=(",", ":"))
