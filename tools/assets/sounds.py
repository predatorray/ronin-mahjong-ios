"""Synthesizes the sound effects: python3 sounds.py <Resources>. Needs numpy."""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
out = Path(sys.argv[1]) / 'Sounds'
out.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(3)


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def low(x, cutoff):
    """One-pole low-pass, twice."""
    a = 1 - np.exp(-2 * np.pi * cutoff / RATE)
    for _ in range(2):
        y = 0.0
        r = np.empty_like(x)
        for i, v in enumerate(x):
            y += a * (v - y)
            r[i] = y
        x = r
    return x


def clack(seconds, tones, decay, noise, cutoff):
    """A tile on a table: a few inharmonic modes that die quickly, and the noise of the contact."""
    x = t(seconds)
    body = sum(a * np.sin(2 * np.pi * f * x) * np.exp(-x * d) for f, a, d in tones)
    return body * decay + low(rng.standard_normal(len(x)), cutoff) * np.exp(-x * 260) * noise


def bell(f, seconds, amount=1.0):
    x = t(seconds)
    return amount * sum(a * np.sin(2 * np.pi * f * k * x) * np.exp(-x * d) for k, a, d in [(1, 1, 5), (2, 0.35, 8), (3.01, 0.18, 12), (5.4, 0.08, 22)])


def mix(*parts):
    n = max(int(RATE * at) + len(x) for at, x in parts)
    y = np.zeros(n)
    for at, x in parts:
        i = int(RATE * at)
        y[i:i + len(x)] += x
    return y


def save(name, y, peak):
    y = y / np.abs(y).max() * peak
    n = min(len(y), 300)
    y[-n:] *= np.linspace(1, 0, n)
    with wave.open(str(out / f'sfx_{name}.wav'), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((y * 32767).astype('<i2').tobytes())


TILE = [(1900, 1, 85), (3150, 0.7, 120), (4900, 0.35, 170), (620, 0.6, 60)]
tile = clack(0.16, TILE, 1, 2.4, 5200)
save('discard', mix((0, tile), (0.028, 0.35 * clack(0.12, TILE, 1, 1.5, 6000))), 0.75)
save('draw', clack(0.09, [(2500, 1, 130), (4100, 0.5, 180)], 1, 1.6, 6500), 0.35)
save('call', mix((0, clack(0.14, TILE, 1, 2.2, 5200)), (0.075, clack(0.14, [(f * 1.06, a, d) for f, a, d in TILE], 1, 2.2, 5200)), (0.15, tile)), 0.8)
x = t(0.09)
save('tap', np.sin(2 * np.pi * (720 * x + 1700 * x * x)) * np.exp(-x * 42) * (1 - np.exp(-x * 900)), 0.4)
save('turn', mix((0, bell(1046.5, 0.5, 0.8)), (0.09, bell(1568, 0.6))), 0.4)
save('win', mix(*[(i * 0.085, bell(f, 1.1)) for i, f in enumerate([659.3, 784, 987.8, 1318.5, 1568])], (0.5, bell(2637, 0.9, 0.35))), 0.6)
