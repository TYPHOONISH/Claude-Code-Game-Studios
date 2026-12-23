#!/usr/bin/env python3
"""Small pictures cut from the big ones: the barrel that blows up, the frost grenade, the icons of the new weapons and
the talking portrait of the Third. usage: python3 tools/import_props.py"""
import json, os
from PIL import Image
from make_hero import ROOT, SRC
from make_enemies import cut, figures
from import_art import lossy, size, trim

os.chdir(ROOT)
PROPS, GUNS = "assets/sprites/props/", "assets/sprites/weapons/"


def fit(im, box):
    im = im.copy()
    im.thumbnail(box, Image.LANCZOS)
    return im


if __name__ == "__main__":
    row = figures(cut(SRC + "w3_lab_props.webp"), 5, 1)
    fit(trim(Image.fromarray(row[3][0])), (200, 260)).save(PROPS + "barrel.png")
    cryo = Image.open("assets/ui/art/cryo.webp").convert("RGBA")
    fit(cryo, (76, 84)).save(PROPS + "cryo.png")
    fit(cryo, (150, 200)).save(GUNS + "cryo.png")
    for n in ("flamer", "tesla", "shotgun_moss"):         # icons lie muzzle down, as the first weapons did
        im = Image.open("assets/ui/art/%s.webp" % n).convert("RGBA")
        im.resize((320, round(320 * im.height / im.width)), Image.LANCZOS).rotate(-90, expand=True).save(GUNS + n + ".png")
    r = json.load(open("assets/data/cast_enemies.json"))["third"]["act"][0]["rect"]
    im = Image.open("assets/sprites/cast/enemies/third_act.png").crop((r[0], r[1], r[0] + r[2], r[1] + r[3]))
    im = trim(im.crop((0, 0, im.width, int(im.height * .72))))
    lossy(size(im, 460 * im.width / im.height, 460), "assets/ui/story/third.webp")
