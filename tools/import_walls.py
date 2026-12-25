#!/usr/bin/env python3
"""Places that are an old one with a wall of its own: the floors of the tower and the arenas of the boss hunt.

    python3 tools/import_walls.py [name ...]
Source: design/art/sources/w3_<name>_wall.webp. Writes assets/world/<name>_wall.webp, thumb_<name>.webp and world.json;
the place of the floor in arena.json (of the boss in hunt.json) becomes the new one, the old one is kept as "like"."""
import copy, json, os, sys
import numpy as np
from PIL import Image
import import_world as W
from import_places import lamps

TOWER = ("lobby wardrobe deadpost kitchen liftshaft laundry echo nursery aquarium wintergarden lastshow icemuseum thirteenth infirmary puppets "
         "freezer rink birdhouse windchapel clockwork honeycomb mirrorhall cells giants heart observatory lastradio cloudstairs lastdoor worldroof").split()
OPEN = ("tcloudstairs", "tworldroof")
ARENAS = {"arenabutcher": "butcher", "arenastoker": "stoker", "arenaking": "king", "arenabell": "bell"}
WORLD = "assets/data/world.json"


def thumb(src, name):
    im = src.convert("RGB")
    size = Image.open("assets/world/thumb_warehouse.webp").size
    k = max(size[0] / im.width, size[1] / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - size[0]) // 2, (im.height - size[1]) // 2
    im.crop((x, y, x + size[0], y + size[1])).save("assets/world/thumb_%s.webp" % name, quality=82, method=6)
    path = "assets/world/thumb_%s.webp.import" % name
    if not os.path.exists(path):                       # kept small in the first download
        open(path, "w").write(W.STUB % 0.85)


def make(name, like, world):
    src = W.picture(name + "_wall")
    arena = name in ARENAS
    W.put(src, name + "_wall", 0.76)
    thumb(src, name)
    out = copy.deepcopy(world[like])
    for k in ("sky", "mid", "behind", "move", "rattle", "wall", "blocks", "cars", "ceiling"):
        out.pop(k, None)
    far = -7.5 if arena or name in OPEN else -6.0
    out["floor"]["far"] = far
    out["wall"] = {"tex": name + "_wall", "h": 10.12 if arena else 8.6 if name in OPEN else 6.8, "z": far}      # an arena is one picture wide
    if not arena and name not in OPEN:
        out["ceiling"] = world[like].get("ceiling", {"tex": "platform_floor", "tile": 5.0, "beams": 4.2, "dark": 0.26})
    pale = float(np.asarray(src.convert("L").resize((64, 36))).mean()) / 255
    out["lamps"] = [{"at": [u, v], "c": c, "r": 5.5, "p": round(max(0.35, 1.5 - 2.2 * pale), 2), "kind": ("hum", "hum", "candle", "broken", "pulse", "hum")[i], "size": round(0.7 + 0.8 * big, 2)}
                    for i, (u, v, c, big) in enumerate(lamps(src))] + ([] if arena else [l for l in out["lamps"] if "prop" in l])
    out["solids"] = []
    out["life"] = [l for l in out.get("life", []) if l["kind"] != "draft"]      # nothing rides here
    if arena:
        out["props"] = []
        out["life"] = [l for l in out.get("life", []) if l["kind"] in ("fog", "motes", "wisps", "snow", "shafts")]
    return out


if __name__ == "__main__":
    world = json.load(open(WORLD, encoding="utf-8"))
    ar_t, hu_t = open("assets/data/arena.json", encoding="utf-8").read(), open("assets/data/hunt.json", encoding="utf-8").read()
    ar, hu = json.loads(ar_t), json.loads(hu_t)
    jobs = [("t" + n, ar["tower"]["floors"][i], "place") for i, n in enumerate(TOWER)] + [(a, next(q for q in hu["bosses"] if q["id"] == b), "place") for a, b in ARENAS.items()]
    want = sys.argv[1:]
    for name, d, k in jobs:
        if want and name not in want:
            continue
        if d["place"] != name:
            d["like"] = d["place"]
            d["place"] = name
        world[name] = make(name, d["like"], world)
    with open(WORLD, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join(" %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in world.items()) + "\n}\n")
    for path, text in (("arena", ar_t), ("hunt", hu_t)):                      # the rest of the file keeps its lines
        for name, d, _ in jobs:
            i = text.find('"name": "%s"' % d["name"])
            j = text.find('"place": "%s"' % d["like"], i) if i >= 0 and "like" in d else -1
            if j >= 0 and d["place"] == name:
                text = text[:j] + '"like": "%s", "place": "%s"' % (d["like"], name) + text[j + len('"place": "%s"' % d["like"]):]
        json.loads(text)
        open("assets/data/%s.json" % path, "w", encoding="utf-8").write(text)
