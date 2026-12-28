"""Makes every sound in the game from scratch: python tools/build_sounds.py   (needs numpy and scipy)"""
import os
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, sosfiltfilt

R = 32000
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
rng = np.random.default_rng(7)

def T(s): return np.arange(int(s * R)) / R
def noise(s): return rng.standard_normal(int(s * R))
def low(x, f, n=2): return sosfilt(butter(n, min(f, R * 0.49) / (R / 2), 'low', output='sos'), x)
def high(x, f, n=2): return sosfilt(butter(n, f / (R / 2), 'high', output='sos'), x)
def band(x, a, b, n=2): return sosfilt(butter(n, [a / (R / 2), min(b, R * 0.49) / (R / 2)], 'band', output='sos'), x)
def decay(s, k): return np.exp(-T(s) * k)
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / R)
def add(a, b, at=0.0, k=1.0):
    i = int(at * R); n = max(len(a), i + len(b)); out = np.zeros(n); out[:len(a)] += a; out[i:i + len(b)] += b * k; return out
def mix(*parts):
    out = np.zeros(1)
    for p in parts: out = add(out, *p) if isinstance(p, tuple) else add(out, p)
    return out
def modes(freqs, s, k, amps=None):
    """Something hard being struck: a few ringing tones."""
    t = T(s); return sum((amps[i] if amps else 1 / (i + 1)) * np.sin(2 * np.pi * f * t + i) * np.exp(-t * k * (1 + i * 0.35)) for i, f in enumerate(freqs))
def field(x, size=1.0, wet=0.35, tone=1800):
    """Open-air echo off trees and trench walls."""
    n = int(R * 1.1 * size); tail = low(rng.standard_normal(n), tone) * np.exp(-np.arange(n) / R * 5.5 / size)
    tail[:int(R * 0.012)] = 0
    wetted = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(tail, len(x) + n), len(x) + n)
    wetted /= np.abs(wetted).max() + 1e-9
    for d, g in ((0.09, 0.3), (0.17, 0.2), (0.31, 0.12)):
        wetted = add(wetted, low(x, 1200), d * size, g)
    return add(x, wetted, 0, wet)
