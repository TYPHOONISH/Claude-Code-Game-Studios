"""Turns the flat mutant pictures into skinned 2D rigs (mesh + bones + weights).

For each character below: polygons split the picture into parts (listed back to front), the area a
part hides on the parts behind it is painted in, everything is packed into one atlas, and a grid
mesh is laid over every part. Each vertex carries two bones and one weight, so limbs bend softly at
the joints instead of rotating like paper cut-outs.

Output: assets/sprites/rigs/<name>.json + <name>_<state>.png   (read by src/soft_rig.gd)
Run:    python3 tools/make_rigs.py      Needs numpy, Pillow, opencv-python-headless, scipy.
"""
import json
import os
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

SRC, OUT = "assets/sprites/mutants/", "assets/sprites/rigs/"
CELL = 16          # mesh cell, px
UNDER = 42         # how far a part is painted in beneath the parts in front of it, px
JOINT = 62         # ... but only this close to a joint, so no ribbons trail behind a moving limb

# part: (name, polygon, bone chain [(bone, x, y), ...], parent bone, chain tip)
# soft: (bone, parent, part, pivot, centre, radius) - a falloff bone for hair, jaws and cloth
RIGS = {
    "walker": {
        "files": ["walker"], "feet": 215, "root": (235, 385), "chest": (240, 290),
        "parts": [
            ("arm_b", [(72,298),(118,284),(150,296),(163,320),(152,345),(140,378),(125,385),(125,415),(60,445),(18,400),(22,358),(60,350)],
             [("arm_b1",150,302),("arm_b2",100,328),("arm_b3",82,366)], "chest", (62,430)),
            ("leg_b", [(243,365),(330,365),(362,450),(396,530),(396,560),(283,560),(283,510),(243,468)],
             [("leg_b1",278,392),("leg_b2",292,445),("leg_b3",325,492)], "root", (308,545)),
            ("leg_f", [(150,345),(262,345),(262,400),(205,425),(195,480),(188,560),(48,560),(52,520),(85,470),(100,440),(145,385)],
             [("leg_f1",208,372),("leg_f2",165,430),("leg_f3",138,486)], "root", (88,545)),
            ("torso", [(165,235),(345,150),(335,112),(425,112),(425,200),(350,235),(340,350),(327,402),(270,409),(255,382),(245,364),(205,353),(190,377),(152,352),(150,320),(135,300),(145,255)],
             [("root",235,385),("chest",240,300)], "", (240,220)),
            ("arm_f", [(280,268),(290,245),(320,226),(350,238),(372,226),(390,265),(415,273),(430,330),(446,360),(456,440),(370,446),(333,412),(338,365),(375,345),(365,325),(340,332),(320,305),(295,292)],
             [("arm_f1",308,256),("arm_f2",368,292),("arm_f3",396,352)], "chest", (396,425)),
            ("head", [(0,60),(140,0),(330,0),(322,108),(300,155),(272,170),(262,187),(240,199),(215,200),(205,215),(195,236),(180,247),(150,260),(112,258),(85,205),(30,212),(0,165)],
             [("head",228,208)], "chest", (150,60)),
        ],
        "soft": [("jaw","head","head",(195,190),(150,248),46), ("hair1","head","head",(110,80),(25,95),75),
                 ("hair2","head","head",(210,70),(245,10),62), ("hair3","head","head",(250,100),(318,95),58),
                 ("cloth1","root","torso",(275,350),(272,408),46), ("spine1","chest","torso",(320,175),(400,160),62)],
    },
    "builder": {
        "files": ["builder"], "feet": 230, "root": (235,390), "chest": (235,300),
        "parts": [
            ("arm_b", [(165,255),(165,312),(150,322),(125,340),(120,440),(0,440),(0,330),(60,280),(110,255)],
             [("arm_b1",155,285),("arm_b2",100,300),("arm_b3",70,345)], "chest", (60,410)),
            ("leg_b", [(245,375),(350,375),(370,440),(420,560),(270,560),(262,470),(240,410)],
             [("leg_b1",290,400),("leg_b2",305,450),("leg_b3",320,490)], "root", (360,540)),
            ("leg_f", [(120,375),(245,375),(240,410),(195,480),(190,560),(45,560),(55,490),(95,460),(100,420)],
             [("leg_f1",195,400),("leg_f2",165,440),("leg_f3",145,490)], "root", (90,540)),
            ("torso", [(145,255),(190,262),(235,215),(340,215),(320,250),(310,300),(350,365),(350,385),(270,395),(240,412),(125,400),(135,330),(155,310)],
             [("root",235,390),("chest",235,300)], "", (235,235)),
            ("arm_f", [(300,235),(345,235),(380,270),(420,290),(455,325),(485,380),(485,435),(410,435),(365,405),(365,370),(385,350),(345,327),(318,314),(302,297)],
             [("arm_f1",325,265),("arm_f2",375,300),("arm_f3",425,345)], "chest", (440,410)),
            ("head", [(40,0),(360,0),(360,185),(320,215),(275,215),(250,240),(200,270),(105,275),(100,225),(80,175),(50,150)],
             [("head",265,215)], "chest", (220,60)),
        ],
        "soft": [("jaw","head","head",(235,205),(150,245),50)],
    },
    "runner": {
        "files": ["runner"], "feet": 185, "root": (200,350), "chest": (195,270),
        "parts": [
            ("arm_b", [(150,232),(140,290),(125,320),(120,440),(40,440),(45,350),(85,300),(95,250),(125,228)],
             [("arm_b1",135,255),("arm_b2",110,300),("arm_b3",90,350)], "chest", (75,410)),
            ("leg_b", [(200,335),(258,335),(285,420),(290,480),(335,560),(240,560),(245,480),(230,420),(195,350)],
             [("leg_b1",228,350),("leg_b2",250,410),("leg_b3",275,480)], "root", (305,540)),
            ("leg_f", [(150,335),(205,335),(195,355),(165,420),(152,480),(152,560),(35,560),(60,510),(92,470),(92,420)],
             [("leg_f1",180,350),("leg_f2",145,410),("leg_f3",118,480)], "root", (75,540)),
            ("torso", [(118,230),(118,195),(175,180),(185,160),(225,160),(232,195),(250,235),(236,290),(258,325),(258,352),(205,356),(148,350),(148,330),(160,300),(140,290),(140,250)],
             [("root",200,350),("chest",195,270)], "", (190,215)),
            ("arm_f", [(224,200),(250,196),(285,232),(302,260),(305,300),(350,370),(350,435),(290,435),(268,370),(275,335),(255,300),(243,265),(225,240)],
             [("arm_f1",240,225),("arm_f2",280,295),("arm_f3",300,345)], "chest", (315,410)),
            ("head", [(0,0),(300,0),(300,180),(215,165),(195,175),(172,195),(100,212),(80,180),(20,160),(0,110)],
             [("head",180,190)], "chest", (150,60)),
        ],
        "soft": [("jaw","head","head",(160,175),(112,188),32), ("hair1","head","head",(90,80),(30,110),60),
                 ("hair2","head","head",(170,45),(205,15),55), ("hair3","head","head",(215,95),(255,120),50)],
    },
    "butcher": {
        "files": ["butcher"], "feet": 295, "root": (295,420), "chest": (300,220),
        "parts": [
            ("arm_b", [(225,95),(215,140),(185,165),(165,200),(150,250),(132,270),(132,360),(100,395),(0,395),(0,280),(60,200),(110,155),(170,105)],
             [("arm_b1",195,140),("arm_b2",110,205),("arm_b3",70,275)], "chest", (60,360)),
            ("leg_b", [(350,410),(465,395),(470,460),(500,560),(370,560),(370,470)],
             [("leg_b1",420,425),("leg_b2",425,460),("leg_b3",425,492)], "root", (460,540)),
            ("leg_f", [(115,405),(240,430),(235,480),(215,500),(212,560),(85,560),(85,500),(125,470)],
             [("leg_f1",180,430),("leg_f2",165,465),("leg_f3",160,492)], "root", (120,540)),
            ("torso", [(215,90),(350,35),(425,55),(432,130),(425,230),(462,290),(465,415),(355,450),(350,470),(300,455),(240,440),(118,415),(130,280),(162,250),(180,180),(212,140)],
             [("root",295,420),("chest",300,220)], "", (300,120)),
            ("arm_f", [(395,60),(440,65),(500,110),(550,130),(565,200),(605,250),(624,340),(600,425),(480,425),(460,360),(462,300),(470,270),(440,245),(425,180),(400,130)],
             [("arm_f1",440,120),("arm_f2",500,215),("arm_f3",530,295)], "chest", (550,390)),
            ("head", [(210,0),(350,0),(362,60),(330,110),(300,145),(250,155),(216,130)],
             [("head",310,115)], "chest", (280,40)),
        ],
        "soft": [("jaw","head","head",(300,105),(250,128),35), ("hair1","root","torso",(300,300),(200,320),130)],
    },
    "digger": {
        "files": ["digger"], "feet": 215, "root": (215,340), "chest": (215,270),
        "parts": [
            ("arm_b", [(155,232),(165,270),(137,300),(127,320),(127,400),(90,430),(0,430),(0,340),(50,300),(65,270),(120,236)],
             [("arm_b1",140,265),("arm_b2",95,305),("arm_b3",60,340)], "chest", (60,410)),
            ("leg_b", [(225,330),(320,330),(355,460),(392,500),(392,560),(265,560),(275,490),(240,480),(238,420),(212,380)],
             [("leg_b1",265,360),("leg_b2",285,420),("leg_b3",310,485)], "root", (350,540)),
            ("leg_f", [(135,330),(225,330),(215,380),(185,495),(175,560),(40,560),(45,500),(75,475),(105,400)],
             [("leg_f1",180,360),("leg_f2",145,420),("leg_f3",120,485)], "root", (75,540)),
            ("torso", [(155,215),(210,190),(290,195),(300,230),(272,255),(292,310),(288,335),(300,345),(300,412),(242,412),(240,352),(210,364),(160,347),(162,318),(130,320),(150,270)],
             [("root",215,340),("chest",215,270)], "", (215,215)),
            ("arm_f", [(264,200),(300,200),(335,222),(378,245),(362,275),(400,300),(450,370),(450,435),(350,435),(315,395),(322,340),(338,315),(320,325),(300,300),(275,262)],
             [("arm_f1",290,225),("arm_f2",345,285),("arm_f3",385,340)], "chest", (400,410)),
            ("head", [(40,0),(290,0),(345,90),(340,158),(300,175),(285,197),(225,190),(205,205),(180,238),(110,238),(55,190),(40,120)],
             [("head",225,195)], "chest", (180,50)),
        ],
        "soft": [("jaw","head","head",(205,190),(150,215),38), ("hair1","head","head",(95,135),(72,180),45),
                 ("hair2","head","head",(262,105),(318,125),45), ("cloth1","root","torso",(268,335),(270,390),36)],
    },
    "spitter": {
        "files": ["spitter"], "feet": 225, "root": (225,350), "chest": (230,270),
        "parts": [
            ("arm_b", [(165,248),(160,300),(125,330),(100,425),(60,450),(0,450),(0,370),(45,310),(75,285),(110,250)],
             [("arm_b1",140,275),("arm_b2",95,305),("arm_b3",60,340)], "chest", (45,430)),
            ("leg_b", [(225,345),(312,345),(345,440),(345,500),(385,560),(275,560),(270,470),(245,440),(215,390)],
             [("leg_b1",270,370),("leg_b2",295,430),("leg_b3",305,485)], "root", (345,540)),
            ("leg_f", [(145,345),(225,345),(215,390),(192,450),(185,560),(65,560),(80,510),(103,470),(100,420)],
             [("leg_f1",190,370),("leg_f2",150,430),("leg_f3",145,485)], "root", (100,540)),
            ("torso", [(115,248),(175,262),(210,262),(240,180),(282,170),(282,80),(360,45),(405,110),(405,275),(360,280),(300,250),(290,310),(308,350),(230,354),(225,390),(203,385),(200,357),(158,347),(165,300),(155,285)],
             [("root",225,350),("chest",230,270)], "", (240,200)),
            ("arm_f", [(255,190),(290,183),(322,212),(345,236),(375,258),(398,290),(425,320),(470,400),(470,455),(375,455),(362,395),(375,350),(343,337),(322,300),(285,265)],
             [("arm_f1",280,225),("arm_f2",345,290),("arm_f3",385,330)], "chest", (420,430)),
            ("head", [(40,0),(250,0),(292,60),(284,120),(280,175),(240,180),(215,255),(160,270),(125,252),(95,250),(85,280),(55,280),(40,170)],
             [("head",215,200)], "chest", (170,50)),
        ],
        "soft": [("jaw","head","head",(160,165),(95,205),42), ("hair1","head","head",(170,195),(165,238),45),
                 ("hair2","head","head",(200,30),(150,10),45)],
    },
    "boss": {
        "files": ["boss"], "feet": 245, "root": (240,340), "chest": (240,230),
        "parts": [
            ("arm_b", [(150,150),(150,230),(140,280),(125,300),(125,420),(95,490),(0,490),(0,300),(30,250),(62,220),(100,155)],
             [("arm_b1",115,215),("arm_b2",70,285),("arm_b3",60,350)], "chest", (70,460)),
            ("leg_b", [(240,360),(355,360),(368,430),(360,500),(428,560),(300,560),(300,490),(278,430)],
             [("leg_b1",300,385),("leg_b2",325,430),("leg_b3",330,500)], "root", (370,540)),
            ("leg_f", [(145,355),(240,360),(207,430),(200,500),(197,560),(62,560),(85,520),(130,480),(122,420)],
             [("leg_f1",195,385),("leg_f2",165,430),("leg_f3",160,500)], "root", (110,540)),
            ("torso", [(120,150),(220,110),(265,90),(330,95),(332,200),(342,300),(308,312),(320,345),(355,385),(345,398),(275,428),(235,398),(215,418),(145,388),(168,350),(165,310),(150,260),(145,200)],
             [("root",240,340),("chest",240,230)], "", (240,150)),
            ("arm_f", [(325,105),(370,95),(472,120),(478,200),(508,290),(529,390),(490,495),(385,495),(368,420),(385,350),(380,320),(365,262),(330,215)],
             [("arm_f1",400,200),("arm_f2",430,290),("arm_f3",450,350)], "chest", (440,460)),
            ("head", [(105,0),(320,0),(318,95),(262,105),(232,160),(190,200),(140,187),(130,140),(108,95)],
             [("head",235,145)], "chest", (190,60)),
        ],
        "soft": [("jaw","head","head",(215,130),(165,168),42), ("cloth1","chest","torso",(300,180),(320,270),60)],
    },
    # hero parts: (name, -, chain, parent, picture, tip); the front arm stays a node: it holds the gun
    "hero": {
        "files": ["hero", "hero_neon", "hero_toxic", "hero_gold"], "layers": True, "feet": 205,
        "parts": [
            ("leg_b", None, [("leg_b1",250,330),("leg_b2",250,376),("leg_b3",246,415)], "root", "far_leg", (272,440)),
            ("leg_f", None, [("leg_f1",172,330),("leg_f2",168,376),("leg_f3",160,415)], "root", "near_leg", (190,440)),
            ("torso", None, [("root",205,328),("chest",205,280)], "", "torso", (208,215)),
            ("head", None, [("head",212,214)], "chest", "head", (205,60)),
            ("arm_b", None, [("arm_b1",155,248),("arm_b2",140,290)], "chest", "rear_arm", (142,335)),
        ],
        "soft": [("hair1","head","head",(130,110),(80,100),62), ("hair2","head","head",(120,170),(90,185),55),
                 ("hair3","head","head",(250,60),(265,15),52), ("hair4","head","head",(300,90),(340,90),55),
                 ("hair5","head","head",(150,50),(125,30),50)],
    },
}


