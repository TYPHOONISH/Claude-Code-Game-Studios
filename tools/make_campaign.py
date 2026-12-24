#!/usr/bin/env python3
"""Builds the campaign of Vesperrot from the hand-written texts.

design/narrative/campaign.txt          480 stages: kind, name, brief, both languages
design/narrative/campaign_scenes.txt   the scenes between them
tools/campaign_keys.json               the 18 stages whose waves were made by hand

Writes assets/data/campaign.json, the chapters of assets/data/meta.json, the scenes of assets/data/story.json and the
English of assets/data/en.json. The crowds are dealt with a fixed seed: the same texts always give the same campaign.
Usage: python3 tools/make_campaign.py
"""
import json
import os
import random
import re
from places_extra import PLACES
from foes_extra import FOES, cost_of

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "assets", "data")
TEXT = os.path.join(ROOT, "design", "narrative")

# what one of them weighs in a wave
COST = dict(walker=1.0, runner=1.0, hound=1.2, sieve=2.0, spitter=2.0, granny=2.6, hooded=3.2, coffin=2.8, bride=2.0,
            guard=3.0, screamer=2.2, gasman=2.0, soldier=2.4, krasnukh=7.0, diver=8.0, **{k: cost_of(k) for k in FOES})
# who lives where: the usual crowd, and those who join as the chapter goes on
ROSTER = {
    "metro": (["walker", "runner", "hound"], ["sieve", "granny", "gasman", "hooded", "spitter", "krasnukh"]),
    "cemetery": (["walker", "runner", "coffin"], ["bride", "hooded", "screamer", "granny", "spitter", "krasnukh"]),
    "city": (["walker", "runner", "hound", "sieve"], ["guard", "bride", "gasman", "hooded", "screamer", "krasnukh"]),
    "lab": (["walker", "runner", "spitter"], ["guard", "gasman", "sieve", "hound", "granny", "coffin", "krasnukh"]),
    "drain": (["walker", "runner", "hound", "spitter"], ["gasman", "granny", "sieve", "screamer", "diver", "krasnukh"]),
    "base": (["soldier", "walker", "hound"], ["guard", "gasman", "runner", "screamer", "bride", "krasnukh"]),
}
AIR = {"metro2": ["snow"], "cemetery2": ["blizzard", "snow"], "drain2": ["snow"], "city2": ["snow", "blizzard"],
       "base2": ["snow", "blizzard"], "lab2": ["", "snow"],
       "metro3": ["", "", "fog"], "cemetery3": ["rain", "fog", ""], "drain3": ["spores", ""], "city3": ["", "fog", "rain"],
       "base3": ["rain", "", "fog"], "lab3": ["", "spores"], "metro4": ["ash", "", "dust"], "cemetery4": ["embers", "dust", "ash"],
       "drain4": ["dust", ""], "base4": ["ash", "embers", "dust"], "city4": ["embers", "dust"], "lab4": ["dust", "", "dust"]}