def save(name, x, peak=0.9, loop=False):
    if not loop:
        fade = min(len(x) // 4, int(0.02 * R)); x = x.copy(); x[-fade:] *= np.linspace(1, 0, fade)
    x = x - x.mean() if len(x) > R else x
    x = x / (np.abs(x).max() + 1e-9) * peak
    wavfile.write(os.path.join(OUT, name + '.wav'), R, (x * 32767).astype(np.int16))
def seamless(x, s):
    """Folds the end over the start so it can loop."""
    n = int(s * R); k = np.linspace(0, 1, n); body = x[:-n].copy(); body[:n] = body[:n] * np.sqrt(k) + x[-n:] * np.sqrt(1 - k); return body

# --- Guns: a sharp crack, a chest thump, the action cycling, and the field answering.
def shot(crack, thump, pitch, body, length, action=(), echo=1.0, drive=2.2):
    t = T(length)
    c = high(noise(0.03), 2500) * decay(0.03, 160) * crack
    b = low(noise(length), body) * np.exp(-t * 26) * 1.6 + low(noise(length), body * 0.35) * np.exp(-t * 11) * 0.9
    p = sweep(pitch * (0.35 + 0.65 * np.exp(-t * 22))) * np.exp(-t * 17) * thump
    x = np.tanh(mix(c, b, p) * drive) / np.tanh(drive)
    x = field(x, echo)
    for f, at, k in action: x = add(x, modes(f, 0.07, 70), at, k)
    return x
for v in range(3):
    j = 1 + 0.06 * (v - 1)
    save(f'pistol_{v}', shot(1.0, 1.0, 210 * j, 3800 * j, 0.3, [((2900, 4100, 5300), 0.045, 0.12)], 0.7))
    save(f'ar_{v}', shot(1.3, 0.9, 165 * j, 5200 * j, 0.24, [((2300, 3700, 4900), 0.035, 0.12)], 0.8))
    save(f'smg_{v}', shot(0.8, 0.7, 240 * j, 3000 * j, 0.17, [((1900, 3300), 0.03, 0.18)], 0.5))
    save(f'mg_{v}', shot(1.0, 1.3, 130 * j, 3400 * j, 0.26, [((1500, 2600, 3900), 0.04, 0.16)], 0.9))
save('shotgun_0', shot(1.0, 1.9, 120, 2600, 0.5, (), 1.1, 3.0))
save('shotgun_1', shot(1.0, 1.9, 112, 2400, 0.5, (), 1.1, 3.0))
save('sniper_0', shot(1.9, 1.7, 140, 6500, 0.5, (), 1.7, 3.2))
save('sniper_1', shot(1.9, 1.7, 132, 6100, 0.5, (), 1.7, 3.2))
t = T(1.1)
save('rpg_0', field(np.tanh(mix(shot(0.7, 1.6, 95, 1700, 0.3), (band(noise(1.1), 300, 2600) * np.exp(-t * 3.4) * np.minimum(1, t * 30), 0.02, 0.9)) * 1.6), 1.0))

# --- Explosions
def boom(length, deep, dust):
    t = T(length)
    x = sweep(deep * (0.4 + 1.8 * np.exp(-t * 14))) * np.exp(-t * 3.6) * 1.5
    # A headset's little speakers can't do real bass, so most of the weight sits a little higher.
    x += low(noise(length), 1500) * np.exp(-t * 5) * 2.6 + band(noise(length), 110, 420) * np.exp(-t * 2.2) * 3.2
    x = add(x, high(noise(0.05), 1500) * decay(0.05, 90), 0, 1.2)
    for _ in range(dust):     # clods coming back down
        at = rng.uniform(0.25, length * 0.8); g = low(noise(0.06), rng.uniform(500, 2500)) * decay(0.06, 70)
        x = add(x, g, at, rng.uniform(0.1, 0.35) * np.exp(-at))
    return high(field(np.tanh(x * 1.7), 1.6, 0.4, 1300), 45)
for v in range(3): save(f'boom_{v}', boom(2.0, 52 + 5 * v, 34))
for v in range(3): save(f'far_boom_{v}', band(boom(2.4, 58 + 4 * v, 6), 70, 420), 0.8)
t = T(1.9); f = 1900 * np.exp(-t * 0.75) + 120
save('incoming', (sweep(f) * 0.55 + band(noise(1.9), 500, 2500) * 0.5) * np.minimum(1, t * 1.4) ** 2)

# --- Bullets passing and landing
for v in range(4):
    s = 0.16 + 0.03 * v; t = T(s); c = s * 0.35
    env = np.exp(-((t - c) / 0.028) ** 2)
    save(f'whiz_{v}', add(band(noise(s), 1800 - v * 200, 6500) * env, high(noise(0.012), 3000) * decay(0.012, 300), c, 2.2), 0.8)
for v in range(3):
    s = 0.55; t = T(s); f = (2900 - 350 * v) * np.exp(-t * (1.6 + 0.4 * v)) * (1 + 0.012 * np.sin(2 * np.pi * 38 * t))
    save(f'ricochet_{v}', add(sweep(f) * np.exp(-t * 7), high(noise(0.02), 3000) * decay(0.02, 200), 0, 1.0), 0.6)
for v in range(3):
    save(f'dirt_{v}', mix(low(noise(0.16), 700 + 120 * v) * decay(0.16, 40) * 2, (band(noise(0.22), 1200, 5200) * decay(0.22, 24) * 0.45, 0.008)), 0.7)
    save(f'wood_{v}', mix(modes((310 + 40 * v, 640, 1130, 1720), 0.18, 45), high(noise(0.02), 1500) * decay(0.02, 200) * 0.7), 0.7)
    wet = band(noise(0.26), 250, 1700) * decay(0.26, 17) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * (31 + 6 * v) * T(0.26) + v)))
    save(f'flesh_{v}', mix(low(noise(0.12), 240) * decay(0.12, 28) * 3, (low(wet, 1500) * 1.3, 0.01)), 0.8)
    save(f'splat_{v}', mix(low(noise(0.2), 300) * decay(0.2, 18) * 3, *[(band(noise(0.05), 300, 2200) * decay(0.05, 60), rng.uniform(0.02, 0.45), rng.uniform(0.3, 0.9)) for _ in range(14)]), 0.8)
    save(f'metal_{v}', modes((820 + 90 * v, 1710, 2630, 3970), 0.5, 11) + np.pad(high(noise(0.01), 2000), (0, int(0.5 * R) - int(0.01 * R))) * 0.6, 0.6)

