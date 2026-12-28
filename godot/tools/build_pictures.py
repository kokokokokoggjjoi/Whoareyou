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

# --- Blood. Each picture is a height: it shows where the height is over a half. Pools and runs start
# with only their highest part showing, and spread from there.
B = 256
by, bx = np.mgrid[0:B, 0:B] / (B / 2) - 1 + 1 / B
def drop(cx, cy, w, l=None, turn=0.0):
    """A soft blob whose edge (a half) is w across and l along."""
    l = l or w; c, s_ = np.cos(turn), np.sin(turn); dx, dy = bx - cx, by - cy
    return np.exp(-np.log(2) * (((dx * c + dy * s_) / l) ** 2 + ((-dx * s_ + dy * c) / w) ** 2))
def rough(seed, beta=1.3): return np.kron(tile(B, beta, seed), np.ones((1, 1))) - 0.5
def splat(seed, core=0.24, rays=13, spots=26):
    r = np.random.default_rng(seed); h = drop(0, 0, core, core * r.uniform(1, 1.25), r.uniform(0, 3)) * 1.25
    for _ in range(rays):
        t = r.uniform(0, 6.283); far = core * r.uniform(1.0, 1.9)
        h = h + drop(np.cos(t) * far * 0.8, np.sin(t) * far * 0.8, r.uniform(0.03, 0.075), far * r.uniform(0.12, 0.32), t + r.uniform(-0.4, 0.4)) * 0.75
        h = np.maximum(h, drop(np.cos(t) * far * 1.35, np.sin(t) * far * 1.35, r.uniform(0.012, 0.045), r.uniform(0.02, 0.07), t) * 1.1)
    for _ in range(spots):
        t = r.uniform(0, 6.283); far = r.uniform(0.42, 0.9); w = r.uniform(0.006, 0.026)
        h = np.maximum(h, drop(np.cos(t) * far, np.sin(t) * far, w, w * r.uniform(1, 3), t))
    return h + rough(seed) * 0.42 * (h > 0.15)
def spatter(seed):          # thrown along +y
    r = np.random.default_rng(seed); h = drop(0, -0.62, 0.13, 0.2, 1.57)
    for _ in range(60):
        far = r.uniform(0, 1) ** 0.8; wide = 0.1 + far * 0.55; w = r.uniform(0.008, 0.045) * (1.15 - 0.7 * far)
        cx, cy = r.normal(0, 0.45) * wide, -0.6 + far * 1.45
        h = np.maximum(h, drop(cx, cy, w, w * (1.5 + 3 * far), np.arctan2(cy + 1.1, cx * 1.2)))
    return h + rough(seed) * 0.1 * (h > 0.2)
def pool(seed):
    r = np.random.default_rng(seed); t = np.arctan2(by, bx); d = np.hypot(bx, by)
    e = 0.66 + 0.09 * np.sin(2 * t + r.uniform(0, 6)) + 0.06 * np.sin(3 * t + r.uniform(0, 6)) + 0.03 * np.sin(7 * t + r.uniform(0, 6))
    return np.clip(1.0 - 0.5 * d / e, 0, 1) + rough(seed, 1.7) * 0.22 * np.clip(d / 0.3, 0, 1)
def runs(seed):             # down a wall, which is +y
    r = np.random.default_rng(seed); h = splat(seed + 50, 0.15, 9, 12); h = np.clip(np.roll(h, -int(B * 0.3), 0), 0, 1.2); h[-int(B * 0.3):] = 0
    for cx in np.linspace(-0.27, 0.27, 6) + r.uniform(-0.03, 0.03, 6):
        end = r.uniform(-0.1, 0.9) * (1 - abs(cx)); w = r.uniform(0.012, 0.024); wob = cx + 0.012 * np.sin(by * 9 + r.uniform(0, 6))
        down = np.clip((by + 0.6) / (end + 0.6), 0, None)
        lane = np.exp(-np.log(2) * ((bx - wob) / w) ** 2) * np.where(down < 1, 1.25 - 0.55 * down, 0) * (by > -0.65)
        h = np.maximum(h, np.maximum(lane, drop(cx + 0.012 * np.sin(end * 9), end, w * 1.7, w * 2.6, 1.57) * 0.72))
    return h
def smear(seed):
    r = np.random.default_rng(seed); h = np.zeros((B, B))
    for _ in range(26):
        cx = r.normal(0, 0.12); l = r.uniform(0.2, 0.75); h = h + drop(cx, r.uniform(-0.5, 0.0) + l * 0.3, r.uniform(0.01, 0.035), l, 1.57) * r.uniform(0.3, 0.8)
    return np.minimum(h, 1.3) + rough(seed, 0.9) * 0.6 * (h > 0.1)
