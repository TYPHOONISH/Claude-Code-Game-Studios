#!/usr/bin/env python3
"""Puts the heights of DEAD ROYALE into assets/data/royale.json: decks with their ladders and lifts, cars to jump on, a
cellar with its hatch, a barricade to jump over and a pipe to slide under, each where it covers nothing else.
The same seed gives the same map. Loot: two chests of every place stand up on the decks, one lies in the cellar.

    python3 tools/make_royale_floors.py"""
import json, random, sys

PATH = "assets/data/royale.json"
# kind -> [height, width]
FORM = {"scaffold": [3.3, 7.2], "roof": [3.3, 7.2], "gallery": [3.3, 6.4], "balcony": [3.3, 6.8], "span": [2.9, 7.6], "car": [1.55, 2.9], "van": [2.45, 5.0], "boxes": [1.4, 5.0], "cellar": [-3.5, 18.0], "basement": [-3.5, 18.0]}
WHAT = {"cemetery": ["gallery", "scaffold", "boxes", "", "cellar"], "fair": ["roof", "scaffold", "boxes", "van", "cellar"], "mall": ["balcony", "balcony", "boxes", "boxes", "basement"],
        "port": ["scaffold", "roof", "boxes", "van", "basement"], "hospital": ["balcony", "scaffold", "boxes", "", "basement"], "city": ["roof", "scaffold", "car", "span", "cellar"],
        "metro": ["balcony", "scaffold", "boxes", "", "basement"], "factory": ["scaffold", "balcony", "boxes", "van", "basement"], "lab": ["balcony", "balcony", "boxes", "", "basement"],
        "base": ["scaffold", "balcony", "boxes", "van", "basement"], "sewer": ["gallery", "scaffold", "boxes", "", "cellar"], "gas": ["roof", "scaffold", "car", "span", "cellar"]}
LIFT = {"scaffold": "ladder", "roof": "ladder", "gallery": "ladder", "balcony": "lift"}


def place(p, kinds, rnd):
    """One try, thing after thing, each at the best of some random spots: [worth, floors, bars, loot]."""
    loot = [q[0] if isinstance(q, list) else q for q in p["loot"]]
    exits = [e[1] for e in p["exits"]]
    radio = [p["radio"]] if p["radio"] else []
    floors, bars, total = [], [], [0.0]

    def near(x, some, gap):
        return sum(max(0.0, gap - abs(x - o)) for o in some)

    def best(cost, lo, hi, n=40):
        x = min((round(rnd.uniform(lo, hi) * 2) / 2 for _ in range(n)), key=cost)
        total[0] += cost(x)
        return x

    for k in kinds[:2]:                              # the decks
        y, w = FORM[k]
        x = best(lambda x: 3 * near(x, exits, w / 2 + 2.4) + 3 * near(x, radio + p["nests"], w / 2 + 1.0) + 2 * near(x, p["doors"], 1.6) + 3 * near(x, [f["x"] for f in floors], w + 6), w / 2 + 5, 67 - w / 2, 6)
        floors.append({"k": k, "x": x, "y": y, "w": w, "way": 0, "by": LIFT[k]})
    if floors[0]["by"] == floors[1]["by"] == "lift":
        floors[1]["by"] = "ladder"
    y, w = FORM[kinds[4]]
    floors.append({"k": kinds[4], "x": round(rnd.uniform(w / 2 + 2, 70 - w / 2)), "y": y, "w": w, "way": 0, "by": "hatch"})
    ground = sorted(loot, key=lambda q: min(abs(q - f["x"]) for f in floors[:2]))[2:]      # the three nearest to the decks and the cellar go there
    ground = sorted(ground, key=lambda q: abs(q - floors[2]["x"]))[1:]
    slim = p["hide"] + ground + radio + p["nests"]   # a cover may stand before a car, these may not
    things = p["cover"] + slim
    ways = []
    for f in floors:
        off = f["w"] / 2 - (1.8 if f["y"] < 0 else 0.8)
        cost = lambda q: 2 * near(q, things + p["holes"] + p["doors"], 1.7) + 3 * near(q, exits, 3.0) + 3 * near(q, ways, 3.0)
        f["way"] = round(min([f["x"] - off, f["x"] + off], key=cost), 2)
        total[0] += cost(f["way"])
        ways.append(f["way"])
    decks = floors[:2]
    for k in kinds[2:4]:
        if not k:
            continue
        y, w = FORM[k]
        car = floors[-1]
        def cost(x):
            bad = 2 * near(x, slim, w / 2 + 0.4) + 0.4 * near(x, p["cover"], w / 2) + 3 * near(x, exits, w / 2 + 2.2) + 2 * near(x, ways, w / 2 + 0.7) + near(x, p["holes"] + p["doors"], w / 2 + 0.6)
            bad += 3 * sum(max(0, (w + f["w"]) / 2 + 0.3 - abs(x - f["x"])) for f in floors if f["y"] > 0)
            if k in ["span", "van"]:               # up there over the car or the boxes beside it
                bad += 40 * max(0, abs(x - car["x"]) - (w + car["w"]) / 2 - 1.3)
            return bad
        floors.append({"k": k, "x": best(cost, 6, 66, 90), "y": y, "w": w})
    for kind in ["high", "low"]:
        wide = 0.6 if kind == "low" else 2.4
        ends = [q for f in decks for q in (f["x"] - f["w"] / 2, f["x"] + f["w"] / 2)]
        x = best(lambda x: 3 * near(x, things, 1.4 + wide) + 3 * near(x, exits, 3.9 + wide) + 3 * near(x, ways, 1.5 + wide) + near(x, p["holes"] + p["doors"], 1.0 + wide) + 4 * near(x, [b[0] for b in bars], 14)
                 + 3 * sum(max(0, f["w"] / 2 + 0.4 + wide - abs(x - f["x"])) for f in floors if 0 < f["y"] < 3) + 2 * near(x, ends, 0.6 + wide), 8, 64, 120)
        bars.append([x, kind])
    spots = [[round(f["x"] + (f["x"] - f["way"]) * 0.75, 2), f["y"]] for f in decks] + [[round(floors[2]["x"] - (floors[2]["way"] - floors[2]["x"]) * 0.8, 2), -3.5]] + ground
    return total[0], floors, bars, sorted(spots, key=lambda q: q[0] if isinstance(q, list) else q)


