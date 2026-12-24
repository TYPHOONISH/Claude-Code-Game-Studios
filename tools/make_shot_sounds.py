#!/usr/bin/env python3
"""A voice of its own for every painted weapon, and the sounds of the menus, scenes and new places. Everything is made here
from noise and sines, over the punch of the CC0 recordings that are already in assets/audio.
Output: assets/audio/*.ogg. usage: python3 tools/make_shot_sounds.py [name ...]"""
import os, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfilt, resample

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
rng = np.random.default_rng(11)


def t(s): return np.arange(int(SR * s)) / SR
def noise(s): return rng.standard_normal(int(SR * s))
def band(x, a, b): return sosfilt(butter(2, [a, b], "band", fs=SR, output="sos"), x)
def low(x, f): return sosfilt(butter(2, f, "low", fs=SR, output="sos"), x)
def env(s, up, down): return np.minimum(1, t(s) / up) * np.exp(-t(s) / down)
def sweep(s, a, b): return np.sin(2 * np.pi * np.cumsum(a * (b / a) ** (t(s) / s)) / SR)
def tone(s, f): return np.sin(2 * np.pi * f * t(s))


def loud(x, w=.04):
    n = int(w * SR)
    return np.sqrt(np.convolve(x * x, np.ones(n) / n, "same").max())


def rec(name, pitch=1.0, s=9.0):
    """A recording that is already in the game, higher or lower, brought to one loudness."""
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(OUT, name + ".ogg"), "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    x = resample(x, int(len(x) / pitch))[:int(SR * s)]
    x = x / loud(x) * .3
    n = min(400, len(x))
    x[-n:] *= np.linspace(1, 0, n)
    return x


def mix(s, *layers):
    out = np.zeros(int(SR * s))
    for at, x in layers:
        i = int(at * SR)
        x = x[:max(0, len(out) - i)]
        out[i:i + len(x)] += x
    return out


def thump(f=70, s=.22): return sweep(s, f * 2.6, f * .6) * env(s, .001, .055)
def crack(a=1200, b=9000, d=.012): return band(noise(.07), a, b) * env(.07, .0006, d)


def bell(f, d=.25, s=.7, bright=1.0):
    return sum(tone(s, f * m) * np.exp(-t(s) / (d / (1 + i * .8))) * a for i, (m, a) in enumerate([(1, 1), (2.76, .5 * bright), (5.4, .25 * bright)])) * np.minimum(1, t(s) / .002)


def voice(f, s, formants, rough=.0):
    """A throat: a buzz of the pitch curve f through a few resonances."""
    ph = 2 * np.pi * np.cumsum(f * (1 + rough * low(noise(s), 60) * 3)) / SR
    src = sum(np.sin(ph * n) / n for n in range(1, 24))
    return sum(band(src, c * .86, c * 1.16) * a for c, a in formants)


def bubble(f, s=.07): return sweep(s, f, f * 2.1) * env(s, .004, .022)


# ---------------------------------------------------------------- weapons
def gun_ice(k):
    """A cold snap: a hard crack, then splinters of glass and a frozen breath."""
    return mix(.5, (0, crack(2600, 13000, .009) * 1.2), (0, thump(95 * k, .14) * .7), *[(rng.uniform(.005, .1), bell(rng.uniform(2600, 6200) * k, .06, .3) * rng.uniform(.08, .2)) for _ in range(9)], (.02, band(noise(.4), 5000, 12000) * env(.4, .03, .09) * .2))


def gun_dragon(k):
    """The dragon coughs fire: a short roar over a burst of flame."""
    s = .34
    f = (190 * k) * (1 + .5 * np.exp(-t(s) / .05)) * (1 - .4 * t(s) / s)
    roar = voice(f, s, [(420, 1), (900, .8), (1900, .4)], .5) * env(s, .006, .085)
    return mix(.42, (0, roar * .5), (0, band(noise(.36), 160 * k, 1800 * k) * env(.36, .004, .08) * .9), (0, crack(1800, 7000, .008) * .7), (0, thump(62, .2) * .9))


def gun_kraken(k):
    """A gulp from the deep: a hollow suck, a wet slap, bubbles after it."""
    return mix(.42, (0, sweep(.13, 130 * k, 560 * k) * env(.13, .003, .05) * .9), (0, thump(58, .2)), (.02, band(noise(.2), 500, 3200) * env(.2, .004, .035) * .6), *[(.07 + .035 * i, bubble(rng.uniform(420, 1100) * k) * .32) for i in range(6)])


