#!/usr/bin/env python3
"""The game's own sounds, worked out from nothing but sines and noise (plan item 116).

    .venv/bin/python tools/make_sounds.py [folder]      # default: assets/sounds

level_up.wav    a deep bell and a choir of a fifth that opens upwards: a new level of the hero
item_broke.wav  a crack and pieces of metal that fall: something he wore is worn out and gone

The game of 1996 has no sound for either. Always the same numbers, so the files change only with this program.
"""
import os
import sys
import wave

import numpy as np

RATE = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def seconds(length):
    return np.arange(int(RATE * length)) / RATE


def bell(length, tone, loud=1.0, dark=1.0):
    """A struck bell: partials that do not fit each other, the high ones gone first."""
    t = seconds(length)
    out = np.zeros_like(t)
    for ratio, part, lasts in ((0.5, 0.55, 1.5), (1.0, 1.0, 1.0), (1.19, 0.45, 0.8), (1.5, 0.3, 0.7), (2.0, 0.5, 0.55), (2.52, 0.28, 0.4), (3.01, 0.2, 0.3), (4.1, 0.14, 0.2), (5.43, 0.08, 0.13)):
        beat = 1.0 + 0.0015 * ratio
        wave_ = np.sin(2 * np.pi * tone * ratio * t) + 0.6 * np.sin(2 * np.pi * tone * ratio * beat * t)
        out += part * wave_ * np.exp(-t * 2.6 / (lasts * dark))
    return loud * out * np.minimum(t / 0.004, 1.0)


def voices(length, tone, rise, fall, seed):
    """An 'ah' of a few singers, none of them quite in tune."""
    t = seconds(length)
    dice = np.random.default_rng(seed)
    out = np.zeros_like(t)
    for _ in range(5):
        wobble = 1.0 + 0.004 * np.sin(2 * np.pi * dice.uniform(4.2, 5.8) * t + dice.uniform(0, 6)) + dice.uniform(-0.004, 0.004)
        phase = 2 * np.pi * np.cumsum(tone * wobble) / RATE
        for n in range(1, 16):
            f = n * tone
            shape = np.exp(-((f - 650) / 240) ** 2) + 0.6 * np.exp(-((f - 1080) / 260) ** 2) + 0.18 * np.exp(-((f - 2600) / 500) ** 2) + 0.25 / n
            out += shape * np.sin(n * phase + dice.uniform(0, 6)) / 5
    return out * np.clip(t / rise, 0, 1) ** 1.5 * np.clip((length - t) / fall, 0, 1) ** 1.8


def hall(dry, length, share, seed):
    """The room it sounds in: noise that dies away and grows dull."""
    t = seconds(length)
    tail = np.random.default_rng(seed).normal(size=t.size) * np.exp(-t * 5.5 / length)
    tail = np.convolve(tail, np.hanning(24) / np.hanning(24).sum(), "same")
    size = dry.size + tail.size
    wet = np.fft.irfft(np.fft.rfft(dry, size) * np.fft.rfft(tail, size), size)
    out = np.zeros(size)
    out[:dry.size] = dry
    return out + share * np.abs(dry).max() * wet / np.abs(wet).max()


def put(out, what, at):
    i = int(at * RATE)
    out[i:i + what.size] += what[:out.size - i]


def level_up():
    out = np.zeros(int(RATE * 2.6))
    d = 146.83
    put(out, bell(2.5, d / 2, 0.55, 1.4), 0.0)
    for at, tone, loud in ((0.0, d * 2, 0.42), (0.13, d * 3, 0.38), (0.27, d * 4, 0.44), (0.43, d * 6, 0.26)):
        put(out, bell(2.1, tone, loud), at)
    put(out, 0.50 * voices(2.2, d, 0.30, 1.3, 1), 0.05)
    put(out, 0.42 * voices(2.1, d * 1.5, 0.34, 1.3, 2), 0.18)
    put(out, 0.42 * voices(2.0, d * 2, 0.38, 1.3, 3), 0.32)
    return hall(out, 1.1, 0.35, 4)


def item_broke():
    dice = np.random.default_rng(7)
    out = np.zeros(int(RATE * 1.0))
    t = seconds(0.22)
    noise = dice.normal(size=t.size)
    snap = np.diff(noise, prepend=0.0) * np.exp(-t * 55) + 0.8 * np.convolve(noise, np.ones(40) / 40, "same") * 4 * np.exp(-t * 26)
    put(out, 0.9 * snap, 0.0)
    put(out, 1.1 * np.sin(2 * np.pi * (70 + 60 * np.exp(-t * 40)) * t) * np.exp(-t * 20), 0.0)

    def ring(tone, loud, lasts):
        u = seconds(lasts * 4)
        return loud * sum(a * np.sin(2 * np.pi * tone * r * u) for r, a in ((1, 1), (1.47, 0.7), (2.09, 0.6), (2.83, 0.35))) * np.exp(-u / lasts) * np.minimum(u / 0.0008, 1)
    put(out, ring(610, 0.55, 0.075), 0.004)
    for at, tone, loud in ((0.13, 1250, 0.30), (0.21, 1720, 0.24), (0.27, 1430, 0.18), (0.36, 2100, 0.16), (0.41, 1650, 0.11), (0.50, 1900, 0.07), (0.56, 2300, 0.05)):
        put(out, ring(tone, loud, 0.035), at)
    return hall(out, 0.5, 0.16, 8)


def save(path, sound, loudest):
    sound = np.tanh(1.2 * sound / np.abs(sound).max())
    sound *= loudest / np.abs(sound).max()
    end = np.nonzero(np.abs(sound) > 0.001)[0][-1] + 1
    sound = sound[:end] * np.minimum((end - np.arange(end)) / (0.02 * RATE), 1.0)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((sound * 32767).astype("<i2").tobytes())
    print(path, "%.2f s" % (end / RATE), "loudness %.3f" % np.sqrt(np.mean(sound ** 2)))


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "sounds")
    os.makedirs(folder, exist_ok=True)
    save(os.path.join(folder, "level_up.wav"), level_up(), 0.75)
    save(os.path.join(folder, "item_broke.wav"), item_broke(), 0.8)
