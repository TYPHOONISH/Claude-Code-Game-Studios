"""Cuts the user's mutant concept sheets (M-04 Краснух, M-07 Нитевод damage states) out of their
dark backgrounds with GrabCut and saves game sprites. Needs opencv-python-headless, scipy, Pillow.
Source paths are the Drive downloads of the two sheets."""
import cv2, numpy as np
from PIL import Image
from scipy import ndimage

D = "/root/.claude/projects/-home-user-Claude-Code-Game-Studios/f5568d57-7aec-5e42-956d-f598290726ea/tool-results/mcp-Google_Drive-blob-"
OUT = "assets/sprites/mutants/"
H = 560   # output height in px


def grabcut(path, box, rect, it=6):
    img = cv2.imread(path)[box[1]:box[3], box[0]:box[2]]
    mask = np.zeros(img.shape[:2], np.uint8)
    cv2.grabCut(img, mask, rect, np.zeros((1, 65)), np.zeros((1, 65)), it, cv2.GC_INIT_WITH_RECT)
    m = ((mask == 1) | (mask == 3)).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    if n > 1:
        m = (lab == 1 + np.argmax(st[1:, 4])).astype(np.uint8)
    m = ndimage.binary_fill_holes(m).astype(np.uint8)
    al = np.clip((cv2.GaussianBlur(m.astype(np.float32), (0, 0), 1.2) - 0.3) / 0.5, 0, 1)
    rgba = cv2.cvtColor(img, cv2.COLOR_BGR2RGBA)
    rgba[..., 3] = (al * 255).astype(np.uint8)
    im = Image.fromarray(rgba)
    return im.crop(im.getbbox())


def save(im, name):
    w = int(im.width * H / im.height)
    im.resize((w, H), Image.LANCZOS).save(OUT + name)


if __name__ == "__main__":
  sheet = D + "1797111433370-s2t5nf.png"        # Нитевод, four damage states
  for i, b in enumerate([(0, 100, 390, 520), (390, 100, 770, 520), (770, 100, 1160, 520), (1160, 100, 1536, 520)]):
    save(grabcut(sheet, b, (8, 8, b[2] - b[0] - 16, b[3] - b[1] - 16)), "nitevod_%d.png" % i)
  save(grabcut(D + "1797111433124-pr2p18.png", (0, 120, 620, 920), (10, 10, 600, 780)), "krasnukh.png")
