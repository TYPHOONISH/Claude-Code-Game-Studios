"""Builds the skinned 2D rigs (mesh + bones + weights) of the zombies and the hero.

Every zombie is drawn as a sheet of loose parts (design/art/sources/ch_<name>.webp): the whole figure for
reference, head, shouting head, torso with a hem that hangs like a skirt, two arms, one leg in profile. The legs stand
behind the skirt, so no joint is ever seen. Everything is packed into one atlas and a grid mesh is laid
over every part. Each vertex carries two bones and one weight, so limbs bend softly at the joints.

Output: assets/sprites/rigs/<name>.json + <name>_<state>.png   (read by src/soft_rig.gd)
Run:    python3 tools/make_rigs.py      Needs numpy, Pillow, opencv-python-headless, scipy.
"""
import json
import os
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
from import_art import key, pieces_at, size

OUT = "assets/sprites/rigs/"
CELL = 16          # mesh cell, px
W, SOLE, MID, TALL = 640, 600, 320, 575                    # canvas width, ground line, body axis, height of the figure
FAR = 0.7                                                  # the far leg is drawn darker

# Zombies. Sizes are factors on the sheet's own scale; places are fractions of the part they lie on.
# hip: where the legs hang in the torso; arms: shoulders on the torso; neck: on the head / on the torso;
# hair: springy places of the head, centre and radius in px. The second picture state is the shouting head.
RIGS = {
    "walker": {"head": 1.0, "torso": 0.8, "arm": 0.8, "leg": 0.68, "hip": 0.7, "stand": 0.17, "arms": ((0.3, 0.27), (0.7, 0.27)),
               "neck": ((0.55, 0.92), (0.47, 0.1)), "hair": [(0.08, 0.6, 50), (0.45, 0.06, 60), (0.93, 0.6, 55)]},
    "builder": {"head": 1.0, "torso": 0.68, "arm": 0.72, "leg": 0.62, "hip": 0.74, "stand": 0.17, "arms": ((0.2, 0.2), (0.8, 0.2)),
                "neck": ((0.55, 0.93), (0.42, 0.1)), "hair": [(0.88, 0.85, 40)]},
    "runner": {"head": 1.0, "torso": 0.72, "arm": 0.8, "leg": 0.66, "hip": 0.74, "stand": 0.16, "arms": ((0.24, 0.3), (0.78, 0.3)),
               "neck": ((0.55, 0.93), (0.45, 0.14)), "hair": [(0.08, 0.6, 50), (0.45, 0.08, 60), (0.93, 0.7, 55)]},
    "butcher": {"head": 1.25, "torso": 0.9, "arm": 0.9, "leg": 0.76, "hip": 0.76, "stand": 0.2, "arms": ((0.15, 0.22), (0.85, 0.22)),
                "neck": ((0.48, 0.9), (0.47, 0.1)), "hair": [(0.9, 0.78, 40)]},
    "digger": {"head": 1.0, "torso": 0.74, "arm": 0.78, "leg": 0.68, "hip": 0.72, "stand": 0.15, "arms": ((0.3, 0.24), (0.7, 0.24)),
               "neck": ((0.42, 0.95), (0.42, 0.08)), "hair": [(0.08, 0.75, 42), (0.93, 0.75, 55)]},
    "spitter": {"head": 1.0, "torso": 0.74, "arm": 0.78, "leg": 0.68, "hip": 0.74, "stand": 0.15, "arms": ((0.24, 0.26), (0.76, 0.26)),
                "neck": ((0.52, 0.93), (0.45, 0.08)), "hair": []},
    "boss": {"head": 1.3, "torso": 0.84, "arm": 1.12, "leg": 0.86, "hip": 0.74, "stand": 0.17, "arms": ((0.22, 0.2), (0.76, 0.2)),
             "neck": ((0.48, 0.93), (0.45, 0.12)), "hair": [(0.06, 0.7, 45), (0.93, 0.7, 50)]},
}