# places of the stages that name none, two or three stages each; one whose words speak of a place goes there
WAY = {
    "metro": "platform platform depot platform train depot platform depot train depot", 
    # acts II to IV: twenty stages, a place for each; no act borrows a place of another one
    "metro2": "icestation icestation icestation fair icestation icestation icestation icestation icestation icestation icecave icestation fair icecave outpost icestation icecave icestation icestation icestation",
    "metro3": "cleanstation cleanstation cleanstation cleanstation cleanstation cleanstation dispatch cleanstation cleanstation twinstreet cleanstation cleanstation cleanstation cleanstation mall cleanstation dispatch cleanstation cleanstation cleanstation",
    "metro4": "skytrain skytrain skytrain barricade skytrain skytrain flooded skytrain skytrain skytrain skytrain skytrain orchard skytrain skytrain skytrain flooded flooded skytrain skytrain",
    "cemetery": "cemetery cemetery crypt cemetery crypt cemetery yard cemetery crypt crypt",
    "cemetery2": "snowforest snowforest snowforest snowforest icestation snowforest snowforest fair snowforest snowforest snowforest snowforest outpost snowforest fair snowforest icecave snowforest snowforest snowforest",
    "cemetery3": "riverside riverside riverside riverside riverside riverside port riverside riverside twinstreet riverside riverside riverside riverside riverside riverside riverside riverside greenhouse riverside",
    "cemetery4": "orchard orchard orchard orchard chapel orchard barricade orchard chapel orchard chapel orchard chapel orchard orchard orchard orchard orchard chapel orchard",
    "city": "street street yard street pumpkins yard street pumpkins yard street",
    "city2": "fair fair fair fair fair fair fair fair fair hospital fair fair fair fair snowforest hospital fair hospital fair fair",
    "city3": "twinstreet twinstreet twinstreet mall twinstreet mall twinstreet twinstreet twinstreet mall twinstreet twinstreet twinstreet twinstreet twinstreet twinstreet mall twinstreet dispatch twinstreet",
    "city4": "barricade barricade barricade skytrain barricade barricade barricade barricade orchard orchard barricade barricade barricade barricade skytrain barricade barricade barricade barricade barricade",
    "lab": "lab lab pumps lab lab base lab pumps lab lab",
    "lab2": "core core core hospital core core core core hospital core core core icecave hospital core core core core core core",
    "lab3": "studio studio studio studio studio studio dispatch studio studio dispatch studio studio studio studio antenna antenna antenna antenna antenna antenna",
    "lab4": "moonsurface moonsurface moonsurface moonsurface moonsurface moonsurface moon moon moonsurface moonsurface moonsurface moon moon moon moon moonsurface moonsurface moon moonsurface moonsurface",
    "drain": "sewer sewer pumps sewer pumps depot sewer pumps sewer pumps",
    "drain2": "icecave icecave icecave icecave snowforest icecave icecave icecave icecave icestation icecave icecave icecave icecave core icecave icecave icecave icestation icecave",
    "drain3": "greenhouse greenhouse greenhouse roots greenhouse greenhouse greenhouse greenhouse greenhouse greenhouse roots roots greenhouse greenhouse greenhouse roots greenhouse greenhouse greenhouse roots",
    "drain4": "dam dam dam dam dam flooded dam dam flooded dam flooded dam dam flooded dam dam dam dam dam dam",
    "base": "base base roof base depot base yard roof base roof",
    "base2": "outpost outpost outpost outpost outpost outpost outpost outpost icestation outpost outpost outpost tower outpost tower tower tower outpost tower tower",
    "base3": "port port dispatch port port port port port port dispatch antenna antenna port port port port antenna antenna port port",
    "base4": "launchpad hangar launchpad launchpad barricade launchpad hangar hangar launchpad launchpad launchpad launchpad launchpad launchpad launchpad launchpad hangar launchpad hangar launchpad"}
SPOKEN = [("depot", "депо"), ("crypt", "склеп|крипт"), ("pumps", "насос|вентил|шлюз|фильтр"), ("yard", " двор|^двор|подъезд|качел|детск")]
INDOORS = tuple(p for p, v in PLACES.items() if v[1] != 1) + ("icestation", "icecave", "core", "cleanstation", "greenhouse", "studio", "platform", "train", "carriage", "lab", "sewer", "depot", "flooded", "dispatch", "crypt", "chapel", "pumps", "roots", "mall", "hangar", "hospital")


