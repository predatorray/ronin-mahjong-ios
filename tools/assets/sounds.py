"""Makes the sound effects: python3 sounds.py <Resources>. Needs numpy.

The tiles are real: tile_hits/ holds takes cut from "Domino pieces 2" by Macif (CC0,
https://freesound.org/s/329100/). Everything else is synthesized."""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
out = Path(sys.argv[1]) / 'Sounds'
out.mkdir(parents=True, exist_ok=True)


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def hit(name, slower=1.15):
    """A take of a tile put on a table, all equally loud. Mahjong tiles are thicker and heavier than
    dominoes: playing the take slower makes it deeper."""
    with wave.open(str(Path(__file__).parent / 'tile_hits' / f'{name}.wav')) as f:
        x = np.frombuffer(f.readframes(f.getnframes()), '<i2') / 32768
    n = int(len(x) * slower)
    y = np.fft.irfft(np.fft.rfft(x), n)
    return y / np.sqrt((y[:RATE // 20] ** 2).mean())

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


TAKES = [hit(f'place{i}') for i in (1, 2, 3)]
save('discard', TAKES[2], 0.9)
save('draw', hit('touch', 1.05), 0.3)
# the tiles of a meld, laid down one after the other
save('call', mix((0, 0.8 * TAKES[1]), (0.075, 0.8 * TAKES[2]), (0.15, TAKES[0])), 0.9)
x = t(0.09)
save('tap', np.sin(2 * np.pi * (720 * x + 1700 * x * x)) * np.exp(-x * 42) * (1 - np.exp(-x * 900)), 0.4)
save('turn', mix((0, bell(1046.5, 0.5, 0.8)), (0.09, bell(1568, 0.6))), 0.4)
save('win', mix(*[(i * 0.085, bell(f, 1.1)) for i, f in enumerate([659.3, 784, 987.8, 1318.5, 1568])], (0.5, bell(2637, 0.9, 0.35))), 0.6)