def chibi(name, rig):
    """Puts the loose parts together: layers from back to front and the bones that move them."""
    ps = sorted((p for p in pieces_at(key("ch_" + name, "m" if name == "spitter" else "g"), 1) if p[0].width * p[0].height > 9000), key=lambda p: p[1])
    assert len(ps) == 7, "%s: %d parts" % (name, len(ps))
    _, head, shout, torso, arm_b, arm_f, leg = [p[0] for p in ps]
    raw = lambda im, f: im.height * rig[f]                  # height of the figure once put together, on the sheet's scale
    k0 = TALL / (0.9 * raw(leg, "leg") + (rig["hip"] - rig["neck"][1][1]) * raw(torso, "torso") + rig["neck"][0][1] * raw(head, "head"))
    part = {n: size(im, im.width * k0 * rig[f], im.height * k0 * rig[f]) for n, im, f in
            (("head", head, "head"), ("shout", shout, "head"), ("torso", torso, "torso"), ("arm_b", arm_b, "arm"), ("arm_f", arm_f, "arm"), ("leg", leg, "leg"))}
    leg, tor, hd = part["leg"], part["torso"], part["head"]
    top = SOLE - leg.height
    hip_y = top + 0.1 * leg.height
    tx, ty = MID - tor.width / 2, hip_y - rig["hip"] * tor.height
    on = lambda f: (tx + f[0] * tor.width, ty + f[1] * tor.height)
    layers, parts, soft = [], [], []

    def put(im, x, y, shade=1.0):
        c = Image.new("RGBA", (W, SOLE + 6))
        c.alpha_composite(im, (max(0, round(x)), max(0, round(y))))
        a = np.asarray(c).copy()
        a[..., :3] = (a[..., :3] * shade).astype(np.uint8)
        layers.append(a)

    al = np.asarray(leg)[..., 3] > 60
    mid = lambda f: float(np.mean(np.where(al[int(leg.height * f)])[0]))
    for n, side, shade in (("leg_b", 1, FAR), ("leg_f", -1, 1.0)):
        x = MID + side * rig["stand"] * tor.width
        x0 = x - mid(0.12)
        put(leg, x0, top, shade)
        at = lambda f: (round(x0 + mid(f)), round(top + leg.height * f))
        parts.append((n, None, [(n + "1", round(x), round(hip_y)), (n + "2",) + at(0.45), (n + "3",) + at(0.76)], "root", (at(0.76)[0] - 30, SOLE - 6)))

    def arm(n, f):
        im = part[n]
        x, y = on(f)
        x0, y0 = x - im.width / 2, y - 0.13 * im.height
        put(im, x0, y0)
        a = np.asarray(im)[..., 3] > 60
        c = lambda v: (round(x0 + float(np.mean(np.where(a[int(im.height * v)])[0]))), round(y0 + v * im.height))
        parts.append((n, None, [(n + "1",) + c(0.13), (n + "2",) + c(0.44), (n + "3",) + c(0.7)], "chest", c(0.97)))

    arm("arm_b", rig["arms"][0])
    put(tor, tx, ty)
    parts.append(("torso", None, [("root", MID, round(hip_y)), ("chest", MID, round(ty + 0.5 * tor.height))], "", (MID, round(ty))))
    for n, side in (("hem1", -1), ("hem2", 1)):
        soft.append((n, "root", "torso", (MID + side * 0.12 * tor.width, round(ty + 0.55 * tor.height)), (MID, ty + 0.55 * tor.height, ty + tor.height, 0.4 * tor.width), side))
    nx, ny = on(rig["neck"][1])
    hx, hy = nx - rig["neck"][0][0] * hd.width, ny - rig["neck"][0][1] * hd.height
    put(part["shout"], hx + (hd.width - part["shout"].width) / 2, hy + hd.height - part["shout"].height)
    loud = layers.pop()
    put(hd, hx, hy)
    parts.append(("head", None, [("head", round(nx), round(ny))], "chest", (round(nx - 20), round(hy))))
    q = lambda f: (hx + f[0] * hd.width, hy + f[1] * hd.height)
    for i, h in enumerate(rig["hair"]):
        cx, cy = q(h)
        soft.append(("hair%d" % (i + 1), "head", "head", (round(cx + (nx - cx) * 0.4), round(cy + (hy + hd.height * 0.5 - cy) * 0.6)), (cx, cy), h[2]))
    arm("arm_f", rig["arms"][1])
    return [layers, layers[:4] + [loud] + layers[5:]], {"parts": parts, "soft": soft, "feet": MID}


