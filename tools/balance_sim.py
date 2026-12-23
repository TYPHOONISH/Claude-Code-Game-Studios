#!/usr/bin/env python3
"""Vesperrot economy simulation (pure python, no deps).

Reads assets/data/tuning.json and models, in line with src/main.gd:
  coin per kill  = round(coin_value * (1 + combo // 5) * kind.coin_mult)      (main.gd ~1127)
  win payout     = coins; loss payout = coins * death_coin_frac               (_finish)
  upgrade_cost   = cost_base * (level + 1), max_level levels                  (upgrade_cost)
  xp_for_level   = round(level_base * level_growth ** (level - 1))            (xp_for_level)
  xp per run     = kills*per_kill + (win_bonus + stars*per_star if win)       (_finish)
  crystals       = gems.drop per ordinary kill + big_kinds + level_gems/level up

Player behaviour (win rate, combo breaks, stars, coin share at death) is an ASSUMPTION
per skill profile -- see PROFILES. Change them to match playtest telemetry.

Usage: python3 tools/balance_sim.py [path/to/tuning.json] [--override key=value ...]
"""
import json
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TUNING = os.path.join(ROOT, "assets", "data", "tuning.json")

# win: P(win); brk: P(combo resets after any kill); p_hp/p_combo: P(extra star | win);
# dead_frac: share of the mission's coins earned before dying.
PROFILES = {
    "casual": dict(win=0.65, brk=0.12, p_hp=0.35, p_combo=0.25, dead_frac=0.55),
    "good":   dict(win=0.90, brk=0.05, p_hp=0.65, p_combo=0.60, dead_frac=0.60),
}
UPGRADABLE = ["pistol", "rifle", "shotgun", "katana", "grenade", "minigun", "plasma", "armor"]
BASE_OWNED = ["pistol", "rifle", "shotgun", "katana", "grenade"]
BOSS_ADDS = {"walker": 2, "runner": 1}  # boss phase 2 spawns 3 adds
SIM_RUNS = 4000


def load(path=TUNING, overrides=None):
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    for ov in overrides or []:
        k, v = ov.split("=", 1)
        node = t
        parts = k.split(".")
        for p in parts[:-1]:
            node = node[p]
        node[parts[-1]] = json.loads(v)
    return t


def rogue_wave(t, n, place=""):
    """Mirror of main.gd wave_def for generated waves."""
    r = t["rogue"]
    d = {"walker": int(r["walker_base"] + r["walker_per_wave"] * n)}
    if n >= r["sieve_from"]:
        d["sieve"] = (n - 1) // 2
    if n >= r["runner_from"]:
        d["runner"] = n // 2
    if n >= r["spitter_from"]:
        d["spitter"] = (n - 1) // 3
    if n >= r["krasnukh_from"]:
        d["krasnukh"] = 1 + (n - r["krasnukh_from"]) // 4
    if n >= r.get("hooded_from", 99):
        d["hooded"] = (n - 1) // 3
    own = r["locals"].get(place, [])
    for i, k in enumerate(own):
        many = (n - r["locals_from"] + len(own) - i) // len(own)
        if n >= r["locals_from"] and many > 0:
            d[k] = many
    if n % r["boss_every"] == 0:
        d["boss"] = 1
    return d


def kill_list(t, m):
    """Ordered list of enemy kinds killed in one full clear of mission m."""
    goal = m.get("goal", "waves")
    kinds = []
    if goal == "waves":
        for w in m["waves"]:
            for k, c in w.items():
                kinds += [k] * c
                if k == "boss":
                    for kk, cc in BOSS_ADDS.items():
                        kinds += [kk] * cc
        return kinds
    if goal == "kills":
        n = 1
        while len(kinds) < m["target"]:
            for k, c in rogue_wave(t, n, m.get("place", "")).items():
                kinds += [k] * c
            n += 1
        return kinds[: m["target"]]
    # survive: ~1 kill per 1.3 s of the timer (spawn_interval 0.85, max_alive 9, kill-limited)
    want = int(m["target"] / 1.3)
    n = 1
    while len(kinds) < want:
        for k, c in rogue_wave(t, n, m.get("place", "")).items():
            kinds += [k] * c
        n += 1
    return kinds[:want]


