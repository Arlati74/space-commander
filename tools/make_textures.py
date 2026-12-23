"""Makes the tiling surface textures for the realistic style. Needs numpy and Pillow.

Each picture packs everything one surface needs:
red and green = surface direction (normal), blue = light or dark tone, alpha = height.

    python3 tools/make_textures.py art/surfaces
"""
import os
import sys

import numpy as np
from PIL import Image

SIZE = 2048
rng = np.random.default_rng(7)


def norm(a, low=0.5, high=99.5):
    lo, hi = np.percentile(a[::4, ::4], [low, high])
    return np.clip((a - lo) / (hi - lo), 0, 1).astype(np.float32)


def fbm(power=2.0, low=2, high=600, stretch=(1.0, 1.0), size=SIZE):
    """Noise that tiles, shaped directly in frequencies (cycles per picture)."""
    fy = np.fft.fftfreq(size, 1 / size)[:, None] * stretch[1]
    fx = np.fft.rfftfreq(size, 1 / size)[None, :] * stretch[0]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1
    amount = f ** (-power) * (f >= low) * np.exp(-((f / high) ** 2))
    amount[0, 0] = 0
    spectrum = amount * np.exp(2j * np.pi * rng.random(f.shape))
    return norm(np.fft.irfft2(spectrum, s=(size, size)))


def warp(a, dx, dy):
    """Moves pixels by dx, dy, wrapping around."""
    n = a.shape[0]
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x = x + dx
    y = y + dy
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    u = x - x0
    v = y - y0
    at = lambda i, j: a[j % n, i % n]
    return ((at(x0, y0) * (1 - u) + at(x0 + 1, y0) * u) * (1 - v) + (at(x0, y0 + 1) * (1 - u) + at(x0 + 1, y0 + 1) * u) * v).astype(np.float32)


def cells(count, size=SIZE, jitter=1.0):
    """Distance to the nearest and second nearest point, and a number per cell."""
    points = rng.random((count, count, 3), dtype=np.float32)
    grid = np.arange(size, dtype=np.float32) * count / size
    x, y = np.meshgrid(grid, grid)
    cx = x.astype(np.int32)
    cy = y.astype(np.int32)
    first = np.full((size, size), 9, np.float32)
    second = first.copy()
    who = np.zeros((size, size), np.float32)
    for j in (-1, 0, 1):
        for i in (-1, 0, 1):
            p = points[(cy + j) % count, (cx + i) % count]
            d = np.hypot(cx + i + 0.5 + (p[..., 0] - 0.5) * jitter - x, cy + j + 0.5 + (p[..., 1] - 0.5) * jitter - y)
            closer = d < first
            second = np.where(closer, first, np.minimum(second, d))
            who = np.where(closer, p[..., 2], who)
            first = np.where(closer, d, first)
    return first, second, who


