#!/usr/bin/env python3
"""Bodies of the bosses (tools/boss_bodies.py): one sheet each, design/art/sources/b_<stage>.webp, 3 x 4 figures:
walk 1-4, then stand, wind-up, blow, hit, thrown, defeated, stripped, stripped and defeated.
Output: assets/sprites/cast/bosses/<stage>_{walk,act}.webp, lines "b_<stage>" of cast_enemies.json, "body" of the stages
in campaign.json, the parts boss1 to boss4 of packs.json. A stage whose sheet is not drawn yet keeps the old body.
usage: python3 tools/make_bosses.py [stage ...]"""
import json, os, sys
from multiprocessing import Pool
import numpy as np
from boss_bodies import BODIES, MASTERS
from make_enemies import ROOT, SRC, cut, figures, middle, pack, small, CAST
from import_world import STUB

OUT = os.path.join(ROOT, "assets/sprites/cast/enemies/")
GAIT = {c["kind"]: c for c in CAST.values()}
DATA = os.path.join(ROOT, "assets/data/")
TALL = 380                                          # px of the standing figure; a big one gets more
BIG = 430
FLOAT = ("metro2_13", "cemetery_17", "cemetery2_20", "metro3_06", "metro4_06", "lab4_20")


# The generator likes green skin; the dead of this game are greyish lilac (walker, runner, butcher...). Those whose green is skin:
GREEN = ("base3_05 base_05 base_14 base2_12 cemetery2_14 cemetery3_12 cemetery2_06 city2_13 city3_12 city_07 city_18 city_20 city2_05 "
         "drain2_13 drain2_04 drain_06 lab3_05 lab3_12 lab_06 lab_14 lab_19 metro2_05 metro2_19 metro4_10 metro_08 lab2_05 metro3_19 metro3_12 "
         "metro4_19 lab4_05 lab4_12 lab4_18 city4_05 city4_12 drain3_05 drain4_05 base4_05 base4_12 base4_20 tower_5 tower_10 tower_20").split()


WARM = {"city_18": 45, "base_05": 49}               # their skin is yellower


def lilac(a, low=52):
    """Turns the pale yellow-green of the skin into the lilac of the crowd; strong greens (leaves, cloth, slime) stay."""
    rgb = a[..., :3].astype(np.float32) / 255
    v, lo = rgb.max(2), rgb.min(2)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    sat = (v - lo) / np.maximum(v, 0.01)
    hue = np.where(g >= r, 60 + 60 * (g - r) / np.maximum(v - lo, 0.01), 60 * (g - b) / np.maximum(v - lo, 0.01))
    on = (g >= b) * (r >= b) * np.clip((hue - low) / 4, 0, 1) * np.clip((108 - hue) / 8, 0, 1) * np.clip((sat - 0.06) / 0.05, 0, 1) * np.clip((0.56 - sat) / 0.08, 0, 1) * np.clip((v - 0.26) / 0.08, 0, 1)
    want = np.stack([v * 0.97, v * 0.83, v * 0.98], 2)
    out = a.copy()
    out[..., :3] = ((rgb * (1 - on[..., None]) + want * on[..., None]) * 255).astype(np.uint8)
    return out


def build(job):
    name, kind = job
    gait = GAIT[kind]
    whole = cut(SRC + "b_%s.webp" % name)
    figs = figures(lilac(whole, WARM.get(name, 52)) if name in GREEN else whole, 12, 4)
    if name == "lab3_12":                          # this sheet has one step less and one standing figure more
        figs = figs[:3] + [figs[1]] + figs[3:9] + figs[10:12]
    out = {k: gait[k] for k in ("strike_time", "breath", "bob", "rock")}
    out["ext"] = "webp"
    px = BIG if kind == "boss" else TALL
    if kind == "hound":
        px = 250
    out["stride"] = round(gait["stride"], 2)
    if name in FLOAT:
        out.update(float=0.28, bob=0.0, rock=0.02, stride=2.0)
    out["tall"] = px
    k = px / figs[4][0].shape[0]
    for sheet, mine in (("walk", figs[:4]), ("act", figs[4:])):
        cells = [small(f[0], k) for f in mine]
        frames = []
        for i, f in enumerate(mine):
            p = f[0]
            lying = sheet == "act" and i in (4, 5, 7)
            q = p.shape[1] / 2 if lying else middle(p, 0.1, 0.6) if sheet == "walk" or name in FLOAT else middle(p, 0.55, 1.0)
            frames.append({"at": [round(q * k, 1), cells[i].height]})
        path = OUT + "b_%s_%s.webp" % (name, sheet)
        if not os.path.exists(path + ".import"):          # a small download
            open(path + ".import", "w").write(STUB % 0.85)
        for f, im, (x, y) in zip(frames, cells, pack(cells, path)):
            f["rect"] = [x, y, im.width, im.height]
        out[sheet] = frames
    return name, out


if __name__ == "__main__":
    text = open(DATA + "campaign.json", encoding="utf-8").read()
    stages = {s["id"]: s for s in json.loads(text)["stages"]}
    want = [n for n in (sys.argv[1:] or [*BODIES, *MASTERS]) if os.path.exists(SRC + "b_%s.webp" % n)]
    arena = json.load(open(DATA + "arena.json", encoding="utf-8"))
    floors = {"tower_%d" % (i + 1): f for i, f in enumerate(arena["tower"]["floors"])}
    cast = json.load(open(DATA + "cast_enemies.json"))
    if len(sys.argv) < 2:                               # without names only the new ones
        want = [n for n in want if "b_" + n not in cast]
    with Pool(4) as pool:
        for name, d in pool.imap_unordered(build, [(n, (stages.get(n) or floors[n]).get("foe", "boss")) for n in want]):
            cast["b_" + name] = d
    json.dump(dict(sorted(cast.items())), open(DATA + "cast_enemies.json", "w"), separators=(",", ":"))
    packs = json.load(open(DATA + "packs.json", encoding="utf-8"))
    lines = text.split("\n")
    home = {c: a["act"] for a in json.load(open(DATA + "meta.json", encoding="utf-8"))["chapters"] for c in a["missions"]}
    for a in (1, 2, 3, 4):
        packs["foes"]["boss%d" % a] = ["b_" + n for n in BODIES if home[n] == a and "b_" + n in cast]
        if not packs["foes"]["boss%d" % a]:
            del packs["foes"]["boss%d" % a]
    masters = ["b_" + n for n in MASTERS if "b_" + n in cast]
    if masters:
        packs["foes"]["masters"] = masters
    raw = open(DATA + "arena.json", encoding="utf-8").read()
    for n in MASTERS:
        old = '"boss_name": "%s"' % floors[n]["boss_name"]
        if "b_" + n in cast and '"body": "b_%s"' % n not in raw:
            assert raw.count(old) == 1, n
            raw = raw.replace(old, '"body": "b_%s", %s' % (n, old))
    open(DATA + "arena.json", "w", encoding="utf-8").write(raw)
    json.dump(packs, open(DATA + "packs.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for n in BODIES:
        if "b_" + n not in cast:
            continue
        i = next(i for i, l in enumerate(lines) if '"id": "%s"' % n in l)
        if '"body"' not in lines[i]:
            lines[i] = lines[i].replace('"boss_name":', '"body": "b_%s", "boss_name":' % n, 1)
            assert '"body"' in lines[i], n
    open(DATA + "campaign.json", "w", encoding="utf-8").write("\n".join(lines))
    print(len(want), "bosses", sum(os.path.getsize(OUT + f) for f in os.listdir(OUT) if f.startswith("b_") and f.endswith("webp")) // 1024, "KB")