# --- Handling
def clack(freqs, thud, k=60): return mix(modes(freqs, 0.11, k), low(noise(0.05), thud) * decay(0.05, 80) * 1.4, high(noise(0.008), 2500) * decay(0.008, 400) * 0.6)
save('mag_out', mix(clack((1500, 2700, 4300), 900), (band(noise(0.09), 1500, 6000) * decay(0.09, 30) * 0.35, 0.03)), 0.7)
save('mag_in', mix(band(noise(0.07), 1200, 5000) * np.linspace(0, 1, int(0.07 * R)) * 0.4, (clack((900, 1900, 3100), 600), 0.065, 1.3)), 0.8)
save('slide_back', mix(band(noise(0.08), 1500, 7000) * 0.35 * np.linspace(0.3, 1, int(0.08 * R)), (clack((1800, 3200, 5200), 1100), 0.07)), 0.7)
save('slide_home', mix(band(noise(0.04), 1500, 7000) * 0.3, (clack((1200, 2400, 3800, 5600), 700, 45), 0.03, 1.5)), 0.85)
save('pump_back', mix(band(noise(0.1), 700, 4200) * 0.5, (clack((700, 1500, 2600), 500), 0.09, 1.4)), 0.8)
save('pump_home', mix(band(noise(0.08), 900, 4800) * 0.5, (clack((850, 1800, 3100), 550), 0.07, 1.6)), 0.85)
save('dry', clack((2600, 4100), 1500, 110), 0.5)
save('grab', mix(low(noise(0.08), 1400) * decay(0.08, 50), modes((1300, 2500), 0.05, 90) * 0.35), 0.5)
save('pin', mix(modes((3400, 5200, 7100), 0.25, 22), (clack((2400, 3900), 900), 0.05, 0.7)), 0.5)
save('thud', mix(low(noise(0.12), 380) * decay(0.12, 30) * 3, clack((700, 1700), 500) * 0.5), 0.7)
save('casing', mix(*[(modes((4700 + 130 * i, 6900, 9400), 0.12, 45), a, g) for i, (a, g) in enumerate(((0, 1), (0.11, 0.6), (0.18, 0.4), (0.22, 0.25)))]), 0.4)
save('swing', band(noise(0.3), 350, 1500) * np.exp(-((T(0.3) - 0.13) / 0.06) ** 2), 0.6)
for v in range(4):
    save(f'slap_{v}', mix(low(noise(0.09), 520 + 60 * v) * decay(0.09, 48) * 2.4, (band(noise(0.07), 900, 3600) * decay(0.07, 70) * 0.5, 0.003)), 0.75)
    save(f'knock_{v}', mix(modes((190 + 22 * v, 410, 760), 0.13, 42), low(noise(0.05), 900) * decay(0.05, 80)), 0.7)

# --- Monkeys: a rough voice pushed through a mouth that opens and closes.
def voice(pitch, mouth, breath=0.15, rough=0.0, drive=1.5):
    n = len(pitch); wob = 1 + rough * low(rng.standard_normal(n), 90) * 6
    ph = np.cumsum(pitch * wob) / R
    src = 2 * (ph % 1) - 1 + breath * rng.standard_normal(n)
    if rough: src *= 1 + rough * 2.5 * np.sin(2 * np.pi * np.cumsum(pitch * 0.5) / R)
    out = np.zeros(n); step = 256; win = np.hanning(step * 2)
    pad = np.concatenate([np.zeros(step), src, np.zeros(step * 2)]); res = np.zeros(len(pad))
    fr = np.fft.rfftfreq(step * 2, 1 / R)
    for i in range(0, len(pad) - step * 2, step):
        k = min(i / n, 1.0); shape = np.zeros(len(fr)) + 0.02
        for a, b, w, g in mouth: shape += g / (1 + ((fr - (a + (b - a) * k)) / w) ** 2)
        res[i:i + step * 2] += np.fft.irfft(np.fft.rfft(pad[i:i + step * 2] * np.sqrt(win)) * shape) * np.sqrt(win)
    return np.tanh(res[step:step + n] / (np.abs(res).max() + 1e-9) * drive)
def arch(s, up=0.15, down=0.3): t = T(s) / s; return np.minimum(1, t / up) * np.minimum(1, (1 - t) / down)
OO = [(330, 420, 90, 1.0), (820, 760, 120, 0.4), (2400, 2400, 250, 0.08)]
AA = [(780, 860, 140, 1.0), (1250, 1350, 180, 0.7), (2700, 2700, 300, 0.25)]
EE = [(420, 700, 120, 1.0), (2100, 1700, 250, 0.7), (3100, 3000, 300, 0.35)]
def hoo(f, s): t = T(s) / s; return voice(f * (0.85 + 0.3 * np.sin(np.pi * t)), OO, 0.25, 0.02) * arch(s)
def aah(f, s, r=0.12): t = T(s) / s; return voice(f * (0.8 + 0.45 * np.sin(np.pi * t ** 0.7)), AA, 0.25, r, 2.2) * arch(s, 0.08, 0.4)
for v in range(4):      # pant-hoots, building up
    f = 255 + 28 * v; x = np.zeros(1); at = 0.0
    for i in range(3 + v % 2): x = add(x, hoo(f * (1 + 0.09 * i), 0.17), at, 0.6 + 0.12 * i); at += 0.23 - 0.012 * i
    save(f'hoot_{v}', x, 0.8)
