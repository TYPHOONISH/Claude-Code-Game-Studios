#!/usr/bin/env python3
"""Writes the monsters of tools/foes_extra.py into the game's data: their numbers (tuning.json), who lives where in the endless
modes (rogue.locals), their cost in a wave (arena.json), their pages in the bestiary (story.json), the English (en.json) and which
download brings them (packs.json). Run it after a change there, then tools/make_campaign.py.
usage: python3 tools/import_foes.py"""
import json
import os
import re
from foes_extra import FOES, SMALL, VOICE, act_of, cost_of

DATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "data")
TALL = 109.0                                       # px of a picture that make one unit of the game

WEAK = dict(ticket="shotgun", trackman="rifle", mourner="flamer", bellman="grenade", courier="rifle", scarecrow="flamer", medic="plasma",
            sample="cryo", ratman="shotgun", toad="tesla", sapper="plasma", burner="cryo", teamaid="shotgun", stoker="cryo", leshy="flamer",
            whitewolf="flamer", angler="rifle", icecrab="grenade", nutcracker="flamer", snowman="flamer", skier="minigun", yeti="flamer",
            crystal="grenade", cryolog="flamer", steward="tesla", mannequin="shotgun", ferryman="plasma", rusalka="tesla", sundew="flamer",
            gardener="minigun", sleeper="katana", mime="grenade", docker="tesla", octopus="tesla", telehead="tesla", cameraman="rifle",
            fireman="cryo", roofer="shotgun", beekeeper="flamer", groom="minigun", turbiner="tesla", welder="cryo", cosmonaut="plasma",
            fueler="flamer", banner="rifle", doorman="flamer", mooner="plasma", comet="cryo")

# the advice goes by what the monster does; the first line that fits is taken
TIPS = [("steal", "Не подпускай близко: каждый удар стоит монет.", "Keep him away: every blow costs you coins."),
        ("mend", "Стреляй в него первым, иначе бой не кончится.", "Shoot him first, or the fight will never end."),
        ("pull", "Крюк летит прямо. Рывок, и он пролетит мимо.", "The hook flies straight. Dash and it misses."),
        ("split", "Не трать всё на большого: следом поднимутся мелкие.", "Do not spend it all on the big one: small ones follow."),
        ("near", "Сначала он, потом остальные: его крик гонит всех вперёд.", "Him first, then the rest: his call drives them all on."),
        ("regrow", "Стреляй без перерыва: раны на нём затягиваются.", "Do not stop shooting: its wounds close by themselves."),
        ("charge", "Пригнулся, значит сейчас рванёт. Уходи рывком.", "When he crouches, he is about to rush. Dash away."),
        ("blink", "Исчезнет и появится ближе. Держи палец на огне.", "It vanishes and comes back closer. Keep firing."),
        ("shield", "Спереди пули отскакивают. Взрыв, клинок и ток нет.", "Bullets bounce off the front. Blasts, blades and current do not."),
        ("slam_radius", "Замахнулся: беги из красного круга.", "When it swings, get out of the red circle."),
        ("armor", "Пули его почти не берут. Взрыв и клинок берут.", "Bullets hardly hurt him. Blasts and blades do."),
        ("blast", "Взрывается. Пусть это случится среди своих.", "It blows up. Let that happen among its friends."),
        ("leap", "Прыгает издалека. Рывок навстречу, и он промахнётся.", "It leaps from afar. Dash towards it and it misses."),
        ("spit_life", "Струя короткая. Держись дальше и стреляй.", "The jet is short. Keep your distance and shoot."),
        ("range", "Бьёт издалека, а вблизи теряется.", "Strong from afar, lost up close."),
        ("", "Руки длиннее, чем кажется. Держи дистанцию.", "Its reach is longer than it looks. Keep away.")]

TOUGH, SHARP = 1.0, 0.88              # measured with tools/play_campaign.gd: with these the stages are won as often as before

def load(name):
    return json.load(open(os.path.join(DATA, name), encoding="utf-8"))


def save(name, what):
    with open(os.path.join(DATA, name), "w", encoding="utf-8") as f:
        json.dump(what, f, ensure_ascii=False, indent=1)
        f.write("\n")


