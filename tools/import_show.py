#!/usr/bin/env python3
"""Big pictures: weapons and rewards without their background, splash arts of the hero's costumes, the plane and the
camp of the journeys, and the round portraits cut from the splash arts.
Sources: design/art/sources/{show_<skin>,splash_<skin>,stage_<name>}.webp. usage: python3 tools/import_show.py [name ...]"""
import glob, json, os, sys
import numpy as np
from PIL import Image
from make_hero import ROOT, SRC
from make_enemies import cut, cut_green, figures

ART = os.path.join(ROOT, "assets/ui/art/")
STAGE = os.path.join(ROOT, "assets/sprites/stage/")
# where the face is on a splash art: x, y, half width, parts of the picture's width
FACES = {"hero_blood": (.66, .24, .23), "hero_frost": (.57, .20, .22), "hero_night": (.55, .23, .25), "hero_toxic": (.51, .27, .22), "hero_gold": (.50, .22, .20), "hero_neon": (.52, .22, .22), "grom_bear": (.42, .23, .24), "yuki_kitsune": (.59, .40, .22)}

GREEN = ("shotgun_moss",)                 # green things on the green ground


def trim(a):
    ys, xs = np.nonzero(a[..., 3] > 20)
    return Image.fromarray(a[ys.min():ys.max() + 1, xs.min():xs.max() + 1])


if __name__ == "__main__":
    os.makedirs(ART, exist_ok=True)
    os.makedirs(STAGE, exist_ok=True)
    for p in sorted(glob.glob(SRC + "show_*.webp")):
        n = os.path.basename(p)[5:-5]
        if len(sys.argv) > 1 and n not in sys.argv[1:]:
            continue
        im = trim(cut_green(p) if n in GREEN else cut(p))
        im.thumbnail((800, 440) if n not in ("coins", "gems", "plans", "boost") else (300, 300), Image.LANCZOS)
        im.save(ART + n + ".webp", quality=90)
    for p in sorted(glob.glob(SRC + "splash_*.webp")):
        n = os.path.basename(p)[7:-5]
        if len(sys.argv) > 1 and n not in sys.argv[1:]:
            continue
        im = Image.open(p).convert("RGB")
        im.resize((600, round(600 * im.height / im.width)), Image.LANCZOS).save(ART + n + ".webp", quality=88)
        if n not in FACES:                        # the portraits of the heroes themselves come from make_hero.py
            continue
        x, y, r = (v * im.width for v in FACES[n])
        im.crop((round(x - r), round(y * 1.0 - r * .75), round(x + r), round(y + r * 1.25))).resize((192, 192), Image.LANCZOS).save(os.path.join(ROOT, "assets/ui/avatars/%s.png" % n))
    if len(sys.argv) > 1:
        sys.exit()
    # the plane, the signs of the road and the barrel, repainted in the night light of the backgrounds, on one sheet
    from make_hero import key, figures as spread
    for n, f in zip(("plane", "arrow", "flare", "post", "barrel"), spread(key(SRC + "night_stage.webp"), 5, row=False)):
        im = Image.fromarray(f)
        im.thumbnail((1500, 620) if n == "plane" else (420, 420) if n != "barrel" else (200, 260), Image.LANCZOS)
        im.save((STAGE if n != "barrel" else os.path.join(ROOT, "assets/sprites/props/")) + n + ".png")
    for p in sorted(glob.glob(SRC + "stage_*.webp")):
        if p.endswith("plane.webp"):
            continue
        im = trim(cut(p))
        im.thumbnail((1500, 620), Image.LANCZOS)
        im.save(STAGE + os.path.basename(p)[6:-5] + ".png")
