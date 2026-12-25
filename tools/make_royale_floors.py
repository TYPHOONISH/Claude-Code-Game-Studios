#!/usr/bin/env python3
"""Puts the heights of DEAD ROYALE into assets/data/royale.json: decks with their ladders and lifts, cars to jump on, a
cellar with its hatch, a barricade to jump over and a pipe to slide under, and everything else that stands in the street.
No picture lies over another; only under a deck there is room for one or two small things.
The same seed gives the same map. Loot: two chests of every place stand up on the decks, one lies in the cellar.

    python3 tools/make_royale_floors.py"""
import json, random, sys

PATH = "assets/data/royale.json"
# kind -> [height, width]
FORM = {"scaffold": [3.3, 7.2], "roof": [3.3, 7.2], "gallery": [3.3, 6.4], "balcony": [3.3, 6.8], "span": [2.9, 7.6], "car": [1.55, 2.9], "van": [2.45, 5.0], "boxes": [1.4, 5.0], "cellar": [-3.5, 18.0], "basement": [-3.5, 18.0]}
WHAT = {"cemetery": ["gallery", "scaffold", "boxes", "", "cellar"], "fair": ["roof", "scaffold", "boxes", "", "cellar"], "mall": ["balcony", "balcony", "boxes", "", "basement"],
        "port": ["scaffold", "roof", "boxes", "van", "basement"], "hospital": ["balcony", "scaffold", "boxes", "", "basement"], "city": ["roof", "scaffold", "car", "span", "cellar"],
        "metro": ["balcony", "scaffold", "boxes", "", "basement"], "factory": ["scaffold", "balcony", "boxes", "van", "basement"], "lab": ["balcony", "balcony", "boxes", "", "basement"],
        "base": ["scaffold", "balcony", "boxes", "van", "basement"], "sewer": ["gallery", "scaffold", "boxes", "", "cellar"], "gas": ["roof", "scaffold", "car", "span", "cellar"]}
LIFT = {"scaffold": "ladder", "roof": "ladder", "gallery": "ladder", "balcony": "lift"}


COVER = {"cemetery": 1.41, "city": 1.89, "gas": 1.29, "base": 2.9, "lab": 1.49, "factory": 2.18, "fair": 1.63, "mall": 1.34, "port": 1.57, "hospital": 1.06, "metro": 1.13, "sewer": 2.13}
# how wide the pictures are (src/royale_look.gd HIGH x the shape of the picture)
WIDE = {"hide": 3.3, "chest": 1.35, "radio": 1.6, "nest": 3.1, "door": 2.0, "hole": 1.7, "hatch": 1.9, "low": 1.95, "high": 4.2, "scaffold": 7.7, "roof": 7.6, "gallery": 6.9, "balcony": 7.8, "span": 7.9, "car": 5.1, "van": 6.2, "boxes": 6.3}
EXIT = 4.3


