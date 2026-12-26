#!/usr/bin/env python3
"""The sounds of the elements, made from noise and sines (no recordings, nobody's rights): ice, fire, flamer, tesla, zap,
pop, void, bark. Output: assets/audio/*.ogg. usage: python3 tools/make_fx_sounds.py"""
import sys, os
import subprocess
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(5)


def t(s): return np.arange(int(SR * s)) / SR
def noise(s): return rng.standard_normal(int(SR * s))
def band(x, a, b): return sosfilt(butter(2, [a, b], "band", fs=SR, output="sos"), x)
def env(s, up, down): return np.minimum(1, t(s) / up) * np.exp(-t(s) / down)
def sweep(s, a, b): return np.sin(2 * np.pi * np.cumsum(a * (b / a) ** (t(s) / s)) / SR)


def mix(s, *layers):
    out = np.zeros(int(SR * s))
    for at, x in layers:
        i = int(at * SR)
        x = x[:len(out) - i]
        out[i:i + len(x)] += x
    return out


def ice(k):
    """A glassy crack and a handful of ringing splinters."""
    parts = [(0, band(noise(.05), 1800, 9000) * env(.05, .001, .012) * 1.6)]
    for _ in range(11):
        f = rng.uniform(2200, 6800) * k
        parts.append((rng.uniform(0, .16), (np.sin(2 * np.pi * f * t(.35)) + .5 * np.sin(2 * np.pi * f * 2.76 * t(.35))) * env(.35, .001, rng.uniform(.03, .09)) * rng.uniform(.1, .3)))
    return mix(.5, *parts)


def fire(k):
    return mix(.6, (0, band(noise(.6), 120 * k, 1500 * k) * env(.6, .05, .16)), (0, band(noise(.6), 2500, 7000) * env(.6, .03, .07) * .35))


def flamer(k):
    n = band(noise(.32), 90 * k, 900 * k) * env(.32, .03, .14)
    return mix(.32, (0, n * (1 + .5 * np.sin(2 * np.pi * 31 * t(.32)))), (0, band(noise(.32), 2000, 6000) * env(.32, .02, .1) * .3))


def zap(k, s=.32):
    buzz = np.sign(np.sin(2 * np.pi * 110 * k * t(s))) * (rng.random(int(SR * s)) * .5 + .5)
    gate = np.repeat(rng.random(int(s * 90) + 2) > .35, SR // 90 + 1)[:int(SR * s)]
    return mix(s, (0, band(buzz, 700, 7500) * env(s, .002, .09) * (.35 + .65 * gate)), (0, band(noise(.04), 1500, 9000) * env(.04, .001, .01) * 1.5))


def tesla(k):
    return mix(.5, (0, zap(k, .45)), (0, sweep(.4, 1500 * k, 260 * k) * env(.4, .002, .09) * .5), (0, np.sin(2 * np.pi * 70 * t(.3)) * env(.3, .003, .08) * .7))


def pop(k): return mix(.18, (0, sweep(.12, 380 * k, 1250 * k) * env(.12, .003, .035)), (.06, sweep(.1, 700 * k, 1700 * k) * env(.1, .002, .02) * .5))


def void(k):
    return mix(.9, (0, sweep(.8, 420 * k, 48 * k) * env(.8, .12, .3)), (0, band(noise(.8), 200, 1100) * np.linspace(1, 0, int(SR * .8)) ** 2 * env(.8, .2, .4) * .5), (.1, sweep(.6, 900 * k, 1900 * k) * env(.6, .2, .12) * .12))


def bark(k):
    def one(p):
        s = .19
        f = 330 * p * (1 + .5 * np.exp(-t(s) / .03)) * (1 - .3 * t(s) / s)
        ph = 2 * np.pi * np.cumsum(f) / SR
        v = sum(np.sin(ph * n) / n for n in range(1, 12)) + noise(s) * .5
        return band(v, 380, 2700) * env(s, .008, .06)
    return mix(.52, (0, one(k)), (.24, one(k * .93)))


def steam(k): return mix(.9, (0, band(noise(.9), 1800 * k, 9000) * env(.9, .02, .22)))



def far_siren(k):                                   # an old hand siren some streets away
    s = 6.0
    f = 300 + 190 * np.sin(np.pi * np.clip(t(s) / 5.4, 0, 1)) ** .7
    x = np.sin(2 * np.pi * np.cumsum(f * k) / SR) + .3 * np.sin(4 * np.pi * np.cumsum(f * k) / SR)
    x = band(x, 200, 900) * np.minimum(1, t(s) / 1.6) * np.minimum(1, (s - t(s)) / 2.2)
    for d in (.23, .41, .67):
        n = int(d * SR); x[n:] += .4 * x[:-n]
    return x


def far_blast(k): return band(noise(2.6), 30, 170 * k) * env(2.6, .05, .6) + .5 * sweep(2.6, 60 * k, 28) * env(2.6, .03, .5)


S = {"ice1": (ice, 1, -17), "ice2": (ice, 1.15, -17), "ice3": (ice, .88, -17), "fire1": (fire, 1, -16), "fire2": (fire, 1.2, -16),
     "flamer1": (flamer, 1, -19), "flamer2": (flamer, 1.15, -19), "zap1": (zap, 1, -20), "zap2": (zap, 1.25, -20), "tesla1": (tesla, 1, -13), "tesla2": (tesla, 1.12, -13),
     "pop1": (pop, 1, -20), "pop2": (pop, 1.2, -20), "void1": (void, 1, -15), "bark1": (bark, 1, -15), "bark2": (bark, .85, -15), "steam": (steam, 1, -17), "far_siren": (far_siren, 1, -20), "far_blast": (far_blast, 1, -14)}
only = sys.argv[1:]                                 # names, or all of them
for name, (f, k, db) in S.items():
    if only and name not in only:
        continue
    x = f(k)
    x = x - x.mean()
    x[-300:] *= np.linspace(1, 0, 300)
    w = int(.04 * SR)
    loud = np.sqrt(np.convolve(x * x, np.ones(w) / w, "same").max())
    x = np.tanh(x / loud * 10 ** (db / 20) * 1.1)
    p = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")], stdin=subprocess.PIPE)
    p.communicate(x.astype(np.float32).tobytes())
    print(name, len(x) / SR)
