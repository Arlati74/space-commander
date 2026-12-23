"""Makes the textures in art/. Run: python3 tools/make_art.py (needs numpy, Pillow)."""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")
RNG = np.random.default_rng(2026)
RAMPS = [
    "05070f 0a0f1e 111a30 1a2946 263c60 38557d 53769b 7a9cb8 a6c1d2 cfe0e8 f2f9fb",  # ice
    "0b0d12 171b22 262c35 3a424d 56606c 7a8590 a3adb5",  # steel
    "10101f 1d1a38 302653 4a3672 6d4d92 9a70b0",  # nebula violet
    "04161c 07303a 0d5560 17858a 3bbdb5 8ff0dc",  # teal
    "2a0f0a 5a1d0f 963314 d9561b ff8a2b ffc05c fff0b0",  # orange
    "2b2622 4a4139 73675a 9f917f",  # rock
]
PALETTE = np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for r in RAMPS for c in r.split()], float)


def noise3(p, seed):
    """Value noise at an (..., 3) array of points."""
    table = np.random.default_rng(seed).random((32, 32, 32))
    i = np.floor(p).astype(int)
    f = p - i
    f = f * f * (3 - 2 * f)
    total = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (np.where(dx, f[..., 0], 1 - f[..., 0]) * np.where(dy, f[..., 1], 1 - f[..., 1])
                     * np.where(dz, f[..., 2], 1 - f[..., 2]))
                total = total + w * table[(i[..., 0] + dx) % 32, (i[..., 1] + dy) % 32, (i[..., 2] + dz) % 32]
    return total


def fbm(p, seed, octaves=5):
    return sum(noise3(p * 2 ** o + 17 * o, seed + o) / 2 ** o for o in range(octaves)) / (2 - 2 ** (1 - octaves))


def sphere(w, h):
    lon = (np.arange(w) + .5) / w * 2 * np.pi
    lat = (.5 - (np.arange(h) + .5) / h) * np.pi
    lon, lat = np.meshgrid(lon, lat)
    return np.stack([np.cos(lat) * np.cos(lon), np.sin(lat), np.cos(lat) * np.sin(lon)], -1)


def ramp(t, colours):
    c = np.array([[int(x[i:i + 2], 16) for i in (0, 2, 4)] for x in colours.split()], float)
    x = np.clip(t, 0, 1) * (len(c) - 1)
    return np.stack([np.interp(x, range(len(c)), c[:, k]) for k in range(3)], -1)


def save(name, a):
    Image.fromarray(np.clip(np.round(a), 0, 255).astype(np.uint8)).save(os.path.join(OUT, name))


def palette_lut():
    v = np.linspace(0, 255, 32)
    b, g, r = np.meshgrid(v, v, v, indexing="ij")
    rgb = np.stack([r, g, b], -1)
    weight = np.array([.9, 1.2, .8])
    d = (((rgb[..., None, :] - PALETTE) * weight) ** 2).sum(-1)
    near = PALETTE[d.argmin(-1)]  # [b][g][r]
    save("palette_lut.png", np.concatenate(list(near), axis=1))


def nebula():
    d = sphere(2048, 1024)
    warp = np.stack([fbm(d * 2 + 9 * k, 40 + 10 * k, 3) for k in range(3)], -1) - .5
    cloud = fbm(d * 2.2 + warp * 1.8 + 5, 1)
    band = np.exp(-((d @ np.array([.25, .9, .35])) / .42) ** 2)
    glow = np.clip((cloud - .40) * 2.6, 0, 1) * (.25 + .75 * band)
    hue = fbm(d * 1.4 + 20, 80, 3)
    cold = ramp(glow, "05070f 0a1020 0f2036 12404f 1c6470 3a8f94")
    warm = ramp(glow, "05070f 0c0e1e 1d1a38 302653 4a3672 7a5298")
    mix = np.clip((hue - .42) * 6, 0, 1)[..., None]
    dust = np.clip((fbm(d * 5 + 3, 90) - .5) * 5, 0, 1)[..., None] * .55
    save("nebula.png", (cold * mix + warm * (1 - mix)) * (1 - dust) + np.array([5, 7, 15]) * dust)


def planet():
    d = sphere(512, 256)
    t = d * np.array([1.6, 4.5, 1.6])
    land = fbm(t + fbm(d * 3, 200, 3)[..., None] * 1.5, 210)
    cap = np.clip((np.abs(d[..., 1]) - .72) * 5, 0, 1)
    save("planet.png", ramp((land - .25) * 1.7 + cap, "1a2946 263c60 38557d 53769b 7a9cb8 a6c1d2 cfe0e8 f2f9fb"))


def panel():
    """Hull plating: a grey tile that multiplies the paint colour."""
    n = 64
    a = np.full((n, n), 232.)
    def cut(x, y, w, h):
        if w <= 12 or h <= 12 or (w <= 26 and h <= 26 and RNG.random() < .4):
            a[y:y + h, x:x + w] += RNG.integers(-20, 16)
            a[y, x:x + w] = 165
            a[y:y + h, x] = 165
            a[y + 1, x + 1:x + w] += 14
            if min(w, h) > 9:
                for px, py in ((x + 2, y + 2), (x + w - 2, y + h - 2)):
                    a[py, px] = 140
            if RNG.random() < .16 and min(w, h) > 8:
                a[y + 3:y + h - 2:2, x + 3:x + w - 2] = 130
        elif w > h:
            k = int(w * RNG.uniform(.35, .65)); cut(x, y, k, h); cut(x + k, y, w - k, h)
        else:
            k = int(h * RNG.uniform(.35, .65)); cut(x, y, w, k); cut(x, y + k, w, h - k)
    cut(0, 0, n, n)
    save("panel.png", np.repeat(np.clip(a, 0, 255)[..., None], 3, -1))


def rock():
    n = 64
    ang = np.arange(n) / n * 2 * np.pi
    x, y = np.meshgrid(ang, ang)
    p = np.stack([np.cos(x) + 3, np.sin(x) + 3 + np.cos(y), np.sin(y) + 3], -1)  # tiles
    f = fbm(p * 2.1, 300, 4)
    g = np.digitize(f, [.38, .46, .54, .62]) * 24 + 140.
    save("rock.png", np.repeat(g[..., None], 3, -1))


def icon():
    s = 32
    a = np.zeros((s, s, 4)); a[..., :3] = (17, 26, 48); a[..., 3] = 255
    for y in range(s):
        for x in range(s):
            u, v = abs(x - 15.5), y
            if 4 <= v < 27 and u < 1 + (v - 4) * .14: a[y, x, :3] = (207, 224, 232)
            if 12 <= v < 24 and u < 13 and abs(v - (21 - u * .5)) < 2.2: a[y, x, :3] = (122, 156, 184)
            if 9 <= v < 14 and u < 1.6: a[y, x, :3] = (23, 133, 138)
            if 26 <= v < 30 and 1 < u < 4: a[y, x, :3] = (255, 138, 43)
    Image.fromarray(a.astype(np.uint8)).resize((256, 256), Image.NEAREST).save(os.path.join(OUT, "icon.png"))


palette_lut(); nebula(); planet(); panel(); rock(); icon()