def save(folder, name, height, tone, strength):
    """`strength`: how steep the full height range looks across the picture."""
    k = strength * height.shape[0] / 2048
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * k
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * k
    z = 1 / np.sqrt(dx * dx + dy * dy + 1)
    out = np.stack([0.5 - 0.5 * dx * z, 0.5 - 0.5 * dy * z, np.clip(tone, 0, 1), np.clip(height, 0, 1)], -1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(folder, name + ".png"))
    print(name, "tone %.2f" % tone.mean())


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def main(folder):
    os.makedirs(folder, exist_ok=True)
    wx = (fbm(2.2, 2, 60) - 0.5) * 260
    wy = (fbm(2.2, 2, 60) - 0.5) * 260
    grain = fbm(0.7, 90, 900)
    soft = fbm(2.0, 2, 200)

    # Rock: worn layers, broken by cracks into blocks
    layers = warp(fbm(1.5, 3, 500, (4.0, 0.7)), wx * 0.35, wy * 0.8)
    ridge = 1 - np.abs(warp(fbm(1.9, 3, 500), wx, wy) * 2 - 1)
    a, b, who = cells(9)
    a, b, who = [warp(q, wx * 0.9, wy * 0.9) for q in (a, b, who)]
    crack = smooth(b - a, 0.0, 0.10)
    a2, b2, who2 = cells(31)
    small = smooth(warp(b2 - a2, wx * 0.5, wy * 0.5), 0.0, 0.16)
    height = norm(layers * 0.55 + ridge * 0.35 + who * 0.22 + soft * 0.4, 0.02, 99.98) * (0.45 + 0.55 * crack) * (0.86 + 0.14 * small) + grain * 0.035
    save(folder, "rock", norm(height, 0.02, 99.98), norm(height * 0.55 + layers * 0.35 + grain * 0.22) * 0.8 + 0.1 * crack, 34)

    # Ground: soil with stones pressed into it
    stones = np.zeros_like(soft)
    shade = np.zeros_like(soft)
    for count, share, tall in ((26, 0.30, 1.0), (58, 0.40, 0.62), (130, 0.55, 0.34)):
        a, b, who = cells(count)
        a = warp(a, wx * 0.08, wy * 0.08)
        bump = np.sqrt(np.clip(1 - (a / (0.24 + who * 0.22)) ** 2, 0, 1)) * (who < share) * tall
        shade = np.where(bump > stones, who / share, shade)
        stones = np.maximum(stones, bump)
    soil = fbm(1.4, 4, 700)
    save(folder, "ground", norm(stones * 0.55 + soil * 0.5, 0.02, 99.98), np.clip(0.30 + soil * 0.35 + (stones > 0.04) * (shade - 0.35) * 0.35 + grain * 0.12, 0, 1), 22)

    # Sand: wind ripples that fork and fade
    y = np.mgrid[0:SIZE, 0:SIZE][0].astype(np.float32) / SIZE
    bend = fbm(2.6, 2, 30) * 5.5 + fbm(2.2, 3, 60) * 1.4
    wave = 0.5 + 0.5 * np.sin(2 * np.pi * (y * 30 + bend))
    ripple = wave ** 1.6 * (0.25 + 0.75 * smooth(soft, 0.25, 0.7))
    dune = fbm(2.4, 2, 40)
    save(folder, "sand", norm(ripple * 0.42 + dune * 0.6 + grain * 0.05, 0.01, 99.99), np.clip(0.34 + ripple * 0.16 + dune * 0.28 + (grain - 0.5) * 0.30, 0, 1), 15)

    # Grass: short blades leaning every way, in clumps with bare spots
    blades = np.maximum(warp(fbm(0.6, 60, 700, (2.6, 0.55)), wx * 0.6, wy * 0.2), warp(fbm(0.6, 60, 700, (0.55, 2.6)), wx * 0.2, wy * 0.6))
    a, b, who = cells(40)
    clump = np.clip(1 - warp(a, wx * 0.25, wy * 0.25) * 1.15, 0, 1) * (0.55 + 0.45 * who)
    height = norm(norm(blades) * 0.55 + clump * 0.6 + soft * 0.5)
    save(folder, "grass", height, np.clip(0.12 + height * 0.62 + (norm(blades) - 0.5) * 0.34, 0, 1), 26)

    # Snow: soft drifts with a fine crust
    drift = warp(fbm(2.3, 2, 120, (1.0, 2.2)), wx * 0.5, wy * 0.5)
    sparkle = smooth(grain, 0.86, 1.0)
    save(folder, "snow", norm(drift + grain * 0.045), np.clip(0.60 + drift * 0.25 + sparkle * 0.4, 0, 1), 11)

    # Ice: clear and dark, crossed by white cracks
    lines = np.zeros_like(soft)
    for count, wide, strong in ((5, 0.018, 1.0), (13, 0.022, 0.6), (34, 0.03, 0.3)):
        a, b, who = cells(count)
        lines = np.maximum(lines, (1 - smooth(warp(b - a, wx * 0.8, wy * 0.8), 0.0, wide + 0.05 * strong)) * strong)
    frost = smooth(fbm(1.8, 3, 400), 0.5, 0.95)
    save(folder, "ice", norm(soft * 0.35 + frost * 0.12 - lines * 0.22 + grain * 0.02), np.clip(0.18 + soft * 0.22 + lines * 0.55 + frost * 0.38, 0, 1), 9)

    # Crust: cooled lava in plates. Low places are the cracks that glow.
    a, b, who = cells(11)
    edge = smooth(warp(b - a, wx * 0.7, wy * 0.7), 0.01, 0.30)
    a, b, who2 = cells(37)
    fine = smooth(warp(b - a, wx * 0.5, wy * 0.5), 0.0, 0.22)
    rope = fbm(1.6, 6, 500)
    height = np.clip(edge * (0.55 + 0.25 * fine + 0.2 * rope), 0, 1)
    save(folder, "crust", height, np.clip(0.12 + rope * 0.35 * edge + grain * 0.12, 0, 1), 24)

    # Hull: metal plates with seams, rivets, scratches and grime
    seam = np.ones((SIZE, SIZE), np.float32)
    plate = np.zeros((SIZE, SIZE), np.float32)
    dots = np.zeros((SIZE, SIZE), np.float32)

    def cut(x0, y0, w, h, depth):
        if depth == 0 or (depth < 4 and rng.random() < 0.18) or min(w, h) < 150:
            plate[y0:y0 + h, x0:x0 + w] = rng.random()
            for q in range(4):
                wide = 5 - q
                level = q / 4.0
                seam[y0 + q, x0:x0 + w] = np.minimum(seam[y0 + q, x0:x0 + w], level)
                seam[y0 + h - 1 - q, x0:x0 + w] = np.minimum(seam[y0 + h - 1 - q, x0:x0 + w], level)
                seam[y0:y0 + h, x0 + q] = np.minimum(seam[y0:y0 + h, x0 + q], level)
                seam[y0:y0 + h, x0 + w - 1 - q] = np.minimum(seam[y0:y0 + h, x0 + w - 1 - q], level)
            if rng.random() < 0.75:
                for px in range(x0 + 18, x0 + w - 12, 44):
                    for py in (y0 + 18, y0 + h - 18):
                        rivet(px, py)
                for py in range(y0 + 62, y0 + h - 50, 44):
                    for px in (x0 + 18, x0 + w - 18):
                        rivet(px, py)
            return
        part = rng.choice([0.33, 0.5, 0.5, 0.62])
        if w > h * rng.uniform(0.7, 1.4):
            c = int(w * part)
            cut(x0, y0, c, h, depth - 1)
            cut(x0 + c, y0, w - c, h, depth - 1)
        else:
            c = int(h * part)
            cut(x0, y0, w, c, depth - 1)
            cut(x0, y0 + c, w, h - c, depth - 1)

    ball = np.hypot(*np.mgrid[-5:6, -5:6]).astype(np.float32)
    ball = np.sqrt(np.clip(1 - (ball / 5.2) ** 2, 0, 1))

    def rivet(px, py):
        dots[py - 5:py + 6, px - 5:px + 6] = np.maximum(dots[py - 5:py + 6, px - 5:px + 6], ball)

    cut(0, 0, SIZE, SIZE, 6)
    scratch = smooth(warp(fbm(0.5, 40, 900, (0.12, 5.0)), wx * 0.1, wy * 0.1), 0.86, 1.0) * smooth(soft, 0.4, 0.8)
    grime = fbm(1.7, 3, 300)
    near_seam = 1 - np.clip(sum(np.roll(seam, s, ax) for ax in (0, 1) for s in (-14, -7, 0, 7, 14)) / 10, 0, 1)
    save(folder, "hull", np.clip(0.4 + seam * 0.4 + plate * 0.05 + dots * 0.14 - scratch * 0.03 + grain * 0.012, 0, 1),
         np.clip(0.52 + (plate - 0.5) * 0.20 + (grime - 0.5) * 0.30 + scratch * 0.35 - (1 - seam) * 0.45 - near_seam * 0.5 + dots * 0.08, 0, 1), 12)

    # Four plain noises: clouds, large patches of colour, planets
    out = np.stack([fbm(1.75, 2, 400, size=1024), fbm(2.1, 2, 200, size=1024), 1 - np.abs(fbm(1.8, 2, 300, size=1024) * 2 - 1), fbm(1.2, 8, 500, size=1024)], -1)
    Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(os.path.join(folder, "noise.png"))


main(sys.argv[1])