def load(name, rig):
    im = np.asarray(Image.open(SRC + name + ".png").convert("RGBA")).copy()
    rgb, a = im[..., :3].astype(int), im[..., 3]
    if rig.get("fill_dark"):                                # the cut-out lost its black: paint it back
        solid = a > 60
        r = 24
        pad = np.pad(solid, r)
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1,) * 2)
        closed = cv2.morphologyEx(pad.astype(np.uint8), cv2.MORPH_CLOSE, k)[r:-r, r:-r] > 0
        closed |= ndimage.binary_dilation(solid, iterations=4)
        ca = ndimage.gaussian_filter(closed.astype(float), 1.0)
        fa = a / 255.0
        dark = np.array([20, 10, 18])
        out = rgb * fa[..., None] + dark * (1 - fa[..., None])
        im[..., :3] = out.clip(0, 255)
        im[..., 3] = (np.maximum(fa, ca) * 255).clip(0, 255)
    if rig.get("halo"):                                     # hard white halo -> soft pink glow
        light = (rgb.min(2) > 196) | (a < 40)
        glow = (rgb[..., 0] > 200) & (rgb[..., 2] > 200) & (rgb[..., 1] > 130)
        zone = np.zeros(a.shape, bool); zone[:172, :150] = True
        cand = light | (glow & zone)
        lab, _ = ndimage.label(cand)
        edge = set(np.unique(lab[(a < 40) & cand])) - {0}
        out = np.isin(lab, list(edge))
        tri = np.zeros(a.shape, bool); tri[125:245, 95:212] = True; tri[95:135, 318:338] = True
        sizes = ndimage.sum(cand, lab, range(lab.max() + 1))
        out |= tri & np.isin(lab, [i for i, s in enumerate(sizes) if i and s > 120]) & (rgb.min(2) > 225)
        a[ndimage.binary_dilation(out, iterations=1)] = 0
        yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
        d = np.sqrt(((xx - 76) / 74.0) ** 2 + ((yy - 88) / 86.0) ** 2)
        ga = (np.clip(1 - d, 0, 1) ** 0.8) * 0.75 * 255
        rig["glow"] = (a < 128) & (ga > 0)
        fa = a / 255.0
        g = np.array([255, 150, 240])
        tot = fa + ga / 255 * (1 - fa)
        with np.errstate(invalid="ignore", divide="ignore"):
            col = (rgb * fa[..., None] + g * (ga / 255 * (1 - fa))[..., None]) / tot[..., None]
        im[..., :3] = np.nan_to_num(col).clip(0, 255)
        im[..., 3] = (tot * 255).clip(0, 255)
    return im


