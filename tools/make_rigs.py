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
    "resheto": {
        "files": ["resheto"], "joint": 12, "paint": {"torso": (92, 36, 70)}, "clone": ("leg_f", 72, -7, 0.62), "feet": 290, "root": (340,365), "chest": (325,270),
        "parts": [
            ("arm_b", [(222,285),(264,280),(262,350),(200,359),(190,390),(197,468),(150,472),(146,495),(110,508),(66,485),(88,420),(108,370),(158,318),(212,311)],
             [("arm_b1",252,300),("arm_b2",222,332),("arm_b3",150,375)], "chest", (108,485)),
            ("leg_b", [(345,350),(375,333),(420,373),(478,425),(460,465),(440,500),(455,503),(482,530),(482,560),(338,560),(343,505),(390,490),(400,440),(350,385)],
             [("leg_b1",375,351),("leg_b2",300,395),("leg_b3",304,481)], "root", (217,538)),
            ("leg_f", [(290,322),(320,345),(325,388),(266,402),(270,440),(264,475),(278,558),(116,558),(118,525),(165,493),(203,480),(208,430),(200,400),(230,363),(280,333)],
             [("leg_f1",303,358),("leg_f2",228,402),("leg_f3",232,488)], "root", (145,545)),
            ("torso", [(285,180),(320,210),(345,196),(372,250),(374,300),(388,345),(370,364),(345,388),(320,390),(298,370),(286,332),(306,322),(268,290),(258,262)],
             [("root",340,365),("chest",325,285)], "", (330,210)),
            ("arm_f", [(328,218),(350,194),(378,203),(387,240),(435,270),(462,288),(462,332),(420,375),(420,410),(447,440),(457,492),(430,502),(407,497),(395,514),(368,510),(364,466),(352,460),(345,492),(325,502),(303,482),(310,440),(345,413),(350,390),(385,350),(395,312),(370,287),(335,258)],
             [("arm_f1",354,230),("arm_f2",440,304),("arm_f3",392,384)], "chest", (385,490)),
            ("head", [(78,110),(180,15),(300,0),(398,42),(388,112),(332,172),(306,196),(288,215),(281,272),(240,297),(193,294),(148,250),(78,165)],
             [("head",288,215)], "chest", (230,60)),
        ],
        "soft": [("jaw","head","head",(278,235),(222,282),50), ("hair1","head","head",(230,110),(100,140),70),
                 ("hair2","head","head",(280,90),(380,60),70)],
    },
    "krasnukh": {
        "files": ["krasnukh"], "feet": 235, "root": (270,360), "chest": (270,250), "drop_below": 515, "clone": ("leg_f", 122, -7, 0.62),
        "parts": [
            ("leg_b", [(0,0),(1,0),(1,1)],
             [("leg_b1",340,338),("leg_b2",294,373),("leg_b3",297,461)], "root", (227,533)),
            ("arm_b", [(80,245),(120,226),(132,265),(168,290),(142,312),(140,347),(105,377),(122,400),(132,440),(100,477),(86,472),(87,510),(40,508),(2,482),(6,440),(28,380),(12,340),(43,283),(80,278)],
             [("arm_b1",122,272),("arm_b2",78,335),("arm_b3",62,405)], "chest", (55,495)),
            ("leg_f", [(140,342),(158,316),(235,316),(250,350),(237,372),(217,400),(210,450),(232,488),(237,542),(200,553),(63,553),(73,525),(98,500),(118,470),(148,450),(148,410),(126,390)],
             [("leg_f1",218,345),("leg_f2",172,380),("leg_f3",175,468)], "root", (105,540)),
            ("torso", [(200,110),(305,75),(355,28),(365,88),(436,98),(432,160),(405,235),(330,245),(300,290),(355,320),(352,385),(300,415),(245,350),(225,302),(190,287),(195,200)],
             [("root",270,360),("chest",270,265)], "", (280,140)),
            ("arm_f", [(320,238),(395,224),(412,228),(413,270),(445,283),(470,316),(470,370),(456,420),(464,490),(442,542),(323,547),(316,502),(300,512),(275,490),(273,450),(300,400),(355,384),(343,345),(352,305),(328,275)],
             [("arm_f1",368,238),("arm_f2",406,330),("arm_f3",380,402)], "chest", (370,525)),
            ("head", [(35,120),(110,60),(240,0),(310,28),(312,80),(292,105),(270,147),(217,150),(212,200),(202,247),(165,287),(138,284),(108,230),(92,216),(55,185)],
             [("head",265,150)], "chest", (130,60)),
        ],
        "soft": [("jaw","head","head",(212,185),(150,268),74)],
    },
    "hooded": {
        "files": ["hooded"], "feet": 330, "root": (345,370), "chest": (375,280), "fill_dark": True, "clone": ("leg_f", 122, -18, 0.75), "hidden": ("torso",), "ink": (34, 14, 24),
        "parts": [
            ("arm_b", [(520,185),(545,222),(572,236),(612,266),(655,286),(696,345),(696,485),(660,508),(590,500),(525,455),(525,425),(556,385),(550,362),(536,328),(518,288),(508,250)],
             [("arm_b1",532,242),("arm_b2",580,300),("arm_b3",625,352)], "chest", (630,485)),
            ("leg_b", [(350,345),(466,350),(466,442),(432,477),(460,512),(460,560),(336,560),(326,485),(362,450),(380,430)],
             [("leg_b1",404,330),("leg_b2",386,392),("leg_b3",360,474)], "root", (362,532)),
            ("leg_f", [(232,328),(328,333),(328,422),(308,462),(275,472),(302,560),(178,560),(190,500),(207,460),(193,430),(228,380)],
             [("leg_f1",282,348),("leg_f2",264,410),("leg_f3",238,492)], "root", (240,550)),
            ("torso", [(290,90),(500,40),(570,110),(560,200),(520,260),(500,345),(465,410),(420,480),(380,475),(340,395),(230,350),(165,410),(195,290),(250,240)],
             [("root",345,370),("chest",375,300)], "", (400,150)),
            ("arm_f", [(160,125),(232,62),(312,98),(282,132),(252,178),(240,242),(197,246),(174,275),(174,357),(150,390),(126,388),(130,410),(180,450),(177,503),(125,542),(58,549),(8,500),(38,430),(0,408),(0,348),(48,290),(58,240),(112,206),(148,200),(166,165)],
             [("arm_f1",228,122),("arm_f2",162,228),("arm_f3",90,378)], "chest", (85,520)),
            ("head", [(236,222),(246,180),(276,118),(304,60),(440,0),(490,36),(518,95),(518,190),(482,275),(446,318),(405,312),(378,322),(352,388),(338,388),(333,312),(283,288),(256,250)],
             [("head",412,235)], "chest", (400,40)),
        ],
        "soft": [("hair1","head","head",(355,240),(350,365),110), ("hair2","head","head",(430,220),(440,315),70),
                 ("hair3","head","head",(310,200),(290,280),60), ("cloth1","root","torso",(395,350),(405,470),80),
                 ("cloth2","chest","torso",(260,270),(180,390),80)],
    },
    "nitevod": {
        "files": ["nitevod_0", "nitevod_1", "nitevod_2", "nitevod_3"], "feet": 270, "root": (285,370), "chest": (300,280), "clone": ("leg_f", 112, -20, 0.75), "drop_below": 522, "hidden": ("torso",), "ink": (34, 14, 24),
        "parts": [
            ("arm_b", [(428,238),(467,238),(492,268),(532,302),(560,345),(560,482),(530,514),(468,502),(408,452),(408,420),(438,382),(428,370),(443,340),(428,300),(418,270)],
             [("arm_b1",445,250),("arm_b2",470,306),("arm_b3",500,352)], "chest", (505,480)),
            ("leg_b", [(303,345),(392,360),(402,425),(372,470),(413,508),(410,532),(288,532),(272,485),(303,450),(298,420)],
             [("leg_b1",344,330),("leg_b2",328,385),("leg_b3",304,470)], "root", (310,528)),
            ("torso", [(235,80),(420,40),(495,60),(500,120),(490,240),(440,300),(440,430),(420,505),(290,520),(262,515),(205,430),(192,330),(207,200)],
             [("root",285,370),("chest",300,300)], "", (320,150)),
            ("leg_f", [(183,332),(277,335),(283,400),(267,457),(236,462),(268,520),(266,560),(132,560),(147,510),(168,460),(152,425),(188,390)],
             [("leg_f1",232,350),("leg_f2",216,405),("leg_f3",192,490)], "root", (198,548)),
            ("arm_f", [(92,130),(133,88),(168,68),(238,90),(217,130),(197,185),(187,247),(156,242),(152,345),(122,385),(167,450),(163,492),(112,532),(52,532),(8,482),(27,420),(3,372),(0,335),(28,260),(78,220),(92,170)],
             [("arm_f1",172,120),("arm_f2",128,228),("arm_f3",80,375)], "chest", (85,510)),
            ("head", [(187,226),(213,130),(236,70),(262,33),(370,0),(422,32),(424,62),(452,105),(447,190),(412,277),(386,308),(350,304),(322,292),(314,342),(296,386),(283,342),(238,287),(232,262)],
             [("head",345,232)], "chest", (340,40)),
        ],
        "soft": [("hair1","head","head",(300,240),(296,365),95), ("hair2","head","head",(375,225),(380,300),62),
                 ("hair3","head","head",(260,200),(242,275),52), ("cloth1","root","torso",(345,350),(342,455),70)],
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
    "selfie": {
        "files": ["selfie"], "feet": 262, "root": (315,295), "chest": (270,200), "halo": True, "joint": 40,
        "parts": [
            ("arm_b", [(0,0),(125,0),(124,60),(124,100),(115,140),(135,190),(166,222),(190,238),(203,225),(218,248),(208,274),(165,268),(145,273),(112,268),(92,200),(55,165),(0,165)],
             [("arm_b1",208,252),("arm_b2",152,238),("arm_b3",112,185)], "chest", (80,60)),
            ("leg_b", [(268,318),(302,305),(298,350),(287,380),(277,430),(264,470),(253,520),(253,560),(143,560),(147,520),(183,490),(198,440),(223,433),(248,370)],
             [("leg_b1",285,325),("leg_b2",264,388),("leg_b3",225,498)], "root", (175,540)),
            ("leg_f", [(290,330),(300,295),(350,285),(372,310),(352,352),(327,382),(332,430),(362,460),(378,500),(384,560),(277,560),(282,520),(298,490),(298,440),(283,412),(273,395)],
             [("leg_f1",326,312),("leg_f2",302,400),("leg_f3",335,498)], "root", (305,540)),
            ("torso", [(205,150),(250,150),(292,190),(308,230),(350,250),(390,305),(352,352),(338,322),(268,322),(274,285),(268,250),(240,270),(235,312),(208,312),(212,250),(200,220)],
             [("root",315,295),("chest",275,225)], "", (240,150)),
            ("arm_f", [(250,157),(268,143),(288,155),(294,175),(288,230),(277,290),(264,347),(247,397),(215,410),(198,388),(203,350),(222,325),(238,290),(249,240)],
             [("arm_f1",270,168),("arm_f2",263,246),("arm_f3",246,332)], "chest", (222,395)),
            ("head", [(124,100),(148,40),(148,0),(290,0),(352,45),(368,100),(352,150),(399,240),(399,290),(355,274),(320,236),(306,200),(290,162),(268,143),(245,152),(207,147),(207,292),(178,252),(183,200),(163,202),(148,160),(150,138)],
             [("head",238,148)], "chest", (215,30)),
        ],
        "soft": [("hair1","head","head",(320,120),(375,245),125), ("hair2","head","head",(185,140),(198,270),85),
                 ("hair3","head","head",(290,50),(345,60),55), ("jaw","head","head",(205,110),(175,125),24)],
    },
}


