"""Turns the large pictures drawn by art.mjs into WebP: python3 compress.py <Resources>. Needs Pillow."""
import sys
from pathlib import Path

from PIL import Image

for name in ['art_branch', 'art_rays', 'art_emblem', 'art_hills', 'art_clouds', 'table_mat']:
    png = Path(sys.argv[1]) / 'Art' / f'{name}.png'
    if png.exists():
        Image.open(png).save(png.with_suffix('.webp'), quality=92, method=6)
        png.unlink()