for v in range(3):      # going over the top
    f = 330 + 45 * v; x = np.zeros(1); at = 0.0
    for i in range(4): x = add(x, aah(f * (1 + 0.12 * i), 0.24), at); at += 0.25
    save(f'charge_{v}', add(x, aah(f * 1.7, 0.8, 0.2), at), 0.85)
for v in range(4): save(f'hurt_{v}', aah(290 + 60 * v, 0.2 + 0.03 * v, 0.2), 0.8)
for v in range(4):
    s = 0.75 + 0.12 * v; t = T(s) / s
    save(f'scream_{v}', voice((760 + 90 * v) * (0.6 + 0.7 * np.exp(-((t - 0.18) / 0.2) ** 2)) * (1 - 0.45 * t), EE if v % 2 else AA, 0.3, 0.28, 2.8) * arch(s, 0.05, 0.55), 0.85)
for v in range(3): save(f'laugh_{v}', mix(*[(aah(420 - 26 * i + 40 * v, 0.11), i * 0.15, 1 - i * 0.1) for i in range(5)]), 0.75)

# --- Calls and signals
t = T(1.1); save('whistle', (np.sin(2 * np.pi * 2350 * t + 4.1 * np.sin(2 * np.pi * 32 * t)) + 0.35 * band(noise(1.1), 1900, 3000)) * np.minimum(1, t * 25) * np.minimum(1, (1.1 - t) * 9), 0.7)
def horn(f, s):
    t = T(s); env = np.minimum(1, t / 0.025) * np.minimum(1, (s - t) / 0.05); x = 0
    for k in range(1, 12): x = x + np.sin(2 * np.pi * f * k * t * (1 + 0.002 * np.sin(2 * np.pi * 5.5 * t))) * np.exp(-abs(k - 2.5) * 0.42) * np.minimum(1, t / (0.012 * k))
    return x * env
C, E_, G, G_, C_ = 523.25, 659.26, 392.0, 783.99, 1046.5
def tune(notes):
    x = np.zeros(1); at = 0
    for f, s in notes:
        if f: x = add(x, horn(f, s * 0.95), at)
        at += s
    return field(low(x, 5200), 1.3, 0.3, 2500)
save('bugle_start', tune([(G, .13), (C, .13), (E_, .13), (G_, .3), (E_, .13), (G_, .8)]), 0.7)
save('bugle_win', tune([(C, .16), (C, .16), (C, .16), (E_, .42), (C, .16), (E_, .16), (G_, .42), (E_, .16), (G_, .16), (C_, 1.0)]), 0.7)
save('bugle_lose', tune([(G, .5), (G, .25), (C, 1.0), (G, .35), (C, .2), (E_ * 0.944, 1.3)]), 0.7)
save('ui_over', modes((880,), 0.05, 90), 0.3)
save('ui_click', mix(modes((660, 1320), 0.09, 45), (modes((990, 1980), 0.1, 45), 0.045)), 0.45)
save('hit', mix(modes((1500, 3100), 0.05, 95), high(noise(0.01), 3000) * decay(0.01, 300) * 0.5), 0.6)
save('hit_head', mix(modes((2093, 3136, 4186), 0.4, 13), high(noise(0.01), 3000) * decay(0.01, 300)), 0.6)
save('kill', mix(modes((784, 1568), 0.12, 30), (modes((1175, 2350), 0.3, 14), 0.08)), 0.6)
save('streak', mix(*[(modes((f, f * 2, f * 3), 0.4, 11), i * 0.09) for i, f in enumerate((523, 659, 784, 1047))]), 0.65)
save('capture', mix(*[(modes((f, f * 2), 0.5, 9), i * 0.13) for i, f in enumerate((392, 523, 784))]), 0.65)
save('lost', mix(*[(modes((f, f * 2), 0.5, 9), i * 0.15) for i, f in enumerate((494, 392, 294))]), 0.65)
save('munch', mix(*[(band(noise(0.07), 500, 2600) * decay(0.07, 40), i * 0.17, 1 - 0.15 * i) for i in range(4)]), 0.6)
beat = lambda k: sweep(62 * np.exp(-T(0.16) * 5) + 28) * decay(0.16, 18) * k
save('heart', mix((beat(1), 0.0), (beat(0.7), 0.19), (np.zeros(10), 0.8)), 0.9)
t = T(3.0); save('ring', (np.sin(2 * np.pi * 3650 * t) + 0.5 * np.sin(2 * np.pi * 5210 * t)) * np.exp(-t * 1.6) * np.minimum(1, t * 12), 0.4)