def main():
    d = json.load(open(PATH, encoding="utf-8"))
    rnd = random.Random(2)
    for id, p in d["places"].items():
        p.setdefault("ground", [q for q in p["loot"]])
        p["loot"] = p["ground"]
        best = min((place(p, WHAT[id], rnd) for _ in range(int(sys.argv[1]) if len(sys.argv) > 1 else 500)), key=lambda q: q[0])
        p["floors"], p["bars"], p["loot"] = best[1:]
        print("%-9s left over %.2f  %s  %s" % (id, best[0], [(f["k"], f["x"]) for f in p["floors"]], p["bars"]))
    d["dash"] = {"speed": 9.0, "time": 0.42, "every": 2.5, "safe": 0.25, "tall": 1.1}
    d["jump"] = {"v": 9.6, "g": 23.5, "every": 1.3, "over": 0.45}
    d["climb"] = {"reach": 1.0, "solid": 2.5, "ladder": 3.2, "lift": 5.5, "hatch": 3.6}
    d["bar"] = {"wide": {"low": 0.6, "high": 2.1}, "over": 0.85, "slow": 0.4}
    d["_note3"] = "floors: k what it is, x and w where, y the height; way and by: the ladder, lift or hatch that leads there (without them only a jump). bars: low is jumped over, high is slid or crawled under. jump: v speed off the ground, g the pull, every s between two, over: how high he has to be for a bite at his feet to miss. climb: units a second; solid: from this height on a floor stops a round. foes: up how far above himself he reaches, climb his speed on a ladder, low he goes for the feet. ground: the chests as they stood before the heights."
    d["aim"]["steep"] = 1.4
    d["grenade"]["high"] = 2.6
    d["director"]["deep"] = 22
    for k, more in {"walker": {"up": 1.7, "climb": 1.3}, "runner": {"up": 1.7, "climb": 2.4}, "hound": {"up": 0.8, "low": True}, "krasnukh": {"up": 2.5, "climb": 0.9}, "boss": {"up": 3.8, "low": True}}.items():
        d["foes"][k].update(more)
    json.dump(d, open(PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