def gun_kitty(k):
    """A shotgun that says meow."""
    s = .36
    u = t(s) / s
    f = k * (560 + 380 * np.sin(np.pi * np.minimum(1, u * 1.25)) - 120 * u)
    a = voice(f, s, [(850, 1), (1500, .9), (2900, .5)], .04) * np.sin(np.pi * u ** .7) ** 1.2
    return mix(.6, (0, rec("shotgun1", 1.25, .4) * .9), (.05, a * .55), (.0, bell(2100 * k, .08, .3) * .12), (.09, bell(2800 * k, .08, .3) * .1))


def gun_bolt(k):
    """Thunder in the barrel: the charge cracks and the arc keeps buzzing."""
    s = .42
    buzz = np.sign(tone(s, 118 * k)) * (rng.random(int(SR * s)) * .5 + .5)
    gate = np.repeat(rng.random(int(s * 80) + 2) > .4, SR // 80 + 1)[:int(SR * s)]
    return mix(.6, (0, rec("shotgun2", .92, .45) * .8), (.012, band(buzz, 900, 8000) * env(s, .002, .13) * (.25 + .75 * gate) * .8), (0, crack(2500, 14000, .012) * 1.1), (0, sweep(.3, 3200 * k, 180) * env(.3, .001, .05) * .5))


def gun_moss(k):
    """An old hollow tree goes off: wood knocks, twigs snap, leaves rustle down."""
    wood = sum(tone(.16, f * k) * np.exp(-t(.16) / d) * a for f, d, a in [(210, .04, 1), (415, .028, .7), (690, .018, .5), (1130, .01, .3)])
    twigs = [(rng.uniform(.03, .22), band(noise(.02), 1400, 6000) * env(.02, .0005, .004) * rng.uniform(.4, .9)) for _ in range(7)]
    return mix(.55, (0, wood * 1.1), (0, thump(56, .24)), (0, low(rec("shotgun1", .85, .35), 1500) * .7), *twigs, (.08, band(noise(.4), 3500, 9000) * env(.4, .05, .1) * (.6 + .4 * tone(.4, 23)) * .22))


def gun_octo(k):
    """Eight wet barrels: a tight rubber blup, short enough to run together."""
    return mix(.15, (0, sweep(.08, 300 * k, 900 * k) * env(.08, .002, .025)), (0, thump(75, .1) * .8), (.004, band(noise(.08), 700, 4000) * env(.08, .001, .015) * .7))


def gun_shark(k):
    """Jaws on a motor: a toothy snap and a spurt of water."""
    snap = sum(np.roll(crack(1600, 6500, .005), int(SR * d)) for d in (0, .011, .021)) * .8
    return mix(.17, (0, snap), (0, thump(68 * k, .13) * 1.0), (.012, band(noise(.13), 1500 * k, 7000) * env(.13, .01, .035) * .45), (0, band(np.sign(tone(.12, 82 * k)), 120, 900) * env(.12, .002, .04) * .5))


def gun_abyss(k):
    """Something behind the stars exhales."""
    s = .6
    trem = 1 + .5 * tone(s, 17)
    return mix(.65, (0, sweep(s, 880 * k, 70 * k) * env(s, .004, .15) * trem * .8), (0, sweep(s, 893 * k, 74 * k) * env(s, .004, .15) * .6), (0, thump(48, .3) * .9), (0, band(noise(.3), 300, 2400) * env(.3, .002, .05) * .5), (.05, bell(1240 * k, .2, .5, .6) * .12))


def cut_crystal(k):
    return mix(.7, (0, rec("slash1", 1.15 * k, .4) * .8), *[(.03 + i * .028, bell(f * k, .16, .5) * .16) for i, f in enumerate([1568, 2093, 2637, 3136, 4186])])


def cut_wave(k):
    s = .6
    n = noise(s)
    u = t(s) / s
    wave = (band(n, 300, 1400) * np.sin(np.pi * u ** .6) ** 2 + band(n, 2500, 9000) * np.sin(np.pi * u) ** 3 * .5)
    return mix(.65, (0, rec("slash2", .9 * k, .4) * .6), (0, wave * .8), *[(rng.uniform(.2, .45), bubble(rng.uniform(700, 1700)) * .2) for _ in range(6)])


def cut_abyss(k):
    s = .55
    return mix(.6, (0, rec("slash3", .75 * k, .5) * .8), (0, sweep(s, 90 * k, 420 * k) * env(s, .12, .12) * .6), (0, sweep(s, 95 * k, 445 * k) * env(s, .12, .12) * .5), (.02, voice(np.full(int(SR * .4), 74.0 * k), .4, [(300, 1), (700, .7)], .8) * env(.4, .06, .1) * .4))


# ---------------------------------------------------------------- the game around the fight
def talk(k):
    """One syllable of nobody's language; the scenes play it at the pitch of whoever speaks."""
    s = .075
    f = 210 * k * (1 + .12 * np.sin(np.pi * t(s) / s))
    return voice(f, s, [(520 * k ** .4, 1), (1250, .7), (2500, .25)], .1) * np.sin(np.pi * t(s) / s) ** .6


def radio(k):
    s = .42
    hiss = band(noise(s), 900, 3200) * (.4 + .6 * np.repeat(rng.random(40), SR // 80)[:int(SR * s)])
    return mix(.5, (0, hiss * env(s, .005, .2) * .7), (.03, band(np.sign(tone(.07, 1250 * k)), 700, 3000) * .4), (.13, band(np.sign(tone(.06, 940 * k)), 700, 3000) * .4), (.4, crack(900, 3500, .01) * .5))


def star(k): return mix(.9, (0, bell(1047 * k, .32, .85) * .6), (.07, bell(1568 * k, .32, .8) * .5), (0, thump(120, .12) * .5), *[(rng.uniform(.08, .35), bell(rng.uniform(3000, 6000), .06, .25) * .06) for _ in range(7)])


def reward(k): return mix(1.1, *[(i * .075, bell(f, .28, .8, .7) * .45) for i, f in enumerate([659, 831, 988, 1319])], *[(rng.uniform(.25, .7), bell(rng.uniform(3000, 6500), .07, .3) * .06) for _ in range(12)])


def chest(k):
    s = .5
    creak = voice(110 + 90 * (t(s) / s) ** 2 + 12 * np.sign(tone(s, 19)), s, [(600, 1), (1400, .9), (2600, .5)], .5) * np.sin(np.pi * t(s) / s)
    return mix(1.7, (0, crack(500, 2500, .02) * .9), (0, thump(90, .15)), (.08, creak * .3), (.55, reward(1) * .9))


def heart(k): return mix(.55, (0, low(thump(86, .16), 420) * 1.3), (.24, low(thump(74, .16), 380)))


def rage(k):
    s = .9
    f = 95 * (1 + .9 * np.minimum(1, t(s) / .25)) * (1 - .25 * t(s) / s)
    return mix(1.1, (0, voice(f, s, [(380, 1), (820, .9), (1700, .5), (2900, .25)], .7) * env(s, .08, .3) * .6), (0, band(noise(1.0), 150, 2200) * env(1.0, .16, .25) * .8), (.14, thump(50, .4) * 1.3))


def wear(k): return mix(.32, (0, band(noise(.16), 700, 4200) * np.sin(np.pi * t(.16) / .16) ** 2 * .5), (.12, crack(1800, 8000, .006)), (.12, bell(1850, .04, .16) * .3), (.2, crack(1400, 6000, .006) * .6))
def page(k): return band(noise(.2), 1400, 7000) * np.sin(np.pi * (t(.2) / .2) ** .6) ** 2 * (1 + .5 * low(noise(.2), 90) * 6)
def horn(k):
    s = 1.8
    f = 73.4 * (1 + .012 * tone(s, 5) * np.minimum(1, t(s)))
    return mix(2.0, (0, sum(voice(f * m, s, [(220, 1), (500, .8), (1100, .4)]) * a for m, a in [(1, 1), (1.498, .6), (2.003, .5)]) * np.minimum(1, t(s) / .12) * np.exp(-np.maximum(0, t(s) - 1.0) / .25) * .4), (0, thump(44, .5) * 1.4))


def tink(k): return mix(.2, (0, bell(1450 * k, .035, .18) * .5), (0, crack(1500, 6000, .004) * .6))
def combo(k): return mix(.3, (0, bell(880 * k, .09, .28) * .6), (.03, bell(1320 * k, .08, .25) * .4))


def engine(k):
    """An old propeller plane: the engine catches, runs up and leaves."""
    s = 3.6
    u = t(s) / s
    rate = 24 + 52 * np.minimum(1, u * 1.8) - 14 * np.maximum(0, u - .7) / .3
    ph = np.cumsum(rate) / SR
    chop = np.maximum(0, np.cos(2 * np.pi * ph)) ** 3
    body = low(np.sin(2 * np.pi * ph * 2) + .6 * np.sin(2 * np.pi * ph * 5), 900)
    vol = np.minimum(1, u * 5) * np.minimum(1, (1 - u) * 3.5)
    return (chop * band(noise(s), 90, 2400) * 1.2 + body * .35) * vol


# ---------------------------------------------------------------- places: loops without a seam
def seamless(x, s=1.5):
    n = int(SR * s)
    w = np.linspace(0, 1, n)
    head = x[:n] * np.sqrt(w) + x[-n:] * np.sqrt(1 - w)
    return np.concatenate([head, x[n:-n]])


def drip(f): return mix(.6, (0, bubble(f, .05)), (.11, bubble(f * 1.02, .05) * .3), (.23, bubble(f * .99, .05) * .12))


def amb_water(k):
    s = 13.5
    flow = band(noise(s), 240, 900) * (.7 + .3 * low(noise(s), .8) * 40).clip(.2, 1.4) * .12
    return seamless(mix(s, (0, flow), (0, low(noise(s), 90) * .5), *[(rng.uniform(1.6, 11.2), drip(rng.uniform(600, 1500)) * rng.uniform(.1, .3)) for _ in range(17)]))


def amb_hall(k):
    """A dead building: the hum of the last lamps, a relay, something that still beeps far away."""
    s = 13.5
    hum = sum(tone(s, 50 * m) * a for m, a in [(1, .10), (2, .12), (3, .05), (6, .03), (12, .012)]) * (1 + .15 * tone(s, .37))
    far = [(2.0 + 2.2 * i, low(tone(.12, 980), 1500) * env(.12, .01, .08) * .05) for i in range(5)]
    return seamless(mix(s, (0, hum), (0, band(noise(s), 100, 500) * .06), *far, *[(rng.uniform(1.6, 11), crack(1500, 6000, .004) * .12) for _ in range(6)]))


def amb_wind(k):
    s = 14.5
    a, b = [np.interp(t(s), np.linspace(0, s, 12), np.r_[(v := rng.uniform(.25, 1, 11)), v[:1]]) for _ in range(2)]
    n = noise(s)
    return seamless(band(n, 160, 620) * a * .5 + band(n, 700, 1300) * b ** 3 * .35 + low(n, 90) * .8)


GUN = {"gun_ice": gun_ice, "gun_dragon": gun_dragon, "gun_kraken": gun_kraken, "gun_kitty": gun_kitty, "gun_bolt": gun_bolt, "gun_moss": gun_moss,
       "gun_octo": gun_octo, "gun_shark": gun_shark, "gun_abyss": gun_abyss, "cut_crystal": cut_crystal, "cut_wave": cut_wave, "cut_abyss": cut_abyss}
LEVEL = {"gun_kitty": -11, "gun_bolt": -11, "gun_moss": -11, "gun_octo": -16, "gun_shark": -16, "gun_dragon": -14}
S = {n + str(i + 1): (f, k, LEVEL.get(n, -13)) for n, f in GUN.items() for i, k in enumerate((1, 1.09))}
S |= {"talk1": (talk, 1, -21), "talk2": (talk, 1.12, -21), "talk3": (talk, .92, -21), "radio": (radio, 1, -21), "star": (star, 1, -15), "reward": (reward, 1, -16),
      "chest": (chest, 1, -15), "heart": (heart, 1, -14), "rage": (rage, 1, -12), "wear": (wear, 1, -19), "page": (page, 1, -25), "horn": (horn, 1, -13),
      "tink": (tink, 1, -20), "combo": (combo, 1, -21), "engine": (engine, 1, -14),
      "amb_water": (amb_water, 1, -27), "amb_hall": (amb_hall, 1, -29), "amb_wind": (amb_wind, 1, -25)}

if __name__ == "__main__":
    for name, (f, k, db) in S.items():
        x = f(k)
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        x = x - x.mean()
        loop = name.startswith("amb_")
        if not loop:
            x[-300:] *= np.linspace(1, 0, 300)
        x = np.tanh(x / loud(x, 1.0 if loop else .04) * 10 ** (db / 20) * 1.1)
        p = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "2" if loop else "3", os.path.join(OUT, name + ".ogg")], stdin=subprocess.PIPE)
        p.communicate(x.astype(np.float32).tobytes())
        c = np.abs(np.fft.rfft(x)) ** 2
        fr = np.fft.rfftfreq(len(x), 1 / SR)
        print("%-12s %5.2f s  peak %.2f  middle %5d Hz" % (name, len(x) / SR, np.abs(x).max(), (c * fr).sum() / c.sum()))
