#!/usr/bin/env python3
"""What a player of Vesperrot has after a season: coins, crystals, pass level, upgrades, day by day.

Pay of a mission comes from balance_sim.py; days, tasks, gifts, chest and pass from assets/data/meta.json.
ASSUMPTIONS: missions a day, share of days played and share of tasks done are given by PLAYERS.
usage: python3 tools/season_sim.py"""
import json, os, random
import balance_sim as b

META = os.path.join(b.ROOT, "assets", "data", "meta.json")
PLAYERS = {"casual, 5 fights": ("casual", 5, 0.75, 0.6), "good, 8 fights": ("good", 8, 0.95, 0.9)}


def give(p, r):
    for k in ("coins", "gems", "plans", "boost"):
        p[k] += r.get(k, 0)


def season(t, m, pay, fights, active, done, gold, vip, rng):
    p = dict(coins=0, gems=0, plans=0, boost=0, xp=0, level=1, tier=0, spent=0, ups=0)
    stars, gift = 0, 0
    levels = sorted(c for c in t["armory"]["costs"] for _ in range(24))          # 8 things, 3 axes each
    tiers, full = m["pass"]["tiers"], 0
    for day in range(m["pass"]["days"]):
        if rng.random() > active:
            continue
        give(p, m["gifts"][gift % 7]); gift += 1
        lo, hi = m["shop"]["chest"]
        p["coins"] += (lo + hi) / 2 * (2 if vip else 1)
        p["gems"] += m["shop"]["chest_gems"] * (2 if vip else 1)
        for task in rng.sample(m["tasks"], m["tasks_a_day"]):
            if rng.random() < done:
                give(p, {k: task.get(k, 0) for k in ("coins", "gems")})
        if rng.random() < done:                                                  # one side mode won a day
            p["gems"] += m["escape"]["gems"]
        for _ in range(fights):
            mult = (m["vip"]["mult"] if vip else 1) * (m["boost"]["mult"] if p["boost"] > 0 else 1)
            p["boost"] -= p["boost"] > 0
            p["coins"] += pay["coins"] * mult
            p["xp"] += pay["xp"] * mult
            p["gems"] += pay["gems"]
        lv = b.level_after(t, p["xp"])
        p["gems"] += (lv - p["level"]) * t["xp"]["level_gems"]; p["level"] = lv
        new = min(12 * 3, stars + 2); p["gems"] += (new - stars) * t["stars"]["gems"]; stars = new
        tier = min(len(tiers), int(p["xp"] // m["pass"]["tier_xp"]))
        for i in range(p["tier"], tier):
            give(p, tiers[i]["free"])
            if gold:
                give(p, tiers[i]["gold"])
        p["tier"] = tier
        if tier == len(tiers) and not full:
            full = day + 1
        while p["ups"] < len(levels):
            c = levels[p["ups"]]
            if p["plans"] and c >= t["armory"]["costs"][2]:
                p["plans"] -= 1
            elif p["coins"] >= c:
                p["coins"] -= c; p["spent"] += c
            else:
                break
            p["ups"] += 1
    return p, full


def main():
    t, m = b.load(), json.load(open(META, encoding="utf-8"))
    rng = random.Random(7)
    print("%-22s %-8s %6s %6s %5s %9s %8s %9s" % ("player", "pays", "gems", "level", "tier", "full day", "upgrades", "coins/day"))
    for name, (prof, fights, active, done) in PLAYERS.items():
        res = b.simulate_missions(t, b.PROFILES[prof], rng)
        pay = {k: sum(r[k] for r in res) / len(res) for k in ("coins", "xp", "gems")}
        for label, gold, vip in (("nothing", 0, 0), ("pass", 1, 0), ("pass+VIP", 1, 1)):
            runs = [season(t, m, pay, fights, active, done, gold, vip, rng) for _ in range(200)]
            avg = lambda k: sum(r[0][k] for r in runs) / len(runs)
            ends = [f for _, f in runs if f]
            print("%-22s %-8s %6.0f %6.0f %5.0f %9s %5.0f/120 %9.0f" % (name, label, avg("gems"), avg("level"), avg("tier"), "%.0f" % (sum(ends) / len(ends)) if ends else "-", avg("ups"), (avg("spent") + avg("coins")) / m["pass"]["days"]))


if __name__ == "__main__":
    main()