def hand():                 # the right hand of the ape: a palm, two fingers and a thumb. Fingers point to -y
    h = drop(0.02, 0.3, 0.25, 0.27, 1.57) * 1.1
    for cx, tip in ((-0.14, -0.62), (0.2, -0.6)):
        for k in np.linspace(0, 1, 9): h = np.maximum(h, drop(cx * (0.75 + 0.25 * k), 0.1 + (tip - 0.1) * k, 0.095 - 0.02 * k) * 1.05)
    for k in np.linspace(0, 1, 6): h = np.maximum(h, drop(-0.2 - 0.32 * k, 0.32 - 0.32 * k, 0.09 - 0.02 * k) * 1.05)
    return h + rough(77, 0.95) * 0.75
def specks(seed):
    r = np.random.default_rng(seed); h = np.zeros((B, B))
    for _ in range(46):
        t = r.uniform(0, 6.283); far = 0.85 * r.uniform(0, 1) ** 0.6; w = r.uniform(0.008, 0.034) * (1.2 - far)
        h = np.maximum(h, drop(np.cos(t) * far, np.sin(t) * far, w, w * r.uniform(1, 2), t))
    return h
cells = [splat(101), splat(102, 0.2, 18, 34), splat(103, 0.27, 10, 20), splat(104, 0.16, 22, 40), spatter(111), spatter(112), pool(121), pool(122),
    runs(131), runs(135), smear(141), hand(), specks(151), specks(152), splat(105, 0.12, 9, 50), splat(106, 0.3, 16, 16)]
def cell(h):
    h = np.clip(h, 0, 1) * np.clip((0.985 - np.maximum(abs(bx), abs(by))) / 0.06, 0, 1)
    thick = np.clip((h - 0.47) / 0.4, 0, 1) ** 0.55
    gy, gx = np.gradient(thick * 9.0)
    return np.dstack([np.clip(0.5 - gx * 0.5, 0, 1), np.clip(0.5 - gy * 0.5, 0, 1), thick, h])
sheet = np.vstack([np.hstack([cell(c) for c in cells[i:i + 4]]) for i in range(0, 16, 4)])
Image.fromarray((sheet * 255).astype(np.uint8), 'RGBA').save(os.path.join(OUT, 'Blood.png'))

# Blood in the air: two bursts, a scatter of drops, and one drop that gets stretched along its path.
def burst(seed, strings):
    r = np.random.default_rng(seed); h = drop(0, 0, 0.1, 0.16, r.uniform(0, 3)) * 0.8
    for _ in range(strings):
        t = r.uniform(0, 6.283); far = r.uniform(0.2, 0.9); bend = r.uniform(-0.7, 0.7); w = r.uniform(0.012, 0.03); s = np.zeros((B, B))
        for k in np.linspace(0.05, 1, 14):
            a = t + bend * k * k; s = np.maximum(s, drop(np.cos(a) * far * k, np.sin(a) * far * k, w * (1.7 - k), far * 0.07 + 0.01, a + bend * k) * r.uniform(0.55, 1.05))
        h = np.maximum(h, s) + 0.18 * np.minimum(h, s)
        h = np.maximum(h, drop(np.cos(t + bend) * far * 1.06, np.sin(t + bend) * far * 1.06, r.uniform(0.012, 0.035)))
    for _ in range(strings):
        t = r.uniform(0, 6.283); far = r.uniform(0.3, 0.95); w = r.uniform(0.006, 0.022); h = np.maximum(h, drop(np.cos(t) * far, np.sin(t) * far, w, w * r.uniform(1, 3), t))
    return h + rough(seed, 1.0) * 0.55 * (h > 0.1)
def wet(h):
    h = np.clip(h, 0, 1.3) * np.clip((0.985 - np.hypot(bx, by)) / 0.08, 0, 1); a = np.clip((h - 0.42) / 0.16, 0, 1)
    gy, gx = np.gradient(np.clip(h, 0, 1.1) * 12); lit = np.clip(0.62 + gy * 0.8 + gx * 0.25, 0.3, 1) - 0.25 * np.clip(h - 0.7, 0, 1)
    return np.dstack([lit] * 3 + [a])
air = np.vstack([np.hstack([wet(burst(201, 34)), wet(burst(204, 46))]), np.hstack([wet(specks(210) * 1.1), wet(drop(0, 0, 0.6) * 1.1)])])
Image.fromarray((np.clip(air, 0, 1) * 255).astype(np.uint8), 'RGBA').save(os.path.join(OUT, 'Splash.png'))