def align(img, ref):
    """Warps a damage-state picture onto the first one so all states share a rig."""
    h, w = ref.shape[:2]
    g = lambda i: (cv2.cvtColor(i[..., :3], cv2.COLOR_RGB2GRAY) * (i[..., 3] / 255.0)).astype(np.float32)
    canvas = np.zeros((h, w, 4), np.uint8)
    hh, ww = min(h, img.shape[0]), min(w, img.shape[1])
    canvas[:hh, :ww] = img[:hh, :ww]
    m = np.eye(2, 3, dtype=np.float32)
    m[0, 2] = -(w - img.shape[1]) / 2
    try:
        _, m = cv2.findTransformECC(g(ref), g(canvas), m, cv2.MOTION_AFFINE,
                                    (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 300, 1e-6), None, 9)
    except cv2.error as e:
        print("  align failed:", e)
    return cv2.warpAffine(img, m, (w, h), flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)


def split(im, rig):
    """One RGBA layer per part, with the hidden area behind nearer parts painted in."""
    h, w = im.shape[:2]
    solid = im[..., 3] > 8
    lab = np.zeros((h, w), int)
    polys = []
    for i, p in enumerate(rig["parts"]):
        m = np.zeros((h, w), np.uint8)
        cv2.fillPoly(m, [np.array(p[1])], 1)
        polys.append(m > 0)
        lab[m > 0] = i + 1
    inside = lab > 0
    if "drop_below" in rig:
        solid &= ~((np.arange(h)[:, None] > rig["drop_below"]) & ~inside)
    lab[~solid] = 0
    idx = ndimage.distance_transform_edt(lab == 0, return_distances=False, return_indices=True)
    lab = np.where(solid, lab[idx[0], idx[1]], 0)
    for i in range(1, len(rig["parts"]) + 1):               # crumbs left by the polygon edges join a neighbour
        isl, n = ndimage.label(lab == i)
        if n > 1:
            sz = ndimage.sum(lab == i, isl, range(n + 1))
            lab[np.isin(isl, [k for k in range(1, n + 1) if sz[k] < 0.12 * sz.max()])] = -1
    idx = ndimage.distance_transform_edt(lab <= 0, return_distances=False, return_indices=True)
    lab = np.where(solid, lab[idx[0], idx[1]], 0)
    if "glow" in rig:                                       # the ring light belongs to the arm that holds it
        lab[rig["glow"] & solid] = 1
    layers = []
    for i in range(len(rig["parts"])):
        own = lab == i + 1
        front = lab > i + 1
        near = ndimage.distance_transform_edt(~own) < UNDER
        yy, xx = np.mgrid[0:h, 0:w]
        joints = np.zeros((h, w), bool)
        for j, q in enumerate(rig["parts"]):
            if j == i or (rig["parts"][i][0] == "torso" and j != i):
                joints |= np.hypot(xx - q[2][0][1], yy - q[2][0][2]) < rig.get("joint", JOINT)
        ext = front & near & joints
        if rig["parts"][i][0] in rig.get("hidden", ()):       # drawn whole although a nearer part covers it
            ext |= front & polys[i]
        rgb = im[..., :3].copy()
        if ext.any():
            # sample past the outline: grow the hole into the ink so the paint-in is skin, not black
            rgb = cv2.inpaint(rgb, ((ext | (~own & near)) * 255).astype(np.uint8), 5, cv2.INPAINT_TELEA)
            if rig.get("ink") and rig["parts"][i][0] == "torso":
                rgb[ext] = rig["ink"]                        # inside a cloak it is simply dark
            if rig["parts"][i][0] in rig.get("paint", {}):
                rgb[ext] = rig["paint"][rig["parts"][i][0]]
            rgb[own] = im[..., :3][own]
        al = np.where(own, im[..., 3], np.where(ext, 255, 0)).astype(np.uint8)
        if ext.any():                                       # drop painted-in scraps that touch nothing
            isl, n = ndimage.label(al > 8)
            sz = ndimage.sum(al > 8, isl, range(n + 1))
            al[np.isin(isl, [k for k in range(1, n + 1) if sz[k] < 0.1 * sz.max()])] = 0
        layers.append(np.dstack([rgb, al]))
    if "clone" in rig:                                      # a far leg the picture never showed: the near one, in shade
        src, dx, dy, shade = rig["clone"]
        dst = [p[0] for p in rig["parts"]].index("leg_b")
        l = layers[[p[0] for p in rig["parts"]].index(src)]
        l = cv2.warpAffine(l, np.float32([[1, 0, dx], [0, 1, dy]]), (w, h))
        l[..., :3] = (l[..., :3] * shade).astype(np.uint8)
        layers[dst] = l
    return layers


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def weights(v, part, soft, ids):
    """(bone a, bone b, weight of b) for one vertex."""
    _, _, chain, parent = part[:4]
    tip = part[-1]
    p = np.array(v, float)
    pts = [np.array(c[1:], float) for c in chain] + [np.array(tip, float)]
    a = b = parent or chain[0][0]
    t = 0.0
    for i, c in enumerate(chain):
        if i == 0 and not parent:
            a = b = c[0]
            continue
        d1 = pts[i + 1] - pts[i]
        d1 = d1 / np.linalg.norm(d1)
        if i:
            d0 = pts[i] - pts[i - 1]
            d1 = d1 + d0 / np.linalg.norm(d0)
            d1 /= max(np.linalg.norm(d1), 1e-6)
        seg = np.linalg.norm(pts[i + 1] - pts[i])
        r = min(26.0, 0.42 * seg)
        k = float(smooth((np.dot(p - pts[i], d1) + r) / (2 * r)))
        if k <= 0.0:
            break
        a, b, t = (chain[i - 1][0] if i else parent), c[0], k
    best = 0.0
    for s in soft:
        if s[2] != part[0]:
            continue
        k = float(smooth(1.0 - np.linalg.norm(p - np.array(s[4])) / s[5]))
        if k > best and k > 0.02:
            best, a, b, t = k, s[1], s[0], k
    return ids[a], ids[b], round(t, 3)


