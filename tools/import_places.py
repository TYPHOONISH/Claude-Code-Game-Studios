"""Second places of every location (tools/places_extra.py): cuts their generated pictures and writes them into world.json.

Lamps are found on the pictures: every small bright spot of a wall or a thing gets a light of its own colour.
Sources: design/art/sources/w3_<place>_wall|floor|props.webp, w3_train_<name>.webp.
Run: python3 tools/import_places.py [place ...]
"""
import json
import os
import re
import sys
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
import import_world as W
from import_art import key, pieces_at, size, trim
from places_extra import PLACES, TRAINS

DATA = "assets/data/world.json"
ACT = {c["id"]: c["act"] for c in json.load(open("assets/data/meta.json", encoding="utf-8"))["chapters"]}
MAIN = {"metro": "platform", "cemetery": "cemetery", "city": "street", "lab": "lab", "drain": "sewer", "base": "base",
        "metro2": "icestation", "cemetery2": "snowforest", "drain2": "icecave", "city2": "fair", "base2": "outpost", "lab2": "core",
        "metro3": "cleanstation", "cemetery3": "riverside", "drain3": "greenhouse", "city3": "twinstreet", "base3": "port", "lab3": "studio",
        "metro4": "skytrain", "cemetery4": "orchard", "drain4": "dam", "base4": "launchpad", "city4": "barricade", "lab4": "moonsurface"}
CEILING = {1: "platform_floor", 2: "icestation_floor", 3: "cleanstation_floor", 4: "chapel_floor"}
# places that ride: world units a second the outside goes by, how much they shake
RIDES = {"trainroof": ([11.0, 0.0], 0.3), "raft": ([2.6, 0.0], 0.0), "convoy": ([9.0, 0.0], 0.25), "snowtrain": ([9.0, 0.0], 0.25),
         "cablecar": ([2.2, 0.0], 0.05), "pearltrain": ([9.0, 0.0], 0.12), "ferry": ([1.6, 0.0], 0.0), "towerlift": ([0.0, 1.8], 0.08),
         "redtrain": ([9.0, 0.0], 0.25), "gantry": ([0.0, 1.5], 0.08)}
LINE = {"tracks": "train_metro", "icetracks": "train_snow", "whitetracks": "train_pearl", "skytracks": "train_red"}      # a train runs through the fight
PASSING = {"ringhall": "train_metro"}
# under the open sky the sun and the moon stay where they are: the picture fades out between these heights, a still one is behind it
HORIZON = {"snowtrain": (0.36, 0.44), "cablecar": (0.15, 0.22), "ferry": (0.19, 0.27), "redtrain": (0.38, 0.46)}
BRIGHT = {"aviary": 0.3, "rootcellar": 0.2, "warehouse": 0.25, "coldstore": 0.2, "collector": 0.12}
DARK = ("cablecar", "snowtrain")            # nothing shines on their walls
CUTS = {"rootcellar": (0, 0.225, 0.476, 0.625, 0.825, 1), "ringhall": (0, 0.195, 0.395, 0.64, 0.905, 1)}      # sheets whose things touch
WET = {"raft": 0.55, "ferry": 0.3, "tracks": 0.35, "shipdeck": 0.55, "icetracks": 0.15, "whitetracks": 0.1, "skytracks": 0.2}
# how tall a thing is (world units) by the first word that fits its description
TALL = [("on a table|desk|console|typewriter", 2.0), ("lamp post|street lamp|road lamp|clock on a post|clock post", 4.2), ("signal|flag pole|banner|mast|bronze floor lamp", 3.8),
        ("tank with a gauge|glass tank|robotic arm|robot arm|coil|crystal|fern|nutcracker|tree|flower arch|clock|wardrobe|organ|ventilat.* horn|chimney pipe|pillar|column|loft|water tank|gate leaf", 3.0),
        ("angel|statue|tomb|ladder|crane hook|kiosk|curtain|tent|lifeboat|field gun|machine|cage|dish|parabolic|rover|locker|rack|containers|tape computers|generator|forklift", 2.6),
        ("candle stand|candelabrum|lamp|lantern|light|scarecrow|cross|piano|jukebox|projector|cabinet|kiosk|dish|mirror|snowman|carousel|cart|boat|car |bell|stove|cauldron|vase stand|trolley|pump|panel|fan", 2.1)]