# --- Loops
def wander(s, f): return sosfiltfilt(butter(2, f / (R / 2), 'low', output='sos'), rng.standard_normal(int(s * R)))
def even(x): return x / (np.abs(x).max() + 1e-9)
g = 0.55 + 0.45 * even(wander(14, 0.3)); w = low(noise(14), 420) * g + band(noise(14), 500, 1100) * 0.22 * g ** 3
save('wind', seamless(w, 2.0), 0.5, True)
x = np.zeros(int(22 * R))
for _ in range(16): x = add(x, band(boom(1.6, rng.uniform(55, 70), 0), 80, rng.uniform(260, 600)), rng.uniform(0, 19), rng.uniform(0.15, 1.0))[:int(22 * R)]
for _ in range(9):      # someone else's machine gun, a long way off
    at = rng.uniform(0, 19); gap = rng.uniform(0.09, 0.14)
    for i in range(rng.integers(4, 14)): x = add(x, band(noise(0.09), 250, 1100) * decay(0.09, 40), at + i * gap, 0.3)[:int(22 * R)]
save('front', seamless(x, 2.0), 0.7, True)
x = band(noise(9), 900, 7500) * 0.35 + low(noise(9), 500) * 0.25
for _ in range(900): x = add(x, band(noise(0.012), 1500, 7000) * decay(0.012, 280), rng.uniform(0, 8.9), rng.uniform(0.2, 1.3))[:int(9 * R)]
save('rain', seamless(x, 1.0), 0.5, True)
x = np.zeros(int(10 * R)); t = T(10)
for f, r_, k in ((4300, 14, .5), (4950, 17, .35), (3900, 11, .4)): x += np.sin(2 * np.pi * f * t) * (np.sin(2 * np.pi * r_ * t) > 0.2) * (np.sin(2 * np.pi * (0.35 + k / 3) * t + f) > 0) * k
save('night', seamless(low(x, 5200), 1.0), 0.22, True)
for v in range(2):
    s = 4.5; t = T(s); x = low(noise(s), 160 + 60 * v) * (0.4 + 0.6 * np.abs(even(wander(s, 5)))) * np.exp(-t * 0.8) * np.minimum(1, t * 8)
    save(f'thunder_{v}', field(np.tanh(add(x, band(noise(0.4), 200, 3000) * decay(0.4, 9), 0.02, 0.5) * 2), 2.0), 0.9)
print(len(os.listdir(OUT)), 'files')

# --- Insides. At the end, so the random numbers behind every sound above stay the same.
for v in range(3):
    t = T(0.22); bubbles = np.zeros(len(t))
    for _ in range(9):
        a = rng.uniform(0.0, 0.14); f = rng.uniform(260, 900); g = T(0.05)
        bubbles = add(bubbles, np.sin(2 * np.pi * (f + 2600 * g) * g) * np.exp(-g * 90), a, rng.uniform(0.2, 0.6))
    save(f'squish_{v}', mix(low(noise(0.12), 420 + 60 * v) * decay(0.12, 34) * 2.6, (band(noise(0.2), 350, 1900) * decay(0.2, 22) * 0.7, 0.01), (bubbles[:len(t)], 0.0, 0.8)), 0.7)
    snap = mix(*[(high(noise(0.012), 900) * decay(0.012, 320), a, k) for a, k in ((0.0, 1.3), (0.018 + 0.004 * v, 0.9), (0.034, 0.6), (0.055, 0.35))])
    save(f'crack_{v}', mix(snap, (modes((520 + 60 * v, 1240, 2300), 0.09, 60), 0.0, 0.7), (low(noise(0.1), 500) * decay(0.1, 40) * 1.6, 0.01), (band(noise(0.16), 300, 1700) * decay(0.16, 26) * 0.6, 0.03)), 0.8)
