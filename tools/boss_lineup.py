#!/usr/bin/env python3
"""The obligatory look after every generation: the bosses as they stand in the game between ordinary enemies, one style or not.
usage: python3 tools/boss_lineup.py <out.jpg> [bosses in a picture] [picture number]"""
import json, sys
from PIL import Image
C = json.load(open("assets/data/cast_enemies.json"))
T = json.load(open("assets/data/tuning.json"))
S = {("b_" + s["id"]): s for s in json.load(open("assets/data/campaign.json"))["stages"]}
U = 62


def stand(kind, high):
    c = C[kind]
    im = Image.open("assets/sprites/cast/enemies/%s_act.%s" % (c.get("as", kind), c.get("ext", "png"))).convert("RGBA")
    x, y, w, h = c["act"][0]["rect"]
    k = high * U / c["tall"]
    return im.crop((x, y, x + w, y + h)).resize((max(1, int(w * k)), max(1, int(h * k))), Image.LANCZOS)


if __name__ == "__main__":
    per, page = int(sys.argv[2]) if len(sys.argv) > 2 else 40, int(sys.argv[3]) if len(sys.argv) > 3 else 0
    names = [k for k in C if k.startswith("b_")][page * per:(page + 1) * per]
    crowd = ["walker", "runner", "diver", "nurse", "soldier", "bride"]
    out = Image.new("RGB", (1700, 1300), (62, 66, 92))
    x, y = 10, 320
    for i, n in enumerate(names):
        for kind, high in ([(crowd[i // 6 % 6], 2.4)] if i % 6 == 0 else []) + [(n, 4.0 if "foe" not in S.get(n, {}) else 3.3)]:
            if kind not in C:
                continue
            im = stand(kind, high)
            if x + im.width > 1690:
                x, y = 10, y + 320
            out.paste(im, (x, y - im.height), im)
            x += im.width + 6
    out.save(sys.argv[1], quality=88)
