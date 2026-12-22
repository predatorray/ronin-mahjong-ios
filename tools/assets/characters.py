"""Character art and voices, from the web version:
    python3 characters.py <ronin-mahjong> <folder with upscaled busts: <id>_bust.png> <Resources>

The busts fill the height of the screen on the home page, so they start from a 4x upscale
(RealESRGAN_x4plus_anime_6B) of the web version's 600x760 images. Hair and shoulders that the
original picture cuts off at its border fade out instead of ending in a straight line.
"""
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

web, upscaled, out = (Path(p) for p in sys.argv[1:4])
IDS = ["sakura", "yuki", "rin", "akane", "mei", "hana", "kaede", "aoi"]
FACES = ["neutral", "happy", "sad", "surprised", "smug", "wink"]
HEIGHT = 1800
# how much of the width fades at each side; more where the border cuts through the body
FADE = {"aoi": 0.2, "mei": 0.17, "rin": 0.14, "kaede": 0.14}


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


for c in IDS:
    src = web / "public/characters" / c
    im = Image.open(upscaled / f"{c}_bust.png").convert("RGBA")
    w = round(im.width * HEIGHT / im.height)
    a = np.asarray(im.resize((w, HEIGHT), Image.LANCZOS)).astype(np.float32)
    x = np.arange(w) / w
    edge = FADE.get(c, 0.07)
    fade = smooth(x / edge) * smooth((1 - x) / edge)
    a[..., 3] *= fade[None, :]
    Image.fromarray(a.round().astype(np.uint8), "RGBA").save(out / "Characters" / f"char_{c}_bust.webp", quality=88, method=6)
    for f in FACES:
        shutil.copy(src / f"{f}.webp", out / "Characters" / f"char_{c}_{f}.webp")
    for v in (src / "voice").glob("*.m4a"):
        shutil.copy(v, out / "Voices" / f"voice_{c}_{v.stem}.m4a")
print("done")