# Monsters with a body plan of their own. Items of the sheet count from 1 (0 is the whole figure). A layer, back to front:
# part, item (and the one for the angry picture), height px, anchor on the item, its place on the canvas, shade, mirrored,
# bones as fractions of the item, tip, parent. "tail": bones below the hips; "hair": bone, parent, part, item place, radius.
def spider_leg(n, x, y, h, shade, flip):
    return (n, 4, h, (0.85, 0.5), (x, y), shade, flip, [(n + "1", 0.85, 0.5), (n + "2", 0.42, 0.04), (n + "3", 0.08, 0.86)], (0.0, 1.0), "root")


def hanging_arm(n, item, h, x, y, shade=1.0):
    return (n, item, h, (0.5, 0.13), (x, y), shade, False, [(n + "1", 0.5, 0.13), (n + "2", 0.5, 0.44), (n + "3", 0.5, 0.7)], (0.5, 0.97), "chest")


def stub(n, item, h, x, shade):
    return (n, item, h, (0.62, 1.0), (x, SOLE), shade, False, [(n + "1", 0.62, 0.1), (n + "2", 0.58, 0.36), (n + "3", 0.62, 0.62)], (0.1, 0.9), "root")


MONSTERS = {
    "suitcase": {"items": 5, "feet": 320, "plan": [
        stub("leg_b", 4, 84, 385, FAR), stub("leg_f", 4, 84, 275, 1.0), hanging_arm("arm_b", 3, 225, 176, 376, 0.85),
        ("head", 1, 268, (0.0, 1.0), (150, 366), 1.0, False, [("head", 0.9, 0.93)], (0.1, 0.3), "chest"),
        ("torso", 2, 212, (0.5, 1.0), (320, 530), 1.0, False, [("root", 0.5, 0.92), ("chest", 0.5, 0.5)], (0.5, 0.0), ""),
        hanging_arm("arm_f", 3, 225, 452, 376)], "hair": []},
    "coffin": {"items": 4, "feet": 320, "plan": [
        hanging_arm("arm_b", 3, 265, 176, 300, 0.85),
        ("torso", (1, 2), 560, (0.5, 1.0), (320, SOLE), 1.0, False, [("root", 0.45, 0.94), ("chest", 0.5, 0.5)], (0.5, 0.0), ""),
        hanging_arm("arm_f", 3, 265, 442, 300)], "hair": []},
    "bride": {"items": 6, "feet": 320, "plan": [
        hanging_arm("arm_b", 5, 165, 288, 380, 0.85),
        ("neck", 3, 225, (0.65, 0.95), (322, 365), 1.0, False, [("neck1", 0.66, 0.9), ("neck2", 0.72, 0.5), ("neck3", 0.4, 0.16)], (0.25, 0.0), "chest"),
        ("torso", 4, 285, (0.44, 0.0), (320, 320), 1.0, False, [("root", 0.45, 0.4), ("chest", 0.45, 0.2)], (0.45, 0.0), ""),
        hanging_arm("arm_f", 5, 165, 352, 380),
        ("head", (1, 2), 225, (0.27, 0.64), (306, 168), 1.0, False, [("head", 0.29, 0.62)], (0.3, 0.0), "neck3")],
        "tail": [("cloth1", 0.46, 0.56), ("cloth2", 0.48, 0.72), ("cloth3", 0.48, 0.86)],
        "hair": [("hair1", (0.95, 0.78), 60), ("hair2", (0.72, 0.6), 55), ("hair3", (0.06, 0.66), 45), ("hair4", (0.48, 0.9), 45)]},
    "granny": {"items": 5, "feet": 340, "plan": [
        spider_leg("leg_c", 282, 500, 200, FAR, False), spider_leg("leg_d", 395, 500, 200, FAR, True), spider_leg("leg_e", 462, 505, 185, FAR, True),
        ("torso", 3, 335, (0.5, 1.0), (365, 535), 1.0, False, [("root", 0.5, 0.75), ("chest", 0.35, 0.5)], (0.2, 0.2), ""),
        spider_leg("leg_g", 355, 505, 195, 1.4, False), spider_leg("leg_f", 245, 495, 210, 1.4, False), spider_leg("leg_b", 440, 495, 210, 1.4, True),
        ("head", (1, 2), 300, (0.75, 0.85), (300, 340), 1.0, False, [("head", 0.75, 0.75)], (0.4, 0.2), "chest")],
        "hair": [("hair1", (0.76, 0.12), 55)]},
}