def load(name, rig):
    im = np.asarray(Image.open(SRC + name + ".png").convert("RGBA")).copy()
    rgb, a = im[..., :3].astype(int), im[..., 3]
    if name == "krasnukh":                                  # the red backdrop left between the limbs
        red = (rgb[..., 0] > 190) & (rgb[..., 1] < 70) & (rgb[..., 2] < 110) & (rgb[..., 0] - rgb[..., 2] > 120)
        inner = np.zeros(a.shape, np.uint8)
        cv2.fillPoly(inner, [np.array([(205,450),(222,398),(262,372),(305,410),(276,445),(271,492),(296,516),(232,526)])], 1)
        clear = ndimage.binary_dilation(red, iterations=2) | ((inner > 0) & (rgb[..., 0] > 55))
        lab, n = ndimage.label(clear)
        a[clear] = 0
    if name == "resheto":                                   # the thin neon rim around the ink line
        red = (rgb[..., 0] > 95) & (rgb[..., 1] < 45) & (rgb[..., 0] - rgb[..., 1] > 85)
        rim = ndimage.distance_transform_edt(a > 40) < 9
        a[ndimage.binary_dilation(red & rim, iterations=1)] = 0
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
    if name.startswith("nitevod"):                          # the murky backdrop between the limbs
        ink = ndimage.gaussian_filter(rgb.max(2).astype(float), 1.0) < 78
        lit = ndimage.binary_opening(~ink & (a > 60), iterations=2)
        far = ndimage.distance_transform_edt(~lit) > 7
        far[:330] = False
        a[ndimage.binary_opening(far, iterations=1)] = 0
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