# the second places of every location (tools/places_extra.py): which stage of the chapter, counted from 0, stands where
MORE = {
    "metro": {1: "ringhall", 4: "carriage", 5: "tracks", 6: "carriage", 7: "carriage", 8: "depot", 9: "ringhall", 10: "carriage", 12: "ringhall", 13: "trainroof", 14: "train", 15: "tracks", 16: "carriage", 17: "platform", 18: "ringhall", 19: "tracks"},
    "cemetery": {1: "angels", 5: "angels", 9: "catacombs", 11: "angels", 14: "angels", 16: "catacombs", 18: "catacombs", 19: "angels"},
    "city": {2: "highway", 6: "cinema", 7: "highway", 8: "street", 15: "highway", 16: "cinema", 18: "highway", 19: "cinema"},
    "lab": {2: "capsules", 6: "capsules", 9: "capsules", 10: "lab", 12: "reactor", 14: "capsules", 15: "reactor", 17: "capsules", 19: "reactor"},
    "drain": {0: "collector", 4: "collector", 5: "raft", 9: "collector", 11: "raft", 13: "collector", 15: "collector", 17: "raft", 18: "collector"},
    "base": {2: "bunker", 4: "bunker", 5: "base", 6: "convoy", 8: "bunker", 9: "convoy", 12: "bunker", 14: "base", 16: "bunker"},
    "metro2": {4: "snowtrain", 5: "icetracks", 7: "icetracks", 9: "icetracks", 11: "icetracks", 14: "snowtrain", 17: "icetracks", 19: "snowtrain"},
    "cemetery2": {4: "logchurch", 5: "frozenlake", 9: "logchurch", 11: "logchurch", 12: "frozenlake", 15: "logchurch", 16: "frozenlake", 18: "logchurch"},
    "drain2": {1: "icefall", 3: "shiphold", 4: "icecave", 5: "icefall", 8: "shiphold", 9: "icefall", 12: "icefall", 14: "icefall", 15: "shiphold", 17: "shiphold", 19: "icefall"},
    "city2": {1: "icerink", 2: "toyshop", 6: "icerink", 7: "toyshop", 10: "icerink", 11: "toyshop", 12: "icerink", 16: "toyshop", 19: "icerink"},
    "base2": {1: "armory", 4: "cablecar", 5: "armory", 7: "armory", 10: "cablecar", 12: "armory", 16: "cablecar"},
    "lab2": {2: "coldstore", 4: "coldstore", 5: "crystalgate", 7: "coldstore", 9: "crystalgate", 11: "crystalgate", 14: "coldstore", 15: "crystalgate", 17: "coldstore", 19: "crystalgate"},
    "metro3": {1: "whitetracks", 4: "pearltrain", 6: "pearltrain", 12: "whitetracks", 17: "whitetracks", 19: "pearltrain"},
    "cemetery3": {1: "ferry", 4: "boathouse", 6: "boathouse", 8: "boathouse", 11: "boathouse", 13: "boathouse", 14: "ferry", 16: "ferry", 17: "boathouse"},
    "drain3": {2: "rootcellar", 4: "aviary", 6: "rootcellar", 8: "aviary", 12: "rootcellar", 13: "aviary", 17: "rootcellar", 18: "aviary"},
    "city3": {3: "sleepcafe", 8: "sleepcafe", 11: "theatre", 13: "theatre", 15: "sleepcafe", 19: "theatre"},
    "base3": {1: "shipdeck", 3: "warehouse", 6: "shipdeck", 8: "shipdeck", 13: "warehouse", 14: "shipdeck", 18: "warehouse", 19: "shipdeck"},
    "lab3": {2: "tapearchive", 4: "dispatch", 6: "tapearchive", 8: "tapearchive", 12: "towerlift", 13: "tapearchive", 16: "towerlift", 18: "towerlift"},
    "metro4": {1: "skytracks", 4: "skytracks", 8: "redtrain", 9: "skytracks", 13: "redtrain", 15: "skytracks", 18: "skytracks", 19: "redtrain"},
    "cemetery4": {1: "beehives", 3: "beehives", 7: "wedding", 9: "beehives", 14: "beehives", 16: "wedding", 17: "beehives"},
    "drain4": {1: "spillway", 3: "turbines", 6: "spillway", 9: "turbines", 11: "spillway", 12: "turbines", 14: "spillway", 16: "turbines", 17: "spillway", 19: "spillway"},
    "base4": {2: "mission", 5: "gantry", 6: "mission", 10: "mission", 12: "gantry", 15: "gantry", 17: "mission"},
    "city4": {2: "townhall", 5: "rooftops", 7: "townhall", 8: "rooftops", 10: "rooftops", 11: "townhall", 16: "townhall", 17: "rooftops", 18: "rooftops"},
    "lab4": {2: "crater", 4: "veins", 9: "crater", 10: "veins", 13: "veins", 15: "veins", 16: "crater", 18: "crater"},
}