def monster(name, m):
    """Lays the parts of a monster on the canvas; returns both pictures of every layer and the bones."""
    ps = sorted((p for p in pieces_at(key("ch_" + name), 1) if p[0].width * p[0].height > 9000), key=lambda p: p[1])
    assert len(ps) == m["items"], "%s: %d parts" % (name, len(ps))
    states, parts, box = [[], []], [], {}
    for n, item, h, anchor, place, shade, flip, chain, tip, parent in m["plan"]:
        pair = item if isinstance(item, tuple) else (item, item)
        for st, it in enumerate(pair):
            im = ps[it][0]
            w0, h0 = size(ps[pair[0]][0], ps[pair[0]][0].width * h / ps[pair[0]][0].height, h).size
            im = size(im, w0, h0)
            if flip:
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            ax = 1 - anchor[0] if flip else anchor[0]
            x0, y0 = place[0] - ax * w0, place[1] - anchor[1] * h0
            c = Image.new("RGBA", (W + 40, SOLE + 6))
            c.alpha_composite(im, (max(0, round(x0)), max(0, round(y0))))
            a = np.asarray(c).copy()
            a[..., :3] = (a[..., :3] * shade).clip(0, 255).astype(np.uint8)
            states[st].append(a)
        box[n] = (x0, y0, w0, h0)
        at = lambda fx, fy: (round(x0 + (1 - fx if flip else fx) * w0), round(y0 + fy * h0))
        parts.append((n, None, [(b,) + at(fx, fy) for b, fx, fy in chain], parent, at(*tip)))
    rig = {"parts": parts, "soft": [], "feet": m["feet"]}
    if "tail" in m:
        x0, y0, w0, h0 = box["torso"]
        rig["tail"] = [(b, round(x0 + fx * w0), round(y0 + fy * h0)) for b, fx, fy in m["tail"]]
        rig["tail_tip"] = (round(x0 + m["tail"][-1][1] * w0), round(y0 + h0))
    x0, y0, w0, h0 = box.get("head", (0, 0, 0, 0))
    hx, hy = next((p[2][0][1:] for p in parts if p[0] == "head"), (0, 0))
    for b, f, r in m["hair"]:
        cx, cy = x0 + f[0] * w0, y0 + f[1] * h0
        rig["soft"].append((b, "head", "head", (round(cx + (hx - cx) * 0.5), round(cy + (y0 + h0 * 0.4 - cy) * 0.6)), (cx, cy), r))
    two = any(isinstance(l[1], tuple) for l in m["plan"])
    return (states if two else states[:1]), rig


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def weights(v, part, soft, ids, tail=None):
    """(bone a, bone b, weight of b) for one vertex."""
    if tail and part[0] == "torso" and v[1] > (part[2][0][2] + tail[0][0][2]) / 2:
        return weights(v, ("tail", None, tail[0], "root", tail[1]), [], ids)
    _, _, chain, parent = part[:4]
    tip = part[-1]
    p = np.array(v, float)
    pts = [np.array(c[1:], float) for c in chain] + [np.array(tip, float)]
    a = b = parent or chain[0][0]
    t = 0.0
    for i, c in enumerate(chain):
        if i == 0 and not parent:
            a = b = c[0]
            continue
        d1 = pts[i + 1] - pts[i]
        d1 = d1 / np.linalg.norm(d1)
        if i:
            d0 = pts[i] - pts[i - 1]
            d1 = d1 + d0 / np.linalg.norm(d0)
            d1 /= max(np.linalg.norm(d1), 1e-6)
        seg = np.linalg.norm(pts[i + 1] - pts[i])
        r = min(26.0, 0.42 * seg)
        k = float(smooth((np.dot(p - pts[i], d1) + r) / (2 * r)))
        if k <= 0.0:
            break
        a, b, t = (chain[i - 1][0] if i else parent), c[0], k
    if part[0].startswith("leg") and p[1] > pts[-2][1] + 4:    # the shoe is stiff, or the heel tears into a thread
        a, b, t = chain[-1][0], chain[-1][0], 0.0
    best = 0.0
    for s in soft:
        if s[2] != part[0]:
            continue
        if s[0].startswith("hem"):                          # the skirt: grows from the hips down, one bone a side
            (x, y0, y1, half), side = s[4], s[5]
            k = float(smooth((p[1] - y0) / (y1 - y0)) * np.clip((p[0] - x) * side / half, 0, 1))
            if k > 0.02:
                a, b, t = s[1], s[0], k
            continue
        k = float(smooth(1.0 - np.linalg.norm(p - np.array(s[4])) / s[5]))
        if k > best and k > 0.02:
            best, a, b, t = k, s[1], s[0], k
    return ids[a], ids[b], round(t, 3)


