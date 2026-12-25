#!/usr/bin/env python3
"""Cuts the painted sheets of a titan of the boss hunt for src/titan_art.gd.

    python3 tools/make_titan.py butcher [stoker ...]

Sources: design/art/sources/titan_<id>_{head,torso,arm}.webp on flat magenta: three heads in a row (calm, open, hurt),
one torso without head and arms; arm1 and arm2: three whole arms each (hold, raised, smash / palm, sweep, stump), shoulder ring
at the right; platform. The stoker and the bell have their arms and platform on green.
Output: assets/sprites/titan/<id>_{head,torso,arm}.webp and the rectangles in assets/data/titan.json."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_hero import key, figures
from make_enemies import cut_green
from import_world import STUB

SRC = "design/art/sources/titan_"
OUT = "assets/sprites/titan/"
DATA = "assets/data/titan.json"
WIDE = {"head": 1400, "torso": 1280}      # px of the finished sheets
# world units: how tall the calm head is, how wide the torso and where its top is, how wide the open hand's sheet cell is
SIZE = {"head": {"tall": 3.4}, "torso": {"wide": 9.6, "top": 4.7}}
NAMES = {"head": ["calm", "open", "hurt"], "torso": ["all"]}


def warm(a):
    """The violet skin of the butcher's body gets the colour of his face."""
    rgb = a[..., :3].astype(float) / 255
    v, lo = rgb.max(2), rgb.min(2)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    cold = (np.clip((np.minimum(r, b) - g) / 0.04, 0, 1) * np.clip((b - 0.9 * r) / 0.05, 0, 1))[..., None]      # violet: skin and its rim light
    skin = v[..., None] * np.array([1.0, 0.74, 0.66]) * 1.04
    a = a.copy()
    a[..., :3] = ((rgb * (1 - cold) + skin.clip(0, 1) * cold) * 255).astype(np.uint8)
    return a


def match(a, who, part):
    """The skin of a painted arm gets the colour of the skin of the body it hangs on."""
    rgb = a[..., :3].astype(float) / 255
    v = rgb.max(2)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    violet = np.clip((np.minimum(r, b) - g) / 0.05, 0, 1) * np.clip((b - 0.7 * r) / 0.08, 0, 1)
    if who == "butcher":
        w, skin = violet, v[..., None] * np.array([0.92, 0.70, 0.62])
    elif who == "king":                                                      # grey stone -> the pale violet of his face
        w, skin = np.clip((0.16 - (v - rgb.min(2))) / 0.06, 0, 1) * np.clip((v - 0.3) / 0.15, 0, 1), v[..., None] * np.array([0.88, 0.74, 0.96])
    elif who == "stoker" and part == "arm2":                                 # as dark as the first sheet
        w, skin = violet, v[..., None] * np.array([0.60, 0.48, 0.66])
    else:
        return a
    a = a.copy()
    a[..., :3] = ((rgb * (1 - w[..., None]) + skin.clip(0, 1) * w[..., None]) * 255).astype(np.uint8)
    return a


# the shoulder ring of the torso: from the middle and from the top, world units
SHOULDER = {"butcher": [4.3, -2.35], "stoker": [4.2, -2.2], "king": [4.15, -2.1], "bell": [4.25, -2.3]}
# the piece of the platform between two equal posts, share of 768: it is repeated until the platform is as long as the arena
SPAN = {"butcher": (236, 524), "stoker": (288, 481), "king": (229, 521), "bell": (270, 500)}


def picture(who, part):
    a = key(SRC + "%s_%s.webp" % (who, part)) if who in ("butcher", "king") or part in ("head", "torso") else cut_green(SRC + "%s_%s.webp" % (who, part))
    if part in ("arm1", "arm2"):
        return match(a, who, part)
    return warm(a) if who == "butcher" and part == "torso" else a