def lamps(rgb, alpha=None, most=6):
    """[u, v, colour, how big] of the bright spots, the strongest first."""
    im = rgb.resize((420, max(40, 420 * rgb.height // rgb.width)), Image.BOX)
    a = np.asarray(im).astype(float) / 255
    hi = a.max(2)
    glow = ndimage.gaussian_filter(hi, 2.0) - 0.55 * ndimage.gaussian_filter(hi, 22)
    if alpha is not None:
        glow[np.asarray(alpha.resize(im.size, Image.BOX)) < 128] = 0
    out = []
    while len(out) < most:
        y, x = np.unravel_index(glow.argmax(), glow.shape)
        if glow[y, x] < 0.44:
            break
        y0, y1, x0, x1 = max(0, y - 9), y + 10, max(0, x - 9), x + 10
        p = a[y0:y1, x0:x1].reshape(-1, 3)
        p = p[p.max(1) > 0.55 * p.max()]
        sat = p.max(1) - p.min(1)
        c = p[sat >= np.quantile(sat, 0.6)].mean(0)
        c = c / c.max()
        big = float((glow[y0:y1, x0:x1] > 0.6 * glow[y, x]).mean())
        out.append((round(x / im.width, 3), round(y / im.height, 3), "#%02x%02x%02x" % tuple(int(255 * v) for v in c), big))
        yy, xx = np.ogrid[:glow.shape[0], :glow.shape[1]]
        glow[(yy - y) ** 2 + (xx - x) ** 2 < 42 ** 2] = 0
    return out


def clear(name):
    """A picture with its green taken out, not cut to its rim."""
    return Image.fromarray(W.cut(name))


def things(name):
    """The five things of a sheet, left to right; where a thin line of ground joins them they are cut at the emptiest columns."""
    a = W.cut(name + "_props")
    if name in CUTS:
        w = a.shape[1]
        return [trim(Image.fromarray(a[:, int(u * w):int(v * w)].copy())) for u, v in zip(CUTS[name], CUTS[name][1:])]
    found = sorted((p for p in pieces_at(a) if p[0].height > 90), key=lambda p: p[1])
    if len(found) == 5:
        return [p[0] for p in found]
    lab, n = ndimage.label(ndimage.binary_closing((a[..., 3] > 40).sum(0) > 26, iterations=4))
    out = []
    for s, in ndimage.find_objects(lab):
        b = a[:, s].copy()
        im = trim(Image.fromarray(b))
        if im.height > 90 and im.width > 30:
            out.append(im)
    if len(out) != 5:
        print("!!", name, "has", len(out), "things")
    return out


def mix(a, b, k):
    return "#" + "".join("%02x" % round(int(a[i:i + 2], 16) * (1 - k) + int(b[i:i + 2], 16) * k) for i in (1, 3, 5))


def height_of(text):
    return next((h for words, h in TALL if re.search(words, text)), 1.6)


def place(name):
    chapter, kind, floor, _, words, _ = PLACES[name]
    act = ACT[chapter]
    world = json.load(open(DATA, encoding="utf-8"))
    base = world[MAIN[chapter]]
    glass = kind == 2
    rides = RIDES.get(name)
    src = clear(name + "_wall") if glass else W.picture(name + "_wall")
    if name in HORIZON:
        a, b = HORIZON[name]
        far = src.resize((836, 470), Image.LANCZOS)
        if name == "snowtrain":                   # its moon stands at the rim and would show twice
            rgb = np.asarray(far)[..., ::-1].copy()
            hole = cv2.circle(np.zeros(rgb.shape[:2], np.uint8), (int(0.843 * 836), int(0.21 * 470)), 60, 255, -1)
            soft = cv2.GaussianBlur(cv2.inpaint(rgb, hole, 9, cv2.INPAINT_TELEA), (0, 0), 7)
            m = cv2.GaussianBlur(hole, (0, 0), 5)[..., None] / 255.0
            far = Image.fromarray((soft * m + rgb * (1 - m)).astype(np.uint8)[..., ::-1])
        W.put(far, name + "_far")
        v = np.linspace(0, 1, src.height)[:, None]
        fade = np.clip((v - a) / (b - a), 0, 1) * np.ones((1, src.width))
        src = Image.fromarray(np.dstack([np.asarray(src), (255 * fade).astype(np.uint8)]))
    W.put(src, name + "_wall")
    if floor is None:
        W.floor(name, WET.get(name, 0.25))
    texts = [t.strip() for t in re.split(r"\d ", words)[1:]]
    tall = [height_of(t) for t in texts]
    found = things(name)
    out = {"sound": base["sound"], "ambient": base["ambient"], "fog": list(base["fog"]), "tint": base["tint"]}
    if act > 1:
        out["air"] = 0.35
    far = -3.5 if rides and not glass else (-7.5 if kind == 1 else -6.0)
    out["floor"] = {"tex": floor or name + "_floor", "tile": 4.6, "far": far}
    wall = out["wall"] = {"tex": name + "_wall", "h": 6.8, "z": far}
    if rides and not glass:
        wall.update(h=9.7, z=-7.5, y=-1.4)
        if name in HORIZON:                       # the still sky meets the moving land at one line of the screen
            v = sum(HORIZON[name]) / 2
            out["sky"] = {"tex": name + "_far", "h": 26.0, "y": round(2.3 + (wall["y"] + 9.7 * (1 - v) - 2.3) * 50 / 19.5 - 26 * (1 - v), 2)}
            wall["clear"] = True
    elif kind == 1:
        wall["h"] = 8.6
    else:
        out["ceiling"] = {"tex": CEILING[act], "tile": 5.0, "beams": 4.2, "dark": 0.26}
    if kind == 1 or rides:
        out["fog"] = [base["fog"][0], 14, 48, 0.55]
    if rides:
        out["move"], out["rattle"] = rides
    if glass:
        out["behind"] = {"tex": "ferry_wall", "h": 13.0, "y": -2.4, "z": -13.0, "rush": 1.0}
    pale = float(np.asarray(src.convert("RGB").convert("L").resize((64, 36))).mean()) / 255
    out["lamps"] = [{"at": [u, v], "c": c, "r": 5.5, "p": round(max(0.35, 1.5 - 2.2 * pale), 2), "kind": ("hum", "hum", "candle", "broken", "pulse", "hum")[i], "size": round(0.7 + 0.8 * big, 2)}
                    for i, (u, v, c, big) in enumerate(lamps(src.convert("RGB"), src.getchannel("A") if src.mode == "RGBA" else None))
                    if name not in DARK and (kind != 1 or v > 0.4)]
    if pale > 0.42:                               # white halls need no more light
        dim = max(0.55, 1.3 - 0.95 * pale)
        c = out["ambient"].lstrip("#")
        out["ambient"] = "#" + "".join("%02x" % int(int(c[i:i + 2], 16) * dim) for i in (0, 2, 4))
    if act == 4 and kind == 0 and name != "veins":      # indoors the red of the dawn only comes in through the windows
        out["ambient"], out["fog"][0] = mix(out["ambient"], "#aeb0c0", 0.55), mix(out["fog"][0], "#30283c", 0.6)
    if name in BRIGHT:
        out["ambient"] = mix(out["ambient"], "#ffffff", BRIGHT[name])
    out["solids"] = []
    fires = []
    for i, (im, h, t) in enumerate(zip(found, tall, texts)):
        h = tall[i] = round(min(h, (3.8 if re.search("car |boat|train|rover|forklift|organ|piano|bar", t) else 2.4) * im.height / im.width), 2)
        px = min(860, int(h * 190))
        im = size(im, im.width * px / im.height, px)
        W.put(im, "%s_p%d" % (name, i))
        if re.search("lamp|lantern|light|fire|candle|glow|lit|spark|stove|neon|monitor|screen", t):
            for u, v, c, big in lamps(im.convert("RGB"), im.getchannel("A"), 1):
                hot = re.search("fire|stove|cauldron", t)
                out["lamps"].append({"prop": "%s_p%d" % (name, i), "at": [u, v], "c": c, "r": 5.0, "p": 1.8 if hot else (1.4 if pale < 0.42 else 0.7), "kind": "fire" if hot else ("candle" if "candle" in t else "hum"), "size": round(0.7 + 0.6 * big, 2)})
                if hot:
                    fires.append("%s_p%d" % (name, i))
    props = []
    for n, (x, i) in enumerate(zip((-4.2, -0.6, 3.2, 6.8, 10.8, 15.0, 18.4, 21.8, 25.4, 29.4), (1, 0, 2, 3, 4, 1, 2, 0, 3, 4))):
        h = tall[i]
        z = -4.6 if h > 3.0 else (-3.9 if h > 2.2 else (-2.9 if n % 2 else -4.0))
        if rides and not glass:
            z = -2.7 if n % 2 else -2.1
        q = {"tex": "%s_p%d" % (name, i), "h": h, "z": z, "x": x}
        if n > 4:
            q["flip"] = True
        props.append(q)
    out["props"] = props
    fog, mote = {1: ("#9fc4c0", "#ffd9a0"), 2: ("#c8dcff", "#eaf4ff"), 3: ("#e8d8f0", "#ffd0e8"), 4: ("#ffd0a8", "#ffd9a0")}[act]
    life = [{"kind": "motes", "n": 40 if act == 2 else 24, "color": mote}] + ([{"kind": "shafts", "a": 0.18 if pale < 0.42 else 0.08}] if kind != 1 else [])
    if not rides or name in ("raft", "ferry"):
        life.append({"kind": "fog", "n": 8, "y": 0.35, "h": 0.9, "color": fog, "a": 0.12})
    if rides and name not in ("raft", "ferry") and not glass:
        life.append({"kind": "draft", "n": 26, "color": "#ffffff", "a": 0.16})
    if kind == 0 and act == 1 and not rides:
        life += [{"kind": "drops", "n": 6, "color": "#a8c8c8"}, {"kind": "rat", "every": 9, "z": -1.4}]
    if kind == 1 and act in (1, 4) and not rides and name != "crater":
        life += [{"kind": "leaves", "n": 14, "color": "#c0642a" if act == 1 else "#ff9ab0"}, {"kind": "bats", "every": 13, "y": 5.4, "z": -4.0}]
    if act == 3:
        life.append({"kind": "wisps", "n": 6, "color": "#ffb0dc"})
    if chapter.startswith(("lab", "base", "drain")) and kind == 0:
        life += [{"kind": "steam", "n": 8, "gap": 9.0, "z": -1.8, "color": fog, "a": 0.18}, {"kind": "sparks", "n": 14, "gap": 13.0, "y": 4.4, "z": -1.0}]
    for f in fires:
        life += [{"kind": "embers", "tex": f, "n": 10}, {"kind": "smoke", "tex": f, "n": 4}]
    if name in PASSING:
        life.append({"kind": "train", "tex": PASSING[name], "h": 3.9, "z": -5.7, "y": -0.5, "cars": 4, "speed": 19.0, "every": 14})
    if name in LINE:
        out["line"] = {"tex": LINE[name], "h": 4.3, "z": -1.0, "cars": 4}
    out["life"] = life
    return name, out


def train(name):
    im = trim(Image.fromarray(W.cut("train_" + name)))
    W.put(size(im, 1300, 1300 * im.height / im.width), "train_" + name)


if __name__ == "__main__":
    from multiprocessing import Pool
    want = sys.argv[1:] or list(PLACES) + list(TRAINS)
    with Pool(4) as pool:
        pool.map(train, [t for t in TRAINS if t in want])
        made = dict(pool.map(place, [p for p in PLACES if p in want], 1))
    world = json.load(open(DATA, encoding="utf-8"))
    world.update(made)
    with open(DATA, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join(" %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in world.items()) + "\n}\n")
    print(len(made), "places")