def place(id, p, kinds, rnd, air, covers):
    """One try: blocks side by side between the ways out, no picture over another. None, or [worth, what changes]."""
    small = [["cover", COVER[id]]] * covers + [["hide", WIDE["hide"]]] * 2 + [["chest", 1.35]] * 2 + [["hatch", 1.9]]
    small += [["radio", 1.6]] * bool(p["radio"]) + [["nest", 3.1]] * len(p["nests"]) + [["door", 2.0]] * min(1, len(p["was"]["doors"])) + [["hole", 1.7]] * min(1, len(p["was"]["holes"]))
    rnd.shuffle(small)
    blocks, under = [], []
    for k in kinds[:2]:                              # a deck: its way up at one end, one or two small things under it
        room, inside = WIDE[k] - 2.6, []
        for q in list(small):
            if q[0] not in ["nest", "radio"] and len(inside) < 2 and not (q[0] == "hatch" and inside) and not (inside and inside[0][0] == "hatch") and sum(i[1] + 0.5 for i in inside) + q[1] <= room:
                inside.append(q)
                small.remove(q)
        blocks.append([k, WIDE[k], inside])
    pair = [k for k in kinds[2:4] if k]
    if len(pair) == 2 and pair[1] in ["span", "van"]:
        blocks.append(["pair", WIDE[pair[0]] + WIDE[pair[1]], pair])
    else:
        blocks += [[k, WIDE[k], []] for k in pair]
    blocks += [["low", WIDE["low"], []], ["high", WIDE["high"], []]] + [[k, w, []] for k, w in small]
    rnd.shuffle(blocks)
    exits = sorted(e[1] for e in p["exits"])
    parts = [[a + EXIT / 2, b - EXIT / 2, []] for a, b in zip(exits, exits[1:])]
    for b in sorted(blocks, key=lambda b: -b[1]):
        fits = [q for q in parts if q[1] - q[0] - sum(i[1] + air for i in q[2]) - air >= b[1]]
        if not fits:
            return None
        max(fits, key=lambda q: rnd.random() * (q[1] - q[0] - sum(i[1] + air for i in q[2]))) [2].append(b)
    out = {"cover": [], "hide": [], "chest": [], "hatch": [], "radio": [], "nest": [], "door": [], "hole": [], "low": [], "high": []}
    decks, more = {}, []
    r2 = lambda x: round(x, 2)
    for lo, hi, some in parts:
        rnd.shuffle(some)
        spare = hi - lo - sum(b[1] for b in some) - air * (len(some) + 1)
        cuts = sorted(rnd.random() * spare for _ in some)
        x = lo + air
        for b, cut in zip(some, cuts):
            left = x + cut
            x += b[1] + air
            mid = left + b[1] / 2
            if b[0] in out:
                out[b[0]].append(r2(mid))
            elif b[0] == "pair":
                a, c = b[2]
                flip = rnd.random() < 0.5
                ax, cx = (left + b[1] - WIDE[a] / 2, left + WIDE[c] / 2) if flip else (left + WIDE[a] / 2, left + b[1] - WIDE[c] / 2)
                more += [{"k": a, "x": r2(ax), "y": FORM[a][0], "w": FORM[a][1]}, {"k": c, "x": r2(cx), "y": FORM[c][0], "w": FORM[c][1]}]
            elif b[0] in LIFT and b[0] in kinds[:2]:
                side = rnd.choice([-1, 1])
                y, w = FORM[b[0]]
                decks.setdefault(b[0], []).append({"k": b[0], "x": r2(mid), "y": y, "w": w, "way": r2(mid + side * (w / 2 - 0.8)), "by": LIFT[b[0]]})
                room = WIDE[b[0]] - 2.6
                need = sum(i[1] for i in b[2])
                step = (room - need) / (len(b[2]) + 1)
                at = mid - side * (WIDE[b[0]] / 2 - 0.3)          # from the far leg towards the ladder
                for k, w in b[2]:
                    at += side * (step + w / 2)
                    out[k].append(r2(at))
                    at += side * w / 2
            else:
                more.append({"k": b[0], "x": r2(mid), "y": FORM[b[0]][0], "w": FORM[b[0]][1]})
    decks = [f for k in dict.fromkeys(kinds[:2]) for f in decks[k]]
    if decks[0]["by"] == decks[1]["by"] == "lift":
        decks[1]["by"] = "ladder"
    y, w = FORM[kinds[4]]
    way = out["hatch"][0]
    spots = [c for c in (way - w / 2 + 1.8, way + w / 2 - 1.8) if w / 2 + 2 <= c <= 70 - w / 2]
    if not spots or min(abs(way - f["way"]) for f in decks) < 2.6:
        return None
    pit = {"k": kinds[4], "x": r2(rnd.choice(spots)), "y": y, "w": w, "way": way, "by": "hatch"}
    loot = [[r2(f["x"] + (f["x"] - f["way"]) * 0.75), f["y"]] for f in decks] + [[r2(pit["x"] - (way - pit["x"]) * 0.8), -3.5]] + out["chest"]
    apart = lambda some, gap: sum(max(0, gap - abs(a - b)) for n, a in enumerate(some) for b in some[:n])
    cost = apart(out["cover"], 8) + apart(out["hide"], 20) + apart([f["x"] for f in decks], 26) + apart(out["low"] + out["high"], 26) + apart(out["chest"] + [q[0] for q in loot[:3]], 8)
    shade = sorted([0, 72] + out["cover"] + out["hide"] + [f["x"] for f in decks + more])
    cost += 5 * sum(max(0, b - a - 13) for a, b in zip(shade, shade[1:]))          # no long bare stretch
    return cost, {"cover": sorted(out["cover"]), "hide": sorted(out["hide"]), "nests": sorted(out["nest"]), "radio": (out["radio"] or [0])[0], "doors": sorted(out["door"]), "holes": sorted(out["hole"]),
                  "floors": decks + [pit] + more, "bars": [[out["high"][0], "high"], [out["low"][0], "low"]], "loot": sorted(loot, key=lambda q: q[0] if isinstance(q, list) else q)}


def main():
    d = json.load(open(PATH, encoding="utf-8"))
    rnd = random.Random(2)
    for id, p in d["places"].items():
        p.pop("ground", None)
        p.setdefault("was", {"doors": p["doors"], "holes": p["holes"]})
        tries, best = int(sys.argv[1]) if len(sys.argv) > 1 else 3000, None
        for covers, air in [(6, 0.8), (5, 0.8), (5, 0.6), (4, 0.6), (4, 0.45), (3, 0.45)]:
            some = [q for q in (place(id, p, WHAT[id], rnd, air, covers) for _ in range(tries)) if q]
            if some:
                best = min(some, key=lambda q: q[0])
                break
        assert best, id
        p.update(best[1])
        print("%-9s %d covers, air %.2f, worth %.1f" % (id, covers, air, best[0]))
    d["dash"] = {"speed": 9.0, "time": 0.42, "every": 2.5, "safe": 0.25, "tall": 1.1}
    d["jump"] = {"v": 9.6, "g": 23.5, "every": 1.3, "over": 0.45}
    d["climb"] = {"reach": 1.0, "solid": 2.5, "ladder": 2.5, "lift": 3.9, "hatch": 2.6}
    d["bar"] = {"wide": {"low": 0.6, "high": 2.1}, "over": 0.85, "slow": 0.4}
    d["_note3"] = "floors: k what it is, x and w where, y the height; way and by: the ladder, lift or hatch that leads there (without them only a jump). bars: low is jumped over, high is slid or crawled under. jump: v speed off the ground, g the pull, every s between two, over: how high he has to be for a bite at his feet to miss. climb: units a second; solid: from this height on a floor stops a round. foes: up how far above himself he reaches, climb his speed on a ladder, low he goes for the feet. was: the doors and holes the place had, to draw one of each from."
    d["aim"]["steep"] = 1.4
    d["grenade"]["high"] = 2.6
    d["director"]["deep"] = 22
    for k, more in {"walker": {"up": 1.7, "climb": 1.3}, "runner": {"up": 1.7, "climb": 2.4}, "hound": {"up": 0.8, "low": True}, "krasnukh": {"up": 2.5, "climb": 0.9}, "boss": {"up": 3.8, "low": True}}.items():
        d["foes"][k].update(more)
    json.dump(d, open(PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
