"""Cuts, layers and levels the game's sounds from CC0 recordings.

usage: python make_sounds.py <raw folder: files named by freesound id> <@fastmotion/sfx "sounds" folder>
Writes assets/audio/*.ogg; sources are listed in assets/audio/CREDITS.md. The raw recordings are not kept in the repository.
A layer is [source, from s, to s, gain dB, speed]; numbers are freesound ids, words are files of @fastmotion/sfx.
A sound is: loudest 40 ms in dB, low cut in Hz, layers. Names ending in 1, 2, 3 are variants of one sound.
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
FM = {"tap": "interface/click-tap-firm", "button": "interface/click-button-firm", "latch": "interface/click-latch-medium",
      "register": "money/money-register", "coin": "money/money-coin-drop", "stack": "money/money-coin-stack",
      "fanfare": "notifications/notification-success-fanfare", "sparkle": "notifications/notification-success-sparkle",
      "bubble": "notifications/notification-success-bubble", "fall": "notifications/notification-failure-fall",
      "shimmer": "shimmers/shimmer-short-bright", "sting": "logo-stings/sting-bold-short", "whoosh": "whooshes/whoosh-fast-hard",
      "slam": "cinematic-hits/cinematic-slam-big", "deep": "impacts/impact-deep-hard"}
S = {
    # guns
    "shot1": [-11, 70, [500201, 0, .55, 0, 1], [163456, 0, .3, -3, 1]],
    "shot2": [-11, 70, [500201, 0, .55, 0, 1.05], [163456, 0, .3, -1, .94]],
    "rifle1": [-12, 70, [163457, 0, .4, 0, 1], [162397, .04, .5, -5, 1]],
    "rifle2": [-12, 70, [163457, 0, .4, 0, 1.04], [162397, .04, .5, -3, .96]],
    "rifle3": [-12, 70, [163457, 0, .4, 0, .97], [520935, .155, .27, -4, 1]],
    "shotgun1": [-7, 55, [405504, .05, 1.3, 0, 1], [163455, 0, .5, -2, .92], [500201, 0, .4, -8, .7]],
    "shotgun2": [-7, 55, [405504, .05, 1.3, 0, .95], [163455, 0, .5, 0, .98], [500201, 0, .4, -8, .75]],
    "minigun1": [-12, 70, [500304, 0, .24, 0, 1], [163457, 0, .22, -4, .85]],
    "minigun2": [-12, 70, [500304, 0, .24, 0, 1.05], [163457, 0, .22, -3, .9]],
    "spin": [-24, 200, [500198, 0, .42, 0, 1]],
    "plasma1": [-12, 80, [500303, 0, .8, 0, 1.25], [581176, 0, .5, -6, 1.5]],
    "plasma2": [-12, 80, [500303, 0, .8, 0, 1.35], [581176, 0, .5, -4, 1.4]],
    "boom1": [-6, 40, [397691, 0, 2.6, 0, 1], [182429, 0, 1.5, -4, 1]],
    "boom2": [-6, 40, [397691, 0, 2.6, 0, .9], [607049, 0, 2.2, -5, 1.1]],
    "mag_out": [-17, 120, [379982, 0, .56, 0, 1], [350349, 0, .12, -3, 1]],
    "mag_in": [-15, 120, [379977, .06, .55, 0, 1], [387849, .1, .3, -4, 1]],
    "pistol_out": [-18, 120, [171208, .5, .78, 0, 1]],
    "pistol_in": [-16, 120, [171209, 1.18, 1.45, 0, 1], [387849, .1, .3, -8, 1.1]],
    "rack": [-15, 120, [616757, 1.12, 1.45, 0, 1]],
    "pump": [-13, 120, [500294, .14, .85, 0, 1]],
    "shell1": [-17, 120, [383933, 0, .2, 0, 1], [108793, .08, .32, -6, 1]],
    "shell2": [-17, 120, [392014, 0, .2, 0, 1], [108793, .08, .32, -6, 1.1]],
    "dry": [-20, 150, [588733, .05, .25, 0, 1]],
    "brass1": [-27, 400, [522395, .08, .5, 0, 1]],
    "brass2": [-27, 400, [522290, .3, .7, 0, 1]],
    "brass3": [-27, 400, [522295, .24, .9, 0, 1]],
    "hull": [-25, 150, [523059, 0, .8, 0, 1]],
    "mag_drop": [-22, 120, [379978, 0, .6, 0, .85]],
    "nade_throw": [-21, 80, [611613, 0, .45, 0, 1], ["whoosh", 0, .5, -6, 1]],
    # blades, bodies
    "slash1": [-15, 90, [60004, 0, .36, 0, 1], [441666, .02, .5, -11, 1.1]],
    "slash2": [-15, 90, [59992, 0, .4, 0, 1.15], [441666, .02, .5, -11, 1.2]],
    "slash3": [-15, 90, [147288, .03, .32, 0, 1], [441666, .02, .5, -11, 1]],
    "hit1": [-17, 90, [522501, .08, .45, 0, 1]],
    "hit2": [-17, 90, [522502, .04, .45, 0, 1]],
    "hit3": [-17, 90, [522503, .02, .4, 0, 1], [460874, 0, .15, -6, 1]],
    "gore1": [-13, 60, [460867, 0, .15, 0, .7], [630593, 0, .26, -3, 1], [522307, .1, .5, -3, 1]],
    "gore2": [-13, 60, [460869, 0, .15, 0, .65], [524136, .8, 1.35, -5, 1], [522315, .04, .4, -3, 1]],
    "gore3": [-13, 60, [460872, 0, .15, 0, .6], [630592, 0, .3, -3, .9], [522307, .1, .5, -2, .85]],
    "fall": [-19, 50, [346693, .72, 1.1, 0, 1.1], [614064, .02, .5, -6, 1.2]],
    "zdie1": [-16, 90, [555412, 0, .68, 0, 1]],
    "zdie2": [-16, 90, [445982, .05, 1.7, 0, 1.1]],
    "zdie3": [-16, 90, [151710, .1, 1.7, 0, 1.15]],
    "zdie4": [-16, 90, [555411, 0, .85, 0, .85]],
    "growl1": [-21, 90, [555416, 0, 2.6, 0, .95]],
    "growl2": [-21, 90, [555415, .1, 3.0, 0, 1]],
    "growl3": [-21, 90, [204820, .05, 3.3, 0, 1]],
    "growl4": [-21, 90, [204821, 0, 2.5, 0, 1.05]],
    "growl5": [-21, 90, [560594, 0, 1.4, 0, 1]],
    "big1": [-16, 60, [560594, 0, 1.4, 0, .68], [555417, 0, 2.5, -4, .75]],
    "big2": [-16, 60, [555413, .15, 2.3, 0, .66]],
    "roar": [-10, 50, [429083, 0, 2.9, 0, .8], [555413, .15, 2.3, -5, .55]],
    "spit": [-18, 120, [460870, 0, .15, 0, .45], [555411, .25, .7, -9, 1.3]],
    "splash": [-20, 120, [460873, 0, .15, 0, .5]],
    "slam": [-9, 45, [614064, .02, .8, 0, .85], [442958, 0, .8, -3, 1], ["deep", 0, .9, -4, 1]],
    "hurt1": [-15, 110, [413176, .02, .45, 0, 1]],
    "hurt2": [-15, 110, [413178, .01, .4, 0, 1]],
    "hurt3": [-15, 110, [413182, .01, .4, 0, 1]],
    "hurt4": [-15, 110, [413181, .03, .42, 0, 1]],
    "dash": [-18, 90, ["whoosh", 0, .6, 0, 1]],
    "step1": [-29, 90, [197778, 0, .3, 0, 1]],
    "step2": [-29, 90, [197779, .02, .33, 0, 1]],
    "step3": [-29, 90, [197780, .04, .33, 0, 1]],
    "step4": [-29, 90, [197781, 0, .3, 0, 1]],
    # rewards, menus
    "coin1": [-24, 200, [336913, 0, .4, 0, 1]],
    "coin2": [-24, 200, [336913, 0, .4, 0, 1.12]],
    "gem": [-22, 200, [194439, 0, .3, 0, 1], ["shimmer", 0, .5, -4, 1]],
    "heal": [-19, 120, ["bubble", 0, .54, 0, 1]],
    "ammo": [-18, 120, [379978, 0, .5, 0, 1.1]],
    "click": [-22, 100, ["button", 0, .1, 0, 1], ["latch", 0, .2, -8, 1]],
    "buy": [-17, 120, ["register", 0, .9, 0, 1], ["sparkle", 0, .64, -2, 1]],
    "deny": [-20, 100, ["fall", 0, .54, 0, 1]],
    "level": [-17, 100, [442943, 0, 1.65, 0, 1]],
    "wave": [-15, 45, ["slam", .15, 2, 0, 1]],
    "win": [-15, 80, ["sting", 0, 3.1, 0, 1], [397355, 0, 1.7, -5, 1]],
    "lose": [-15, 45, ["slam", .15, 2.2, 0, .8], ["fall", 0, .54, -8, .6]],
    # places
    "train": [-17, 40, [478564, 34.5, 41.5, 0, 1]],
    "crow1": [-23, 200, [611150, 0, .58, 0, 1]],
    "crow2": [-23, 200, [611150, 0, .58, 0, .88]],
    "bats": [-25, 150, [386706, .12, 1.0, 0, 1.3]],
}
# loops: loudness dB (mean), low cut, seconds, crossfade, stereo, layers as above; a layer shorter than the loop repeats
LOOPS = {
    "amb_metro": [-33, 45, 28, 3, False, [260999, 3, 24, 0, 1], [580931, 0, 15.6, -8, 1], [464419, 0, 6.12, -16, .8]],
    "amb_night": [-34, 60, 24, 3, False, [565491, 0, 4.74, 0, .8], [565491, 0, 4.74, -2, .57], [266164, 0, 9.5, -12, 1]],
    "amb_street": [-33, 60, 24, 3, False, [565491, 0, 4.74, -3, .7], [188038, 0, 2.86, 0, 1], [188038, 0, 2.86, -3, .83]],
    "mus_menu": [-25, 35, 0, 0, True, [514164, 0, 99, 0, 1]],
    "mus_fight": [-25, 45, 0, 0, True, [456078, 0, 99, 0, 1]],
    "mus_boss": [-24, 45, 58, 3, True, [573803, 1, 62, 0, 1]],
}


def load(raw, fm, src, ch=1):
    path = os.path.join(raw, str(src)) if isinstance(src, int) else os.path.join(fm, FM[src] + ".flac")
    d = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(d, np.float32).reshape(-1, ch).astype(np.float64)


def cut(x, a, b, db, speed, loop):
    x = x[int(a * SR):int(b * SR)]
    n = int(len(x) / speed)
    at = np.arange(n) * speed
    x = np.stack([np.interp(at, np.arange(len(x)), x[:, c]) for c in range(x.shape[1])], 1)
    if not loop:
        f = min(int(.002 * SR), n // 4)
        x[:f] *= np.linspace(0, 1, f)[:, None]
        f = max(int(.012 * SR), int(n * .25))
        x[-f:] *= (np.linspace(1, 0, f) ** 1.5)[:, None]
    return x / (np.abs(x).max() + 1e-9) * 10 ** (db / 20)


def low_cut(x, hz):
    X = np.fft.rfft(x, axis=0)
    r = np.fft.rfftfreq(len(x), 1 / SR) / hz
    return np.fft.irfft(X * (r ** 4 / (1 + r ** 4))[:, None], len(x), axis=0)


def limit(x):
    """Leaves everything under 0.7 alone and rounds the rest off below 0.97."""
    a = np.abs(x)
    return np.where(a < .7, x, np.sign(x) * (.7 + .27 * np.tanh((a - .7) / .27)))


def save(name, x, q):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-", "-map_metadata", "-1",
                    "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], input=x.astype(np.float32).tobytes(), check=True)


def main(raw, fm):
    os.makedirs(OUT, exist_ok=True)
    for name, (db, hz, *layers) in S.items():
        parts = [cut(load(raw, fm, l[0]), *l[1:], False) for l in layers]
        x = np.zeros((max(map(len, parts)), 1))
        for p in parts:
            x[:len(p)] += p
        x = low_cut(np.vstack([x, np.zeros((400, 1))]), hz)
        h = min(int(.04 * SR), len(x))
        loud = np.sqrt(np.convolve(x[:, 0] ** 2, np.ones(h) / h, "valid").max())
        save(name, limit(x * 10 ** (db / 20) / loud), 4)
    for name, (db, hz, secs, fade, stereo, *layers) in LOOPS.items():
        ch = 2 if stereo else 1
        parts = [cut(load(raw, fm, l[0], ch), *l[1:], True) for l in layers]
        if secs:
            n, f = int(secs * SR), int(fade * SR)
            x = np.zeros((n + f, ch))
            for p in parts:                       # a short piece repeats with its own crossfade
                g = min(int(.5 * SR), len(p) // 4)
                w = np.minimum(1, np.minimum(np.arange(len(p)), np.arange(len(p))[::-1]) / g)[:, None]
                at = 0
                while at < n + f:
                    m = min(len(p), n + f - at)
                    x[at:at + m] += (p * np.sqrt(w))[:m]
                    at += len(p) - g
            k = np.linspace(0, 1, f)[:, None]
            x[:f] = x[:f] * np.sqrt(k) + x[n:n + f] * np.sqrt(1 - k)
            x = x[:n]
        else:
            x = parts[0]
        x = low_cut(x, hz)
        save(name, limit(x * 10 ** (db / 20) / np.sqrt((x ** 2).mean())), 3 if stereo else 2)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