def mission_seconds(m):
    g = m.get("goal", "waves")
    if g == "survive":
        return m["target"] + 10
    if g == "kills":
        return m["target"] * 1.7 + 10
    return 115


def run_coins(t, kinds, prof, rng):
    """One run: returns (coins_if_cleared, kills, gems, best_combo)."""
    combo = best = coins = gems = 0
    gd = t["gems"]
    for k in kinds:
        combo += 1
        best = max(best, combo)
        mult = t[k].get("coin_mult", 1)
        coins += int(round(t["coin_value"] * (1 + combo // 5) * mult))
        big = gd["big_kinds"].get(k, 0)
        gems += big if big else (1 if rng.random() < gd["drop"] else 0)
        if rng.random() < prof["brk"]:
            combo = 0
    return coins, len(kinds), gems, best


def xp_for_level(t, lv):
    x = t["xp"]
    return int(round(x["level_base"] * x["level_growth"] ** (lv - 1)))


def simulate_missions(t, prof, rng):
    out = []
    xp = t["xp"]
    for m in t["missions"]:
        kinds = kill_list(t, m)
        acc = dict(coins=0.0, xp=0.0, gems=0.0, stars=0.0)
        for _ in range(SIM_RUNS // 4):
            coins, kills, gems, best = run_coins(t, kinds, prof, rng)
            win = rng.random() < prof["win"]
            if win:
                stars = 1 + (rng.random() < prof["p_hp"]) + (rng.random() < prof["p_combo"])
                acc["coins"] += coins
                acc["xp"] += kills * xp["per_kill"] + xp["win_bonus"] + stars * xp["per_star"]
                acc["gems"] += gems
                acc["stars"] += stars
            else:
                f = prof["dead_frac"]
                acc["coins"] += coins * f * t["death_coin_frac"]
                acc["xp"] += kills * f * xp["per_kill"]
                acc["gems"] += gems * f
        n = SIM_RUNS // 4
        out.append(dict(id=m["id"], kills=len(kinds), secs=mission_seconds(m),
                        coins=acc["coins"] / n, xp=acc["xp"] / n, gems=acc["gems"] / n))
    return out


def purchases(t):
    """Every coin / crystal purchase: (name, price, currency)."""
    a = t["armory"]
    items = []
    for it in UPGRADABLE:
        for lv in range(a["max_level"]):
            items.append((f"{it} ур.{lv + 1}", a["cost_base"] * (lv + 1), "coins"))
    for it in ("minigun", "plasma"):
        items.append((f"разблок. {it}", t[it]["cost"], "coins"))
    for sid, s in t["skins"].items():
        if "gems" in s:
            items.append((f"скин {sid}", s["gems"], "gems"))
        else:
            items.append((f"скин {sid}", s["cost"], "coins"))
    return items


def level_after(t, xp_total):
    lv, left = 1, xp_total
    while left >= xp_for_level(t, lv):
        left -= xp_for_level(t, lv)
        lv += 1
    return lv


def main():
    args = sys.argv[1:]
    overrides = []
    if "--override" in args:
        i = args.index("--override")
        overrides = args[i + 1:]
        args = args[:i]
    t = load(args[0] if args else TUNING, overrides)
    a = t["armory"]
    print("=== Vesperrot economy sim ===")
    print(f"coin_value={t['coin_value']} cost_base={a['cost_base']} dmg/lvl={a['dmg_per_level']} "
          f"death_frac={t['death_coin_frac']} rogue_frac={t['rogue']['coin_frac']}")

    summary = {}
    for pname, prof in PROFILES.items():
        rng = random.Random(1234)
        res = simulate_missions(t, prof, rng)
        print(f"\n--- profile: {pname} (win={prof['win']}, combo-break={prof['brk']}) ---")
        print(f"{'mission':<14}{'kills':>6}{'sec':>6}{'coins':>8}{'xp':>7}{'gems':>6}")
        for r in res:
            print(f"{r['id']:<14}{r['kills']:>6}{r['secs']:>6.0f}{r['coins']:>8.0f}{r['xp']:>7.0f}{r['gems']:>6.1f}")
        n = len(res)
        avg_c = sum(r["coins"] for r in res) / n
        avg_x = sum(r["xp"] for r in res) / n
        avg_g = sum(r["gems"] for r in res) / n
        avg_s = sum(r["secs"] for r in res) / n
        print(f"AVG per mission: coins={avg_c:.0f} xp={avg_x:.0f} kill-gems={avg_g:.2f} "
              f"time={avg_s:.0f}s  -> coins/hour={avg_c * 3600 / avg_s:.0f}")

        # purchases
        print("\nMissions to afford each purchase (price / avg coins; gems incl. level-up gems):")
        flags = []
        total_coin_cost = 0
        # gems per mission = kill gems + level ups (computed below)
        lvl_per_mission = None
        cum = 0.0
        # missions-per-level
        mpl = []
        lv = 1
        xp_acc = 0.0
        missions_done = 0
        while lv < 15 and missions_done < 2000:
            xp_acc += avg_x
            missions_done += 1
            nl = level_after(t, int(xp_acc))
            while nl > lv:
                mpl.append((lv + 1, missions_done))
                lv += 1
        gem_per_mission_lv = (len(mpl) / mpl[-1][1]) * t["xp"]["level_gems"] if mpl else 0
        gem_rate = avg_g + gem_per_mission_lv
        for name, price, cur in purchases(t):
            rate = avg_c if cur == "coins" else gem_rate
            need = price / rate
            tag = ""
            if need < 1.0:
                tag = "TOO CHEAP (<1)"
            elif need > 15.0:
                tag = "TOO EXPENSIVE (>15)"
            if cur == "coins":
                total_coin_cost += price
            if tag or name.split()[0] in ("скин", "разблок.") or name.endswith("ур.1") or name.endswith("ур.5"):
                print(f"  {name:<24}{price:>6} {cur:<6} {need:>6.1f} missions  {tag}")
            if tag:
                flags.append((name, tag))
        print(f"\nTotal coin sinks: {total_coin_cost}  -> time-to-max: {total_coin_cost / avg_c:.0f} missions "
              f"(~{total_coin_cost / avg_c * avg_s / 3600:.1f} h)")
        arm = sum(a['cost_base'] * (l + 1) for l in range(a['max_level'])) * len(UPGRADABLE)
        print(f"  armory upgrades only: {arm} coins -> {arm / avg_c:.0f} missions; "
              f"one item to max: {a['cost_base'] * sum(range(1, a['max_level'] + 1))} coins "
              f"({a['cost_base'] * sum(range(1, a['max_level'] + 1)) / avg_c:.1f} missions)")
        print(f"  gem income/mission: kills {avg_g:.2f} + levels {gem_per_mission_lv:.2f} = {gem_rate:.2f}")

        print("\nXP / level pace (missions needed to reach level):")
        for lvl, mis in mpl:
            need = xp_for_level(t, lvl - 1)
            mark = "  <- slow (>15 missions/level)" if need / avg_x > 15 else ""
            if lvl <= 6 or lvl % 5 == 0 or mark:
                print(f"  L{lvl:<3} xp-for-step={need:>6}  cumulative missions={mis:>4}  missions/level={need / avg_x:5.1f}{mark}")
        summary[pname] = (avg_c, avg_s)

        # rogue mode snapshot: reaching waves 4/8/12
        print("\nRogue (coin_frac applied), coins at death by wave reached:")
        for wmax in (4, 8, 12):
            kinds, coins = [], 0
            for n in range(1, wmax + 1):
                for k, c in rogue_wave(t, n, "platform").items():
                    kinds += [k] * c
            coins, kills, _, _ = run_coins(t, kinds, prof, random.Random(7))
            print(f"  wave {wmax:>2}: kills={kills:>4} raw={coins:>5} paid={int(coins * t['rogue']['coin_frac']):>5}")


if __name__ == "__main__":
    main()
