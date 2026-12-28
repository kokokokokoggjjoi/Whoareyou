"""Makes the smoke, flash and cloud pictures: python tools/build_pictures.py   (needs numpy and Pillow)"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets')
rng = np.random.default_rng(3)

def tile(n, beta, seed):
    """Noise that repeats without a seam."""
    r = np.random.default_rng(seed); f = np.fft.fftfreq(n) * n
    k = np.hypot(*np.meshgrid(f, f)); k[0, 0] = 1
    x = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * k ** -beta * (k < n / 3)))
    x -= x.min(); return x / x.max()

n = 256
y, x = np.mgrid[0:n, 0:n] / (n / 2) - 1 + 1 / n
r = np.hypot(x, y); a = np.arctan2(y, x)
def puff(seed):
    q = tile(n, 1.55, seed); edge = 0.86 + (q - 0.5) * 0.8
    m = np.clip((edge - r) / 0.42, 0, 1); m = m * m * (3 - 2 * m) * np.clip((0.98 - r) / 0.15, 0, 1)
    light = np.clip(0.72 + (q - 0.5) * 0.9 - y * 0.28, 0.25, 1)      # lit from above
    return np.dstack([light] * 3 + [m])
flash = np.clip(1.15 - r / (0.42 + 0.5 * np.abs(np.cos(a * 2.5 + 0.4)) ** 3), 0, 1) ** 1.3
glow = np.clip(1 - r, 0, 1) ** 2.2
ring = np.exp(-((r - 0.8) / 0.06) ** 2)
def white(m): return np.dstack([np.ones_like(m)] * 3 + [m])
rows = [np.hstack([puff(1), puff(2), puff(5)]), np.hstack([white(flash), white(glow), white(ring)])]
sheet = np.vstack(rows)
Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8), 'RGBA').resize((768, 512)).save(os.path.join(OUT, 'Puffs.png'))

c1, c2 = tile(512, 1.7, 21), tile(512, 1.25, 22)
Image.fromarray((np.dstack([c1, c2, tile(512, 0.8, 23)]) * 255).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'Clouds.png'))