def put_lines(name, table, key, at):
    """Puts `table` into the top level of a hand-kept file, one line for each entry, and leaves the rest of it as it is."""
    path = os.path.join(DATA, name)
    text = open(path, encoding="utf-8").read()
    text = re.sub(r"\n //%s begin.*?//%s end[^\n]*" % (key, key), "", text, flags=re.S)
    for k in table:
        text = re.sub(r'\n "%s": \{[^\n]*\},(?=\n)' % k, "", text)
    lines = "".join('\n "%s": %s,' % (k, json.dumps(v, ensure_ascii=False)) for k, v in table.items())
    assert text.count(at) == 1, at
    text = text.replace(at, lines + at)
    json.loads(text)
    open(path, "w", encoding="utf-8").write(text)


def main():
    en = load("en.json")
    kinds = {}
    for k, f in FOES.items():
        n = dict(f["num"])
        kinds[k] = dict(hp=round(n.pop("hp") * TOUGH), speed=n.pop("speed"), dmg=round(n.pop("dmg") * SHARP), reach=n.pop("reach"), attack_cd=n.pop("attack_cd"), hit=n.pop("hit"),
                        height=round(f["px"] / TALL, 2), **n, name=f["ru"])
        en[f["ru"]] = f["en"]
        en[f["line"]] = f["line_en"]
    for k, (big, ru, eng, size, n) in SMALL.items():
        kinds[k] = dict(n, height=round(FOES[big]["px"] * size / TALL, 2), coin_mult=1, name=ru)
        en[ru] = eng
    for k, (cry, high, end, end_high) in VOICE.items():
        kinds[k].update(cry=cry, cry_pitch=high, end=end, end_pitch=end_high)
    put_lines("tuning.json", kinds, "foes", '\n "guard": {')

    # who lives where: the ones made for this place first, then two of those who were there
    path = os.path.join(DATA, "tuning.json")
    text = open(path, encoding="utf-8").read()
    old = json.loads(text)["rogue"]["locals"]
    here = {}
    for k, f in FOES.items():
        for i, p in enumerate(f["places"]):
            here.setdefault(p, []).append((i, k))
    new = {}
    for p in list(old) + [p for p in here if p not in old]:
        mine = [k for _, k in sorted(here.get(p, []))][:3]
        new[p] = mine + [k for k in old.get(p, []) if k not in FOES][: 4 - len(mine)]
    a = text.index('"locals": {')
    b = text.index("}", a)
    text = text[:a] + '"locals": {' + ",".join('\n   "%s": %s' % (p, json.dumps(v)) for p, v in new.items()) + "\n  " + text[b:]
    json.loads(text)
    open(path, "w", encoding="utf-8").write(text)

    path = os.path.join(DATA, "arena.json")
    text = open(path, encoding="utf-8").read()
    cost = json.loads(text)["cost"]
    cost.update({k: cost_of(k) for k in FOES})
    a = text.index('"cost": {')
    text = text[:a] + '"cost": ' + json.dumps(cost) + text[text.index("}", a) + 1:]
    json.loads(text)
    open(path, "w", encoding="utf-8").write(text)

    meta = load("meta.json")
    home = {c["id"]: c["name"] for c in meta["chapters"]}
    story = load("story.json")
    story["beasts"] = [b for b in story["beasts"] if b["id"] not in FOES]
    for k, f in FOES.items():
        tip = next(t for t in TIPS if t[0] == "" or t[0] in f["num"])
        en[tip[1]] = tip[2]
        story["beasts"].append(dict(id=k, name=f["ru"], home=home[f["chapter"]], weak=WEAK[k], about=f["line"], tip=tip[1]))
    save("story.json", story)
    save("en.json", en)

    packs = load("packs.json")
    packs["_note"] = "What the web build downloads later (src/packs.gd, tools/pack_web.py). acts: places (more1 to more4: the second places of the locations of each act); trains: the wagons that go into those parts; looks: costumes; foes: the monsters of each act (tools/import_foes.py). Everything else is in the first download."
    packs["foes"] = {"foes%d" % a: [k for k in FOES if act_of(k) == a] for a in (1, 2, 3, 4)}
    save("packs.json", packs)
    print("%d kinds, %d places" % (len(kinds), len(new)))


if __name__ == "__main__":
    main()