# The hero: drawn at his final size, so guns.json and gun_rig.gd can use the same pixels. Near hand = arm_b, far = arm_f.
# item of the sheet, factor on the sheet's scale
HERO = {"head": (1, 0.605), "torso": (2, 0.63), "arm_b": (3, 0.5), "arm_f": (4, 0.5), "leg_f": (5, 0.47), "leg_b": (6, 0.47)}
HERO_SOLE, HERO_MID = 440, 205
HERO_SKINS = {"": 0, "neon": 175, "toxic": 110, "gold": 48}    # the red of the clothes turned by so many degrees
HERO_HEM = 0.795                                               # the jacket ends here, the trousers below lie under the legs


def recolour(im, deg):
    """Turns the hue of the saturated reds; skin, hair and greys stay."""
    a = np.asarray(im).copy()
    hsv = cv2.cvtColor(a[..., :3], cv2.COLOR_RGB2HSV)
    h, s, v = hsv[..., 0].astype(int) * 2, hsv[..., 1], hsv[..., 2]
    red = ((h < 14) | (h > 335)) & (s > 128) & (v > 64)
    hsv[..., 0] = np.where(red, ((h + deg) % 360) // 2, hsv[..., 0])
    a[..., :3] = np.where(red[..., None], cv2.cvtColor(hsv, cv2.COLOR_HSV2RGB), a[..., :3])
    return Image.fromarray(a)


def hero():
    ps = sorted((p for p in pieces_at(key("ch_hero"), 1) if p[0].width * p[0].height > 9000), key=lambda p: p[1])
    assert len(ps) == 7, "hero: %d parts" % len(ps)
    im = {n: size(ps[i][0], ps[i][0].width * f, ps[i][0].height * f) for n, (i, f) in HERO.items()}
    layers, parts, places = [], [], {}

    def put(n, pic, anchor, place, chain, tip, parent, shade=1.0):
        x0, y0 = round(place[0] - anchor[0] * pic.width), round(place[1] - anchor[1] * pic.height)
        c = Image.new("RGBA", (470, HERO_SOLE + 6))
        c.alpha_composite(pic, (x0, y0))
        a = np.asarray(c).copy()
        a[..., :3] = (a[..., :3] * shade).astype(np.uint8)
        layers.append(Image.fromarray(a))
        at = lambda fx, fy: (round(x0 + fx * pic.width), round(y0 + fy * pic.height))
        places[n] = at
        parts.append((n, None, [(b,) + at(fx, fy) for b, fx, fy in chain], parent, at(*tip)))

    def part_of(pic, y0, y1):
        a = np.asarray(pic).copy()
        a[:round(y0 * pic.height), :, 3] = 0
        a[round(y1 * pic.height):, :, 3] = 0
        return Image.fromarray(a)

    def sleeve(pic, x0, x1):
        """Opens the shoulder: no outline from x0 to x1 at the top, the cloth runs into the jacket."""
        a = np.asarray(pic).copy()
        h, w = a.shape[:2]
        rim = ndimage.distance_transform_edt(np.pad(a[..., 3] > 90, 1))[1:-1, 1:-1] < 6.5
        yy, xx = np.mgrid[0:h, 0:w]
        gone = rim & (yy < 0.33 * h) & (xx >= x0 * w) & (xx <= x1 * w)
        a[..., 3] = (a[..., 3] * (1 - ndimage.gaussian_filter(gone.astype(float), 0.8))).astype(np.uint8)
        a[gone, 3] = 0
        return Image.fromarray(a)

    im["arm_b"], im["arm_f"] = sleeve(im["arm_b"], 0.25, 1.0), sleeve(im["arm_f"], 0.0, 0.62)
    hood = np.asarray(part_of(im["torso"], 0.0, 0.46)).copy()   # the grey hood lies over the near shoulder
    grey = (hood[..., 3] > 60) & (hood[..., :3].min(2) > 100)
    grey[:, round(0.6 * hood.shape[1]):] = False
    lab, _ = ndimage.label(ndimage.binary_closing(grey, iterations=2))
    lab[:, round(0.5 * hood.shape[1]):] = 0
    grey = lab == np.argmax(np.bincount(lab.ravel())[1:]) + 1
    hood[..., 3] = np.where(ndimage.binary_dilation(ndimage.binary_fill_holes(grey), iterations=5), hood[..., 3], 0)
    hood = Image.fromarray(hood)
    im["hood"] = size(hood, hood.width * 1.16, hood.height * 1.16)   # wide, as on the character picture
    leg = lambda n: [(n + "1", 0.52, 0.16), (n + "2", 0.5, 0.44), (n + "3", 0.4, 0.72)]
    arm = lambda n: [(n + "1", 0.5, 0.14), (n + "2", 0.48, 0.46)]
    hips = (0.5, 0.78)
    chest = [("root", 0.5, 0.82), ("chest", 0.5, 0.6)]
    put("hips", part_of(im["torso"], 0.74, 1.0), hips, (206, 311), [], (0.5, 1.0), "root")
    put("leg_b", im["leg_b"], (0.52, 0.16), (248, 301), leg("leg_b"), (0.9, 0.95), "root", 0.88)
    put("leg_f", im["leg_f"], (0.52, 0.16), (166, 301), leg("leg_f"), (0.9, 0.95), "root")
    put("torso", part_of(im["torso"], 0.0, HERO_HEM), hips, (206, 311), chest, (0.5, 0.1), "")
    # the fists are parts of their own: a hand that holds something is another picture (assets/sprites/hands)
    put("hand_f", part_of(im["arm_f"], 0.6, 1.0), (0.5, 0.14), (260, 232), [], (0.5, 1.0), "arm_f2")
    put("arm_f", part_of(im["arm_f"], 0.0, 0.685), (0.5, 0.14), (260, 232), arm("arm_f"), (0.48, 0.82), "chest")
    put("hand_b", part_of(im["arm_b"], 0.6, 1.0), (0.5, 0.14), (150, 240), [], (0.5, 1.0), "arm_b2")
    put("arm_b", part_of(im["arm_b"], 0.0, 0.685), (0.5, 0.14), (150, 240), arm("arm_b"), (0.48, 0.82), "chest")
    put("hood", im["hood"], (0.3, 0.28), (165, 206), [], (0.5, 0.1), "chest")
    put("head", im["head"], (0.55, 0.9), (214, 184), [("head", 0.55, 0.92)], (0.5, 0.2), "chest")
    names = [q[0] for q in parts]                            # the hood is also drawn over the gun: never over the face
    face = ndimage.binary_erosion(np.asarray(layers[names.index("head")])[..., 3] > 60, iterations=3)
    h = np.asarray(layers[names.index("hood")]).copy()
    h[face, 3] = 0
    layers[names.index("hood")] = Image.fromarray(h)
    at, (hx, hy) = places["head"], (214, 188)
    soft = []
    for i, (fx, fy, r) in enumerate([(0.12, 0.4, 62), (0.12, 0.72, 55), (0.68, 0.06, 52), (0.95, 0.36, 55), (0.3, 0.1, 50)]):
        cx, cy = at(fx, fy)
        soft.append(("hair%d" % (i + 1), "head", "head", (round(cx + (hx - cx) * 0.45), round(cy + (at(0, 0.5)[1] - cy) * 0.5)), (cx, cy), r))
    bare = ("head", "hand_b", "hand_f")
    states = [[np.asarray(recolour(l, d) if d and n not in bare else l) for n, l in zip(names, layers)] for d in HERO_SKINS.values()]
    return states, {"parts": parts, "soft": soft, "feet": HERO_MID}


def build(name, rig):
    if name == "hero":
        states, rig = hero()
    elif name in MONSTERS:
        states, rig = monster(name, rig)
    else:
        states, rig = chibi(name, rig)
    h, w = states[0][0].shape[:2]
    bones, ids = [], {}

    def add(n, parent, x, y):
        ids[n] = len(bones)
        bones.append({"name": n, "parent": ids.get(parent, -1), "x": x, "y": y})

    torso = [p for p in rig["parts"] if p[0] == "torso"][0]
    for i, c in enumerate(torso[2]):
        add(c[0], torso[2][i - 1][0] if i else "", c[1], c[2])
    for p in rig["parts"]:
        if p[0] == "torso":
            continue
        par = p[3]
        for c in p[2]:
            add(c[0], par, c[1], c[2])
            par = c[0]
    tail = None
    if "tail" in rig:
        for i, c in enumerate(rig["tail"]):
            add(c[0], rig["tail"][i - 1][0] if i else "root", c[1], c[2])
        tail = (rig["tail"], rig["tail_tip"])
    for s in rig["soft"]:
        add(s[0], s[1], *s[3])

    # pack
    boxes = []
    for i in range(len(rig["parts"])):
        al = np.max([st[i][..., 3] for st in states], axis=0) > 8
        ys, xs = np.where(al)
        boxes.append((max(0, xs.min() - 3), max(0, ys.min() - 3), min(w, xs.max() + 4), min(h, ys.max() + 4)))
    aw = 1024
    order = sorted(range(len(boxes)), key=lambda i: -(boxes[i][3] - boxes[i][1]))
    x = y = row = 0
    at = {}
    for i in order:
        bw, bh = boxes[i][2] - boxes[i][0] + 4, boxes[i][3] - boxes[i][1] + 4
        if x + bw > aw:
            x, y, row = 0, y + row, 0
        at[i] = (x + 2, y + 2)
        x += bw
        row = max(row, bh)
    ah = y + row
    os.makedirs(OUT, exist_ok=True)
    for si, st in enumerate(states):
        atlas = np.zeros((ah, aw, 4), np.uint8)
        for i, (x0, y0, x1, y1) in enumerate(boxes):
            ax, ay = at[i]
            atlas[ay:ay + y1 - y0, ax:ax + x1 - x0] = st[i][y0:y1, x0:x1]
        Image.fromarray(atlas).save(OUT + "%s_%d.png" % (name, si), optimize=True)

    verts, uvs, wts, tris, spans = [], [], [], [], {}
    for i, part in enumerate(rig["parts"]):
        x0, y0, x1, y1 = boxes[i]
        al = np.max([st[i][..., 3] for st in states], axis=0) > 8
        nx, ny = max(1, round((x1 - x0) / CELL)), max(1, round((y1 - y0) / CELL))
        gx, gy = np.linspace(x0, x1, nx + 1), np.linspace(y0, y1, ny + 1)
        seen = {}
        first = len(tris)

        def vid(cx, cy):
            if (cx, cy) not in seen:
                px, py = float(gx[cx]), float(gy[cy])
                seen[(cx, cy)] = len(verts)
                verts.append([round(px, 1), round(py, 1)])
                uvs.append([round((px - x0 + at[i][0]) / aw, 5), round((py - y0 + at[i][1]) / ah, 5)])
                wts.append(list(weights((px, py), part, rig["soft"], ids, tail)))
            return seen[(cx, cy)]

        for cy in range(ny):
            for cx in range(nx):
                if al[int(gy[cy]):int(np.ceil(gy[cy + 1])), int(gx[cx]):int(np.ceil(gx[cx + 1]))].any():
                    q = [vid(cx, cy), vid(cx + 1, cy), vid(cx + 1, cy + 1), vid(cx, cy + 1)]
                    tris += [q[0], q[1], q[2], q[0], q[2], q[3]]
        spans[part[0]] = [first, len(tris)]
    feet_y = max(int(np.where(l[..., 3].any(1))[0].max()) for l in states[0])
    json.dump({"w": w, "h": feet_y + 1, "feet": rig["feet"], "states": len(states), "bones": bones,
               "verts": verts, "uvs": uvs, "weights": wts, "tris": tris, "spans": spans},
              open(OUT + name + ".json", "w"), separators=(",", ":"))
    print("%-9s %2d bones %4d verts %4d tris atlas %dx%d" % (name, len(bones), len(verts), len(tris) // 3, aw, ah))


if __name__ == "__main__":
    from multiprocessing import Pool
    with Pool(4) as pool:
        pool.starmap(build, [("hero", HERO)] + list(RIGS.items()) + list(MONSTERS.items()))