def pack(who, part, figs, names, wide):
    k = min(1.0, wide / sum(f.shape[1] + 4 for f in figs))
    ims = [Image.fromarray(f) for f in figs]
    ims = [im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS) for im in ims]
    out = Image.new("RGBA", (sum(im.width + 4 for im in ims), max(im.height for im in ims)))
    d, x = {}, 0
    for name, im in zip(names, ims):
        out.paste(im, (x, 0))
        d[name] = [x, 0, im.width, im.height]
        x += im.width + 4
    os.makedirs(OUT, exist_ok=True)
    path = OUT + "%s_%s.webp" % (who, part)
    out.save(path, quality=88, method=6)
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w").write(STUB % 0.86)
    print("%-8s %-6s %s %s" % (who, part, out.size, os.path.getsize(path)))
    return d, ims


def arms(who):
    """Six whole arms, each painted in one piece; for each where the shoulder ring and where the hand is, px in the cell."""
    figs = figures(picture(who, "arm1"), 3, row=True) + figures(picture(who, "arm2"), 3, row=True)
    names = ["hold", "raised", "smash", "palm", "sweep", "stump"]
    d, ims = pack(who, "arm", figs, names, 2000)
    for name, im in zip(names, ims):
        a = np.asarray(im)[..., 3] > 60
        h, w = a.shape
        low = name == "raised"                                              # the ring is at the right end, above or below the hand
        half = a[int(h * 0.5):] if low else a[:int(h * 0.5)]
        ys, xs = np.nonzero(half)
        right = xs.max()
        ys = ys[xs > right - w * 0.06]
        d[name] += [round(right - w * 0.1), int((ys.min() + ys.max()) / 2) + (int(h * 0.5) if low else 0)]
        if name == "raised":
            xs = np.nonzero(a[: int(h * 0.25)].any(0))[0]
            d[name] += [int((xs.min() + xs.max()) / 2), round(h * 0.14)]
        else:
            xs = np.nonzero(a[int(h * 0.8):].any(0))[0]
            d[name] += [int((xs.min() + xs.max()) / 2), round(h * 0.95)]
    d["tall"] = d["hold"][3]
    return d


def pads():
    """The four shoulder plates of one sheet, each into its own small file: they cover the joint of the arm and the body."""
    figs = figures(key(SRC + "pads.webp"), 4, row=True)
    for who, f in zip(("butcher", "stoker", "king", "bell"), figs):
        pack(who, "pad", [f], ["all"], 260)


def platform(who):
    """The hanging platform; "top": the middle of the surface the hero walks on, px from the top."""
    a = picture(who, "platform").copy()
    rgb = a[..., :3].astype(int)                                              # nothing on the platforms is as green as the ground
    a[(rgb[..., 1] > 110) & (rgb[..., 1] > 1.7 * np.maximum(rgb[..., 0], rgb[..., 2])), 3] = 0
    ys, xs = np.nonzero(a[..., 3] > 60)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    solid = (a[..., 3] > 60)[:, int(a.shape[1] * 0.2):int(a.shape[1] * 0.8)].mean(1)
    first = int(np.nonzero(solid > 0.9)[0][0])
    d, ims = pack(who, "platform", [a], ["all"], 1536)
    w = ims[0].width
    return {"all": d["all"], "top": round((first + 34) * w / a.shape[1]), "again": [round(x * w / 768) for x in SPAN[who]]}


if __name__ == "__main__":
    data = json.load(open(DATA)) if os.path.exists(DATA) else {}
    pads()
    for who in sys.argv[1:]:
        old = data.get(who, {})
        for part in ("head", "torso"):
            d, _ = pack(who, part, figures(picture(who, part), len(NAMES[part]), row=True), NAMES[part], WIDE[part])
            old[part] = dict(SIZE[part], **d)
        old["torso"]["arm"] = SHOULDER[who]
        old["arm"] = arms(who)
        old["platform"] = platform(who)
        old["pad"] = {"wide": 2.0}
        data[who] = old
    json.dump(data, open(DATA, "w"), ensure_ascii=False, indent=1)