def where_to(c, pos, row):
    """The place of a stage: written, spoken of, or the next one on the way of its chapter."""
    if c["act"] > 1:
        return WAY[c["id"]].split()[pos]
    if row.get("place"):
        return row["place"]
    if row["kind"] in "ea" or row["kind"] == "d" and c["id"] in ("cemetery3",):
        return c["places"][0]                 # the plane and the road need a street
    said = row["name"] + " " + row["brief"]
    ours = set(" ".join(v for k, v in WAY.items() if k.rstrip("234") == c["id"].rstrip("234")).split())
    for place, words in SPOKEN:
        if place in ours and re.search(words, said.lower()):
            return place
    return WAY[c["id"]].split()[pos // 2]


RAIN = {"city": ["", "", "rain"], "base": ["", "rain", ""], "cemetery": ["", "", "", "rain"]}
STAGES = 20
HALF = 239         # by this stage fights are as long as they get


WORDS = {"Сто двадцать": 120, "Двадцать пять": 25, "семьдесят": 70, "Восемьдесят": 80, "Девяносто": 90, "Сотня": 100, "Сто фамилий": 100, "Сто десять": 110}


def said(brief, among):
    """The number the brief itself names, so the text and the counter agree."""
    return next((n for w, n in among.items() if w in brief), None)


def curve(i, n):
    """Strength of stage i of n: health and damage of everybody."""
    u = min(1.0, i / HALF)
    more = max(0, i - HALF) / HALF              # after two acts the hero is nearly full-grown: a gentler slope
    return round(1.0 + 4.8 * u ** 1.05 + 2.2 * more, 3), round(1.0 + 1.8 * u ** 1.05 + 0.6 * more, 3)


def natives(chapter, place):
    """The monsters made for this location that are at home in this place; any other of the act when none is."""
    act = chapter[-1] if chapter[-1] in "234" else ""
    ours = [k for k, f in FOES.items() if f["chapter"] == chapter]
    guests = [k for k, f in FOES.items() if f["chapter"] != chapter and (f["chapter"][-1] if f["chapter"][-1] in "234" else "") == act and place in f["places"]]
    return [k for k in ours if place in FOES[k]["places"]] or ours, guests


def crowd(rng, chapter, pos, budget, place="", nth=0):
    """One wave: two or three of the usual ones, a few of those who have already joined, and those made for this place."""
    usual, later = ROSTER[chapter.rstrip("234")]
    open_ = later if chapter[-1] in "234" else later[: 1 + round(pos / (STAGES - 1) * (len(later) - 1))]
    wave = {}
    left = budget
    picks = rng.sample(usual, min(len(usual), rng.choice([2, 3]))) + rng.sample(open_, min(len(open_), rng.choice([1, 2, 2, 3])))
    first = 2 if chapter == "metro" else 0                  # the very first stages stay simple
    ours, guests = natives(chapter, place)
    if place and pos >= first and nth != 0:                 # the first wave is the usual crowd, then come the locals
        own = [rng.choice(ours)] if pos < 6 or nth % 2 else ours[:2]
        if guests and pos > 7 and nth % 3 == 2:
            own.append(rng.choice(guests))
        picks = own + [k for k in picks if k not in own][: 4 - len(own)]
    share = sorted((rng.uniform(0.6, 1.4) for _ in picks), reverse=True)
    for kind, s in zip(picks, share):
        many = max(1, round(budget * s / sum(share) / COST[kind]))
        many = min(many, {"krasnukh": 3, "diver": 2, "granny": 3, "screamer": 2, "hooded": 4, "guard": 4, "coffin": 4, "bride": 4, "gasman": 4}.get(kind, (1 if budget < 20 else 2) if FOES.get(kind, {}).get("num", {}).get("big") else 4 if kind in FOES else 12))
        wave[kind] = many
        left -= many * COST[kind]
    if left > 1.0:
        wave["walker"] = wave.get("walker", 0) + int(left)
    return wave


def parse():
    chapters, en = [], {}
    for line in open(os.path.join(TEXT, "campaign.txt"), encoding="utf-8"):
        line = line.rstrip("\n")
        if not line or line.startswith("#"):
            continue
        cells = [c.strip() for c in line.lstrip("@").split("|")]
        if line.startswith("@"):
            chapters.append(dict(id=cells[0], act=int(cells[1]), icon=cells[2], color=cells[3], places=cells[4].split(), name=cells[5], rows=[]))
            en[cells[5]] = cells[6]
            continue
        rows = chapters[-1]["rows"]
        if line.startswith("="):
            rows.append(dict(key=line[1:].strip()))
            continue
        kind, name, name_en, brief, brief_en, more = cells
        opts = dict(re.findall(r"(place|foe|boss|air|mod)=(.*?)(?=\s+(?:place|foe|boss|air|mod)=|$)", more))
        en[name], en[brief] = name_en, brief_en
        if "boss" in opts:
            opts["boss"], en_boss = opts["boss"].split("/")
            en[opts["boss"]] = en_boss
        rows.append(dict(kind=kind, name=name, brief=brief, **opts))
    return chapters, en


def build(chapters, keys):
    out, n = [], sum(len(c["rows"]) for c in chapters)
    level = dict(escape=0, escort=0, defend=0, ride=0)
    for c in chapters:
        assert len(c["rows"]) == STAGES, (c["id"], len(c["rows"]))
        for pos, row in enumerate(c["rows"]):
            i = len(out)
            hp, dmg = curve(i, n)
            rng = random.Random("%s %d" % (c["id"], pos))
            if "key" in row:
                s = dict(next(k for k in keys if k["id"] == row["key"]))
                s.pop("sub", None)
                s.update(hp=hp, dmg=dmg)
                if s.get("goal") in ("survive", "kills"):
                    s["waves"] = [crowd(rng, c["id"], pos, 9 + 7 * min(1.0, i / HALF) + w, MORE.get(c["id"], {}).get(pos, s["place"]), w) for w in range(6)]
                row["id"] = s["id"]
                s["place"] = MORE.get(c["id"], {}).get(pos, s["place"])
                if s.get("goal") not in ("survive", "kills") and s.get("waves") and pos > 1:      # the locals join the crowds made by hand
                    s["waves"] = [dict(w) for w in s["waves"]]
                    ours, _ = natives(c["id"], s["place"])
                    for w in range(1, len(s["waves"])):
                        if not {"boss", "third", "foe"} & set(s["waves"][w]):
                            s["waves"][w][ours[w % len(ours)]] = 1 + (pos > 6 and not FOES[ours[w % len(ours)]]["num"].get("big"))
                out.append(s)
                continue
            u = min(1.0, i / HALF)
            kind = row["kind"]
            s = dict(id="%s_%02d" % (c["id"], pos + 1), name=row["name"], brief=row["brief"], hp=hp, dmg=dmg)
            row["id"] = s["id"]
            s["place"] = MORE.get(c["id"], {}).get(pos) or where_to(c, pos, row)
            sky = AIR.get(c["id"]) or RAIN.get(c["id"]) or [""]
            air = row.get("air") or sky[pos % len(sky)]
            if air and not (s["place"] in INDOORS and air == "rain"):
                s["air"] = air
            if "mod" in row:
                s["mod"] = row["mod"]
            s["elite"] = round(0.0 if i < 8 else 0.03 + 0.09 * u, 3)
            budget = 14.0 + 16.0 * u
            waves = lambda many, b: [crowd(rng, c["id"], pos, b * (0.8 + 0.4 * w / max(1, many - 1)), s["place"], w) for w in range(many)]
            if kind == "w":
                s["waves"] = waves(6 + (i > 4) + round(5 * u ** 0.8), budget)
            elif kind == "s":
                time = said(row["brief"], {"полторы минуты": 90, "вух минут": 120, "ве минуты": 120, "Дай ему две": 120})
                s.update(goal="survive", target=time or int(round((140 + 130 * u) / 5) * 5), waves=waves(6, budget * 0.9))
            elif kind == "k":
                s.update(goal="kills", target=said(row["brief"], WORDS) or int(round((90 + 190 * u ** 0.8) / 5) * 5), waves=waves(6, budget))
            elif kind == "r":
                limit = said(row["brief"], {"полторы минуты": 90, "девяносто секунд": 90, "Девяносто секунд": 90, "минут": 60, "Минут": 60}) or 90
                s.update(goal="kills", target=int(limit / 2.4), limit=limit, pace=0.55, waves=waves(5, budget * 0.8))
            elif kind == "c":
                s.update(goal="collect", target=int(round(18 + 22 * u)), waves=waves(6, budget * 0.9))
            elif kind == "d":
                level["defend"] += 1
                s.update(rule="defend", level=level["defend"], waves=waves(6 + round(4 * u), budget))
            elif kind in "ea":
                rule = "escape" if kind == "e" else "escort"
                level[rule] += 1
                s.update(rule=rule, goal="reach", level=level[rule], target=(100 if kind == "e" else 80) + min(96, 12 * (level[rule] - 1)))
                s.update(level=min(5, level[rule]), hp=round(s["hp"] * 0.94, 3), dmg=round(s["dmg"] * 0.75, 3))      # nowhere to hide on the road
            elif kind == "t":                                    # through a train; the length ends in the middle of a carriage
                level["ride"] += 1
                s.update(rule="ride", goal="reach", level=level["ride"], target=108 + 36 * (level["ride"] - 1))
                s.update(hp=round(s["hp"] * 0.94, 3), dmg=round(s["dmg"] * 0.8, 3))
            elif kind == "m":
                s.update(foe=row["foe"], boss_name=row["boss"], waves=waves(5 + round(4 * u ** 0.8), budget))
                last = crowd(rng, c["id"], pos, budget * 0.7, s["place"], 1)
                s["waves"].append(dict(foe=1, **last))
            elif kind == "b":
                s.update(boss_name=row["boss"], boss_hp=round(1.2 + 0.5 * u, 2), waves=waves(5 + round(4 * u ** 0.8), budget))
                last = crowd(rng, c["id"], pos, budget * 0.6, s["place"], 1)
                s["waves"].append(dict(boss=1, **last))
            else:
                raise SystemExit("unknown kind " + kind)
            s.setdefault("pace", round(0.8 - 0.25 * u, 2))
            s["crowd"] = 9 + (u > 0.3) + (u > 0.65)
            out.append(s)
    return out


def scenes(chapters):
    """The scenes file as {id: {title, lines}}, plus what plays after a stage, plus the English."""
    made, after, en, cur = {}, {}, {}, None
    for line in open(os.path.join(TEXT, "campaign_scenes.txt"), encoding="utf-8"):
        line = line.strip()
        if line.startswith("## "):
            at, title, title_en = [c.strip() for c in line[3:].split("|")]
            sid = "after_" + at[1:] if at[0] == "+" else at
            if at[0] == "+":
                after[at[1:]] = sid
            cur = made[sid] = dict(title=title, lines=[])
            en[title] = title_en
        elif line and not line.startswith("#"):
            who, text = line.split(":", 1)
            ru, eng = [c.strip() for c in text.split(" | ")]
            pic = re.match(r"(\w+|-)\[(\w+)\]", who)
            who, pic = (pic.group(1), pic.group(2)) if pic else (who, None)
            one = {}
            if pic:
                one["pic"] = pic
            if who != "-":
                one["who"] = who
            one["text"] = ru
            cur["lines"].append(one)
            en[ru] = eng
    known = {r["id"] for c in chapters for r in c["rows"]}
    for sid in list(made) + list(after):
        assert re.sub("^after_", "", sid) in known, "a scene for an unknown stage: " + sid
    return made, after, en


def load(name):
    return json.load(open(os.path.join(DATA, name), encoding="utf-8"))


def save(name, what):
    with open(os.path.join(DATA, name), "w", encoding="utf-8") as f:
        json.dump(what, f, ensure_ascii=False, indent=1)
        f.write("\n")


def main():
    chapters, en = parse()
    keys = json.load(open(os.path.join(ROOT, "tools", "campaign_keys.json"), encoding="utf-8"))
    stages = build(chapters, keys)
    with open(os.path.join(DATA, "campaign.json"), "w", encoding="utf-8") as f:
        f.write('{\n "_note": "Made by tools/make_campaign.py from design/narrative/campaign.txt: change it there.",\n "stages": [\n')
        f.write(",\n".join("  " + json.dumps(s, ensure_ascii=False) for s in stages))
        f.write("\n ]\n}\n")
    meta = load("meta.json")
    at = {c["id"]: c["at"] for c in meta["chapters"] if c["act"] == 1}
    spots = {      # every act has a map of its own
        2: dict(base=[205, 225], lab=[666, 225], cemetery=[1080, 234], metro=[205, 500], drain=[675, 555], city=[1080, 555]),
        3: dict(city=[205, 234], lab=[622, 225], drain=[1075, 225], metro=[205, 459], cemetery=[631, 503], base=[1080, 445]),
        4: dict(lab=[1075, 150], base=[1064, 347], drain=[1075, 555], city=[666, 555], cemetery=[206, 312], metro=[205, 500])}
    where = lambda c: at[c["id"]] if c["act"] == 1 else spots[c["act"]][c["id"][:-1]]
    meta["chapters"] = [dict(id=c["id"], act=c["act"], name=c["name"], icon=c["icon"], at=where(c), color=c["color"], missions=[r["id"] for r in c["rows"]]) for c in chapters]
    save("meta.json", meta)
    story = load("story.json")
    old = {k: v for k, v in story["scenes"].items() if not re.match(r"(after_)?(metro|cemetery|city|lab|drain|base)[234]?_\d\d$", k)}
    more, after, en2 = scenes(chapters)
    story["after"] = {k: v for k, v in story["after"].items() if v in old}
    story["after"].update(after)
    story["scenes"] = dict(old, **more)
    order = ["intro"]
    for s in stages:
        order += [x for x in (s["id"], story["after"].get(s["id"])) if x in story["scenes"]]
    story["order"] = order
    assert set(order) == set(story["scenes"]), set(order) ^ set(story["scenes"])
    save("story.json", story)
    words = load("en.json")
    words.update(en)
    words.update(en2)
    save("en.json", words)
    print("%d stages, %d scenes, %d lines" % (len(stages), len(order), sum(len(s["lines"]) for s in story["scenes"].values())))


if __name__ == "__main__":
    main()