# part: (outline to keep, area to repaint, pixel that gives the colour)
HERO_FIX = {
    "torso": ([(0,0),(152,0),(163,55),(160,120),(28,120),(24,60),(20,48),(0,44)], "flat", (100, 80)),
    "near_leg": ([(16,0),(98,0),(97,55),(92,72),(92,116),(0,116),(4,80),(8,52),(15,30)], (0, 0, 48, 25), (75, 30)),
    "far_leg": ([(6,0),(58,0),(63,30),(61,62),(80,75),(90,100),(90,116),(0,116),(2,60)], (38, 0, 64, 27), (22, 40)),
    "rear_arm": ([(20,14),(50,-4),(76,14),(74,45),(65,60),(63,75),(67,95),(58,113),(30,113),(6,100),(6,75),(9,60),(5,45),(14,28)], None, None),
}


def hero_layers(folder, rig):
    """The hero is already cut into parts: put them on one canvas, back to front."""
    meta = json.load(open("assets/sprites/hero/parts.json"))
    sc, out = meta["scale"], []
    for p in rig["parts"]:
        im = np.asarray(Image.open("assets/sprites/%s/%s.png" % (folder, p[4])).convert("RGBA")).copy()
        fix = HERO_FIX.get(p[4])
        if fix:
            keep, patch, sample = fix
            m = np.zeros(im.shape[:2], np.uint8)
            cv2.fillPoly(m, [np.array(keep)], 1)
            if patch == "flat":                              # the blank areas under the arms become jacket
                f = np.abs(im[..., :3].astype(int) - im[90, 40, :3]).sum(2) < 14
                im[ndimage.binary_dilation(f, iterations=2), :3] = im[sample[1], sample[0], :3]
            elif patch:                                      # a second fist is painted on both legs
                x0, y0, x1, y1 = patch
                im[y0:y1, x0:x1, :3] = im[sample[1], sample[0], :3]
            edge = ndimage.distance_transform_edt(np.pad(m, 1, mode="edge"))[1:-1, 1:-1] < 3.2
            im[edge & (m > 0), :3] = (12, 8, 14)
            soft = ndimage.gaussian_filter(m.astype(float), 0.7)
            im[..., 3] = (im[..., 3] * np.where(m > 0, 1.0, soft)).astype(np.uint8)
        c = np.zeros((460, 470, 4), np.uint8)
        x, y = round(meta["parts"][p[4]]["x"] * sc), round(meta["parts"][p[4]]["y"] * sc)
        if p[4] == "torso":                                  # hips, so no gap opens above a raised leg
            leg = np.asarray(Image.open("assets/sprites/%s/near_leg.png" % folder).convert("RGBA"))
            cv2.ellipse(c, (208, 322), (60, 27), 0, 0, 360, tuple(int(v) for v in leg[30, 75, :3]) + (255,), -1)
        box = c[y:y + im.shape[0], x:x + im.shape[1]]
        al = im[..., 3:] / 255.0
        box[..., :3] = im[..., :3] * al + box[..., :3] * (1 - al)
        box[..., 3] = np.maximum(box[..., 3], im[..., 3])
        out.append(c)
    return out


def build(name, rig):
    if "layers" in rig:
        states = [hero_layers(f, rig) for f in rig["files"]]
    else:
        imgs = [load(f, rig) for f in rig["files"]]
        imgs = [imgs[0]] + [align(i, imgs[0]) for i in imgs[1:]]
        states = [split(i, rig) for i in imgs]
    h, w = states[0][0].shape[:2]
    bones, ids = [], {}

    def add(n, parent, x, y):
        ids[n] = len(bones)
        bones.append({"name": n, "parent": ids.get(parent, -1), "x": x, "y": y})

    torso = [p for p in rig["parts"] if p[0] == "torso"][0]
    for i, c in enumerate(torso[2]):
        add(c[0], torso[2][i - 1][0] if i else "", c[1], c[2])
    for p in rig["parts"]:
        if p[0] == "torso":
            continue
        par = p[3]
        for c in p[2]:
            add(c[0], par, c[1], c[2])
            par = c[0]
    for s in rig["soft"]:
        add(s[0], s[1], *s[3])

    # pack
    boxes = []
    for i in range(len(rig["parts"])):
        al = np.max([st[i][..., 3] for st in states], axis=0) > 8
        ys, xs = np.where(al)
        boxes.append((max(0, xs.min() - 3), max(0, ys.min() - 3), min(w, xs.max() + 4), min(h, ys.max() + 4)))
    aw = 1024
    order = sorted(range(len(boxes)), key=lambda i: -(boxes[i][3] - boxes[i][1]))
    x = y = row = 0
    at = {}
    for i in order:
        bw, bh = boxes[i][2] - boxes[i][0] + 4, boxes[i][3] - boxes[i][1] + 4
        if x + bw > aw:
            x, y, row = 0, y + row, 0
        at[i] = (x + 2, y + 2)
        x += bw
        row = max(row, bh)
    ah = y + row
    os.makedirs(OUT, exist_ok=True)
    for si, st in enumerate(states):
        atlas = np.zeros((ah, aw, 4), np.uint8)
        for i, (x0, y0, x1, y1) in enumerate(boxes):
            ax, ay = at[i]
            atlas[ay:ay + y1 - y0, ax:ax + x1 - x0] = st[i][y0:y1, x0:x1]
        Image.fromarray(atlas).save(OUT + "%s_%d.png" % (name, si), optimize=True)

    verts, uvs, wts, tris, spans = [], [], [], [], {}
    for i, part in enumerate(rig["parts"]):
        x0, y0, x1, y1 = boxes[i]
        al = np.max([st[i][..., 3] for st in states], axis=0) > 8
        nx, ny = max(1, round((x1 - x0) / CELL)), max(1, round((y1 - y0) / CELL))
        gx, gy = np.linspace(x0, x1, nx + 1), np.linspace(y0, y1, ny + 1)
        seen = {}
        first = len(tris)

        def vid(cx, cy):
            if (cx, cy) not in seen:
                px, py = float(gx[cx]), float(gy[cy])
                seen[(cx, cy)] = len(verts)
                verts.append([round(px, 1), round(py, 1)])
                uvs.append([round((px - x0 + at[i][0]) / aw, 5), round((py - y0 + at[i][1]) / ah, 5)])
                wts.append(list(weights((px, py), part, rig["soft"], ids)))
            return seen[(cx, cy)]

        for cy in range(ny):
            for cx in range(nx):
                if al[int(gy[cy]):int(np.ceil(gy[cy + 1])), int(gx[cx]):int(np.ceil(gx[cx + 1]))].any():
                    q = [vid(cx, cy), vid(cx + 1, cy), vid(cx + 1, cy + 1), vid(cx, cy + 1)]
                    tris += [q[0], q[1], q[2], q[0], q[2], q[3]]
        spans[part[0]] = [first, len(tris)]
    feet_y = max(int(np.where(l[..., 3].any(1))[0].max()) for l in states[0])
    json.dump({"w": w, "h": feet_y + 1, "feet": rig["feet"], "states": len(states), "bones": bones,
               "verts": verts, "uvs": uvs, "weights": wts, "tris": tris, "spans": spans},
              open(OUT + name + ".json", "w"), separators=(",", ":"))
    print("%-9s %2d bones %4d verts %4d tris atlas %dx%d" % (name, len(bones), len(verts), len(tris) // 3, aw, ah))


if __name__ == "__main__":
    from multiprocessing import Pool
    with Pool(4) as pool:
        pool.starmap(build, RIGS.items())
