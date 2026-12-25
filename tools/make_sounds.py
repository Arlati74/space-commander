#!/usr/bin/env python3
"""Synthesise the game's sound effects into ../sounds/*.wav (mono, 16-bit, 44.1 kHz),
and the music of the menus into ../sounds/music_*.ogg.

Deterministic: every sound seeds its own generator from SEED and its name.
"""
import os
import subprocess
import sys
import wave
import zlib

import numpy as np

SR = 44100
SEED = 1234
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")


# ---------- building blocks ----------

def rng(name):
    return np.random.default_rng([SEED, zlib.crc32(name.encode())])


def times(dur):
    return np.arange(int(round(dur * SR))) / SR


def shape(x, lo=0.0, hi=20000.0, order=4):
    """Zero-phase band-limit in the frequency domain (periodic, so loop safe)."""
    n = len(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
    if lo > 0:
        r = (f / lo) ** (2 * order)
        g *= np.sqrt(r / (1.0 + r))
    g[0] = 0.0
    return np.fft.irfft(np.fft.rfft(x) * g, n)


def noise(r, n, lo=0.0, hi=20000.0, order=4):
    """Band-limited noise at unit RMS. Built circularly, so it is periodic."""
    x = shape(r.standard_normal(n), lo, hi, order)
    return x / np.sqrt(np.mean(x * x))


def phase(freq):
    """Integrate a per-sample frequency curve."""
    return 2 * np.pi * np.cumsum(freq) / SR


def tone(freq, partials=(1.0,)):
    """Additive oscillator; partials above 9 kHz are dropped to avoid aliasing."""
    freq = np.asarray(freq, float)
    ph = phase(freq)
    y = np.zeros(len(freq))
    for k, a in enumerate(partials, 1):
        y += a * np.sin(k * ph) * (k * freq < 9000)
    return y


def sweep(t, f0, f1, tau):
    return f1 + (f0 - f1) * np.exp(-t / tau)


def env(t, attack, decay):
    """Smooth attack followed by exponential decay."""
    return np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - attack) / decay)


def place(buf, x, at):
    i = int(round(at * SR))
    n = min(len(x), len(buf) - i)
    buf[i:i + n] += x[:n]


def echo(x, delay, gain, repeats=2, hi=4000.0):
    y = x.copy()
    tap = x
    for k in range(1, repeats + 1):
        tap = shape(np.pad(tap, (0, 2048)), 0, hi, 2)[:len(x)]
        d = int(delay * k * SR)
        if d < len(x):
            y[d:] += gain ** k * tap[:len(x) - d]
    return y


def fade(x, fin=0.002, fout=0.012):
    y = x.copy()
    a, b = int(fin * SR), int(fout * SR)
    y[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    y[-b:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(b) / b)
    return y


def finish(x, peak_db=-3.0, loop=False, fin=0.001, fout=0.012):
    if loop:
        x = x - np.mean(x)
    else:
        x = shape(np.pad(x, (4096, 4096)), 18.0, 16000.0, 2)[4096:-4096]
        x = fade(x, fin, min(fout, len(x) / SR / 3))
        # remove residual DC with a window that leaves the end points at zero
        w = np.hanning(len(x))
        x = x - w * (np.sum(x) / np.sum(w))
    return x * (10 ** (peak_db / 20) / np.max(np.abs(x)))


def soft(x, drive):
    """Gentle saturation, on a normalised signal."""
    return np.tanh(drive * x / np.max(np.abs(x))) / np.tanh(drive)


# ---------- loops (every component has a whole number of cycles) ----------

def periodic_sine(t, f, ph=0.0):
    dur = len(t) / SR
    return np.sin(2 * np.pi * (round(f * dur) / dur) * t + ph)


def engine_loop():
    r = rng("engine_loop")
    t = times(2.0)
    n = len(t)
    rumble = noise(r, n, 25, 140, 3) + 0.35 * noise(r, n, 140, 600, 2)
    rumble *= 1 + 0.12 * periodic_sine(t, 3.0) + 0.07 * periodic_sine(t, 7.5, 1.0)
    hum = (periodic_sine(t, 48) + 0.6 * periodic_sine(t, 48.5, 2.0)
           + 0.45 * periodic_sine(t, 96.5, 0.7) + 0.2 * periodic_sine(t, 145, 1.9))
    return finish(0.55 * rumble + 0.55 * hum, loop=True)


def boost_loop():
    r = rng("boost_loop")
    t = times(2.0)
    n = len(t)
    roar = noise(r, n, 180, 1800, 2)
    hiss = noise(r, n, 1800, 5500, 2)
    body = noise(r, n, 60, 250, 3)
    flutter = 1 + 0.18 * noise(r, n, 8, 30, 2)
    whine = periodic_sine(t, 220) + periodic_sine(t, 221.5, 1.3) + 0.5 * periodic_sine(t, 331, 0.4)
    x = (roar + 0.28 * hiss + 0.55 * body) * flutter + 0.18 * whine
    return finish(x, loop=True)


# ---------- weapons ----------

def pulse():
    r = rng("pulse")
    t = times(0.22)
    f = sweep(t, 1900, 230, 0.05)
    y = tone(f, (1, 0.45, 0.22, 0.1)) + 0.6 * tone(f * 1.012, (1, 0.3))
    y += 0.5 * noise(r, len(t), 1500, 6000) * np.exp(-t / 0.006)
    y = y * env(t, 0.002, 0.055)
    return finish(echo(y, 0.031, 0.25), fout=0.03)


def repeater():
    r = rng("repeater")
    t = times(0.10)
    f = sweep(t, 1400, 420, 0.022)
    y = tone(f, (1, 0.3, 0.12)) * env(t, 0.0015, 0.022)
    y += 0.3 * noise(r, len(t), 1200, 5000) * env(t, 0.001, 0.008)
    return finish(y, fout=0.02)


def crackle(r, t, rate, lo, hi, width=0.0015):
    """Sparse random bursts of band-limited noise."""
    gate = np.zeros(len(t))
    k = int(rate * len(t) / SR)
    gate[r.integers(0, len(t), k)] = r.uniform(0.3, 1.0, k)
    m = int(width * 6 * SR)
    gate = np.convolve(gate, np.exp(-np.arange(m) / (width * SR)))[:len(t)]
    return noise(r, len(t), lo, hi) * gate


def cannon():
    r = rng("cannon")
    t = times(0.6)
    boom = tone(sweep(t, 160, 42, 0.07), (1, 0.35, 0.15)) * env(t, 0.003, 0.17)
    thump = noise(r, len(t), 40, 500, 3) * env(t, 0.002, 0.06)
    zap = tone(sweep(t, 900, 110, 0.08), (1, 0.4, 0.25)) * env(t, 0.002, 0.08)
    spark = crackle(r, t, 140, 1500, 6500) * env(t, 0.004, 0.16)
    y = soft(boom + 0.35 * thump, 1.8) + 0.25 * zap + 0.16 * spark
    return finish(y, fout=0.08)


def scatter():
    r = rng("scatter")
    t = times(0.35)
    n = len(t)
    y = noise(r, n, 250, 3500, 2) * env(t, 0.002, 0.055)
    y += 0.5 * noise(r, n, 3500, 8000, 2) * env(t, 0.001, 0.025)
    y += 1.6 * tone(sweep(t, 220, 60, 0.04), (1, 0.3)) * env(t, 0.002, 0.07)
    y += 0.35 * crackle(r, t, 90, 800, 5000) * env(t, 0.01, 0.09)
    return finish(echo(soft(y, 2.0), 0.043, 0.3), fout=0.06)


# ---------- hits ----------

def partial_bank(t, spec):
    """spec: (frequency, amplitude, decay) triples."""
    return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, a, d in spec)


def shield_hit():
    r = rng("shield_hit")
    t = times(0.3)
    y = partial_bank(t, [(1180, 1.0, 0.075), (1193, 0.7, 0.075), (1975, 0.55, 0.05),
                         (2790, 0.35, 0.035), (3640, 0.18, 0.025), (590, 0.4, 0.09)])
    y *= 1 + 0.35 * np.sin(2 * np.pi * 55 * t) * np.exp(-t / 0.08)
    y += 0.8 * noise(r, len(t), 2000, 7000) * np.exp(-t / 0.008)
    y *= np.minimum(1, t / 0.0015)
    return finish(echo(y, 0.037, 0.25), fout=0.05)


def hull_hit():
    r = rng("hull_hit")
    t = times(0.3)
    y = partial_bank(t, [(187, 1.0, 0.07), (293, 0.8, 0.05), (471, 0.65, 0.04),
                         (733, 0.45, 0.028), (1109, 0.3, 0.018), (92, 0.9, 0.06)])
    y += 0.9 * noise(r, len(t), 300, 3000, 2) * np.exp(-t / 0.012)
    y *= np.minimum(1, t / 0.0015)
    return finish(soft(y, 1.6), fout=0.05)


def hit_confirm():
    r = rng("hit_confirm")
    t = times(0.08)
    y = np.sin(2 * np.pi * 2100 * t) + 0.5 * np.sin(2 * np.pi * 3150 * t)
    y *= env(t, 0.001, 0.011)
    y += 0.25 * noise(r, len(t), 2500, 7000) * env(t, 0.0005, 0.003)
    return finish(y, -10.0, fout=0.02)


def impact():
    r = rng("impact")
    t = times(0.6)
    n = len(t)
    y = 1.4 * tone(sweep(t, 120, 38, 0.06), (1, 0.4)) * env(t, 0.003, 0.14)
    y += noise(r, n, 80, 1200, 2) * env(t, 0.002, 0.07)
    y += 0.5 * crackle(r, t, 110, 300, 4000, 0.004) * env(t, 0.02, 0.15)
    y += 0.35 * partial_bank(t, [(143, 1.0, 0.12), (347, 0.6, 0.07), (611, 0.3, 0.05)])
    return finish(soft(y, 2.2), fout=0.1)


def explosion():
    r = rng("explosion")
    t = times(2.2)
    n = len(t)
    boom = tone(sweep(t, 95, 30, 0.25), (1, 0.4, 0.15)) * env(t, 0.006, 0.45)
    blast = noise(r, n, 60, 3500, 2) * env(t, 0.003, 0.12)
    tail = noise(r, n, 30, 450, 2) * env(t, 0.03, 0.55)
    debris = crackle(r, t, 45, 400, 3500, 0.006) * env(t, 0.1, 0.5)
    y = soft(1.5 * boom + 0.55 * blast + 0.5 * tail, 2.0) + 0.09 * debris
    return finish(echo(y, 0.11, 0.3, 3, 1500), fout=0.4)


def crash():
    """A ship going to pieces: a crunch, a deep boom, tearing metal, then bits raining down."""
    r = rng("crash")
    t = times(3.6)
    n = len(t)
    crunch = noise(r, n, 200, 5000, 2) * env(t, 0.002, 0.06) + 0.8 * crackle(r, t, 320, 250, 4500, 0.004) * env(t, 0.004, 0.22)
    boom = tone(sweep(t, 78, 24, 0.4), (1, 0.45, 0.2)) * env(t, 0.008, 0.8)
    roll = noise(r, n, 28, 260, 2) * env(t, 0.12, 0.95)
    groan = np.zeros(n)  # long plates bending
    for f, at, a in [(196, 0.10, 1.0), (283, 0.32, 0.7), (151, 0.62, 0.8)]:
        s = times(0.9)
        bend = f * (1.0 - 0.35 * s / 0.9) * (1.0 + 0.05 * shape(r.standard_normal(len(s)), 0, 30) * 12)
        place(groan, a * tone(bend, (1, 0.7, 0.6, 0.45, 0.4, 0.3)) * env(s, 0.05, 0.26), at)
    rain = np.zeros(n)
    for k in range(16):  # pieces landing, fewer and softer as time goes on
        at = 0.7 + 2.3 * r.random() ** 1.4
        f = r.uniform(230, 900)
        s = times(0.35)
        hit = partial_bank(s, [(f, 1.0, 0.07), (f * 2.31, 0.6, 0.05), (f * 4.1, 0.3, 0.03)])
        place(rain, hit * r.uniform(0.3, 1.0) * (1.15 - at / 3.4), at)
    y = soft(1.5 * boom + 0.6 * crunch + 0.6 * roll + 0.16 * groan, 2.2) + 0.10 * rain
    return finish(echo(y, 0.16, 0.28, 3, 1800), fout=0.6)


# ---------- beeps, UI, jingles ----------

def note(dur, f, partials=(1, 0.3, 0.1), attack=0.004, decay=None, release=0.012, detune=0.0):
    t = times(dur)
    y = tone(np.full(len(t), float(f)), partials)
    if detune:
        y = 0.65 * y + 0.35 * tone(np.full(len(t), f * (1 + detune)), partials)
    e = env(t, attack, decay if decay else 1e9)
    return fade(y * e, 0.001, release)


def lock_warning():
    y = np.zeros(len(times(0.25)))
    place(y, note(0.11, 988, (1, 0.25, 0.08)), 0.0)
    place(y, note(0.12, 1319, (1, 0.2)), 0.125)
    return finish(y)


def alarm():
    y = np.zeros(len(times(0.34)))
    for at, f in [(0.0, 740), (0.1, 740), (0.2, 988)]:
        place(y, note(0.08, f, (1, 0.45, 0.25), 0.002, decay=0.06, release=0.02), at)
    return finish(y, -3.0)


def locked():
    y = note(0.55, 1245, (1, 0.5, 0.3, 0.15), 0.003, decay=0.6, release=0.05, detune=0.006)
    t = times(len(y) / SR)[:len(y)]
    y[:len(t)] *= 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 18 * t))
    return finish(y, -3.0, fout=0.03)


def turret():
    r = rng("turret")
    t = times(0.42)
    zap = tone(sweep(t, 1500, 170, 0.07), (1, 0.55, 0.35, 0.2)) * env(t, 0.002, 0.10)
    boom = tone(sweep(t, 210, 60, 0.05), (1, 0.4)) * env(t, 0.002, 0.12)
    spark = crackle(r, t, 160, 1800, 7000) * env(t, 0.003, 0.08)
    return finish(soft(zap + 0.8 * boom, 1.6) + 0.12 * spark, fout=0.08)


def count():
    return finish(note(0.18, 660, decay=0.12, release=0.04))


def go():
    y = note(0.5, 1320, (1, 0.25, 0.06), decay=0.22, release=0.1, detune=0.004)
    y += 0.4 * note(0.5, 660, decay=0.2, release=0.1)
    return finish(y)


def ui_move():
    """A soft tick, like a well made switch."""
    r = rng("ui_move")
    t = times(0.06)
    y = 0.8 * tone(sweep(t, 620, 420, 0.01), (1, 0.12)) * np.exp(-t / 0.009)
    y += 0.25 * noise(r, len(t), 1500, 5200, 2) * np.exp(-t / 0.003)
    return finish(y, -12.0, fout=0.02)


def ui_accept():
    """A deeper press with a short warm ring."""
    r = rng("ui_accept")
    y = np.zeros(len(times(0.42)))
    t = times(0.09)
    place(y, 0.9 * tone(sweep(t, 240, 130, 0.02), (1, 0.2)) * np.exp(-t / 0.022) + 0.2 * noise(r, len(t), 900, 4200, 2) * np.exp(-t / 0.004), 0.0)
    place(y, 0.34 * note(0.38, 587.33, (1, 0.12, 0.05), decay=0.13, release=0.08, detune=0.002), 0.012)
    place(y, 0.24 * note(0.36, 880.0, (1, 0.1), decay=0.12, release=0.08, detune=0.002), 0.03)
    return finish(y, fout=0.08)


def ui_back():
    """The same press, going down."""
    r = rng("ui_back")
    y = np.zeros(len(times(0.34)))
    t = times(0.09)
    place(y, 0.8 * tone(sweep(t, 200, 110, 0.02), (1, 0.2)) * np.exp(-t / 0.022) + 0.15 * noise(r, len(t), 700, 3000, 2) * np.exp(-t / 0.004), 0.0)
    place(y, 0.26 * note(0.30, 440.0, (1, 0.12), decay=0.10, release=0.08, detune=0.002), 0.012)
    return finish(y, fout=0.08)


def jingle(dur, notes):
    y = np.zeros(len(times(dur)))
    for at, length, f, amp in notes:
        place(y, amp * note(length, f, (1, 0.4, 0.18, 0.07), 0.008,
                            length * 0.55, min(0.15, length * 0.4), 0.004), at)
    return echo(y, 0.13, 0.25, 3)


def win():
    notes = [(0.00, 0.20, 523.25, 0.8), (0.13, 0.20, 659.25, 0.8), (0.26, 0.20, 783.99, 0.85),
             (0.42, 0.95, 1046.5, 0.8), (0.42, 0.95, 783.99, 0.5), (0.42, 0.95, 659.25, 0.5),
             (0.42, 0.95, 261.63, 0.55)]
    return finish(jingle(1.6, notes), fout=0.15)


def lose():
    notes = [(0.00, 0.34, 392.0, 0.8), (0.27, 0.34, 349.23, 0.8), (0.54, 0.34, 311.13, 0.8),
             (0.82, 0.70, 261.63, 0.8), (0.82, 0.70, 155.56, 0.55), (0.82, 0.70, 130.81, 0.55)]
    return finish(jingle(1.6, notes), fout=0.15)


# ---------- flying low ----------

def whoosh():
    """Air torn past the canopy: noise that rises and falls, brightest as it passes."""
    r = rng("whoosh")
    t = times(0.55)
    n = len(t)
    swell = np.exp(-((t - 0.13) / np.where(t < 0.13, 0.06, 0.13)) ** 2)
    low = noise(r, n, 90, 500, 2)
    mid = noise(r, n, 500, 1700, 2)
    high = noise(r, n, 1700, 6000, 2)
    y = low * swell ** 0.7 + 0.8 * mid * swell ** 1.6 + 0.45 * high * swell ** 4
    y += 0.5 * tone(sweep(t, 260, 90, 0.18), (1, 0.3)) * swell ** 2
    return finish(y, fin=0.01, fout=0.1)


def combo():
    y = np.zeros(len(times(0.16)))
    place(y, note(0.06, 1567.98, (1, 0.2), 0.002, decay=0.02, release=0.015), 0.0)
    place(y, note(0.11, 2093.0, (1, 0.15), 0.002, decay=0.035, release=0.03), 0.045)
    return finish(y, -6.0)


# ---------- getting into the ship ----------

def step():
    r = rng("step")
    t = times(0.16)
    y = partial_bank(t, [(140, 1.0, 0.03), (310, 0.5, 0.02), (880, 0.22, 0.012)])
    y += 0.7 * noise(r, len(t), 200, 2500, 2) * np.exp(-t / 0.012)
    y *= np.minimum(1, t / 0.0015)
    return finish(y, -8.0, fout=0.04)


def canopy():
    r = rng("canopy")
    t = times(1.0)
    n = len(t)
    hiss = noise(r, n, 1500, 7000, 2) * env(t, 0.03, 0.22)
    motor = tone(sweep(t, 90, 170, 0.35), (1, 0.6, 0.35, 0.2)) * np.minimum(1, t / 0.08) * np.minimum(1, (1.0 - t) / 0.1)
    return finish(0.6 * hiss + 0.5 * motor, -6.0, fout=0.05)


def latch():
    r = rng("latch")
    t = times(0.45)
    y = 1.3 * tone(sweep(t, 130, 55, 0.04), (1, 0.4)) * env(t, 0.002, 0.08)
    y += partial_bank(t, [(420, 0.5, 0.05), (910, 0.35, 0.03), (1530, 0.2, 0.02)])
    y += 0.8 * noise(r, len(t), 200, 4000, 2) * np.exp(-t / 0.015)
    y += 0.3 * noise(r, len(t), 2500, 7000, 2) * env(t, 0.05, 0.1)
    return finish(soft(y, 1.6), fout=0.1)


def power():
    t = times(1.2)
    rise = 110 + 330 * (1 - np.exp(-t / 0.4))
    y = tone(rise, (1, 0.4, 0.2)) * np.minimum(1, t / 0.1) * np.exp(-np.maximum(0, t - 0.7) / 0.15)
    for at, f in [(0.25, 880.0), (0.45, 1174.7), (0.65, 1760.0)]:
        place(y, 0.45 * note(0.14, f, (1, 0.25), decay=0.06, release=0.04), at)
    return finish(y, -4.0, fout=0.1)


def roar():
    """A T. rex: a deep growl that opens up and falls."""
    r = rng("roar")
    t = times(1.7)
    n = len(t)
    pitch = 62 + 46 * np.exp(-((t - 0.45) / 0.35) ** 2) - 14 * t
    growl = tone(pitch, (1, 0.8, 0.65, 0.5, 0.4, 0.3, 0.22, 0.16))
    rattle = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * np.cumsum(27 + 9 * np.sin(t * 5)) / SR))
    breath = noise(r, n, 180, 2600, 2)
    y = growl * (0.6 + 0.4 * rattle) + 0.55 * breath * rattle
    y *= np.minimum(1, t / 0.12) * np.minimum(1, (1.7 - t) / 0.7)
    return finish(echo(soft(y, 2.2), 0.19, 0.3), -2.0, fout=0.1)


def screech():
    """Pterosaurs taking fright, one over another."""
    r = rng("screech")
    t = times(1.0)
    y = np.zeros(len(t))
    for at, f in [(0.0, 1150.0), (0.14, 1420.0), (0.31, 980.0), (0.46, 1300.0)]:
        s = times(0.34)
        cry = tone(f * (1 + 0.25 * np.exp(-s / 0.07) - 0.5 * s), (1, 0.7, 0.45, 0.3))
        cry *= (0.6 + 0.4 * np.sin(2 * np.pi * 46 * s)) * np.minimum(1, s / 0.015) * np.minimum(1, (0.34 - s) / 0.15)
        place(y, 0.7 * cry + 0.15 * noise(r, len(s), 1500, 6000, 2) * np.minimum(1, (0.34 - s) / 0.2), at)
    return finish(echo(y, 0.21, 0.25), -4.0, fout=0.08)


def rumble():
    """The asteroid strikes far away: the ground first, then the sky."""
    r = rng("rumble")
    t = times(4.5)
    n = len(t)
    y = 1.4 * noise(r, n, 22, 95, 2) * np.minimum(1, t / 0.05) * np.exp(-t / 1.7)
    y += 0.8 * noise(r, n, 60, 420, 2) * env(t, 0.5, 1.1)
    y += 1.5 * tone(sweep(t, 74, 27, 0.5), (1, 0.5, 0.2)) * np.exp(-t / 0.9) * np.minimum(1, t / 0.01)
    y *= 1 + 0.35 * np.sin(2 * np.pi * 5.3 * t) * np.exp(-t / 2.5)
    return finish(soft(y, 1.8), -1.0, fout=0.9)


def siren():
    """Blasting: a horn that climbs and falls, twice."""
    t = times(1.15)
    f = 420 + 300 * np.sin(np.pi * ((t / 0.55) % 1.0)) ** 2
    y = tone(f, (1, 0.6, 0.5, 0.3, 0.2)) + 0.6 * tone(f * 1.007, (1, 0.5, 0.3))
    y *= np.minimum(1, t / 0.03) * np.minimum(1, (1.15 - t) / 0.12)
    return finish(echo(soft(y, 1.8), 0.17, 0.3), -4.0, fout=0.05)


def rail_charge():
    """The alien railgun winds up for as long as it takes to aim: a rising whine over a growl."""
    r = rng("rail_charge")
    t = times(3.4)
    n = len(t)
    up = (t / 3.4) ** 1.6
    f = 90 * 2 ** (up * 3.2)
    y = tone(f, (1, 0.5, 0.35, 0.2)) * (0.25 + 0.75 * up)
    y += 0.6 * tone(f * 1.503, (1, 0.4, 0.2)) * up
    y += 0.5 * tone(48 + 0 * t, (1, 0.7, 0.4)) * (1 - 0.4 * up)
    y += 0.5 * noise(r, n, 500, 3500, 2) * up ** 2
    y *= 1 + 0.45 * up * np.sin(2 * np.pi * np.cumsum(5 + 17 * up) / SR)
    y *= np.minimum(1, t / 0.15) * np.minimum(1, (3.4 - t) / 0.06)
    return finish(echo(soft(y, 1.7), 0.13, 0.2), -4.0, fout=0.05)


def rail_fire():
    """One shot: a crack, a howl that falls, and thunder."""
    r = rng("rail_fire")
    t = times(2.6)
    n = len(t)
    y = 2.2 * noise(r, n, 900, 9000, 2) * np.exp(-t / 0.05)
    y += 1.8 * tone(sweep(t, 2100, 60, 0.16), (1, 0.6, 0.4, 0.3)) * np.exp(-t / 0.45)
    y += 1.6 * tone(sweep(t, 110, 30, 0.3), (1, 0.5)) * np.exp(-t / 0.7)
    y += 1.1 * noise(r, n, 40, 500, 2) * np.exp(-t / 0.8)
    return finish(echo(soft(y, 2.4), 0.19, 0.35), -0.5, fout=0.6)


def shield_down():
    """The bubble gives out: a falling chord that breaks like glass."""
    r = rng("shield_down")
    t = times(2.2)
    n = len(t)
    f = 520 * 2 ** (-2.6 * (t / 2.2) ** 0.8)
    y = (tone(f, (1, 0.4, 0.3)) + 0.8 * tone(f * 1.26, (1, 0.3)) + 0.6 * tone(f * 1.5, (1, 0.3))) * np.exp(-t / 0.9)
    y *= 1 + 0.5 * np.sin(2 * np.pi * 19 * t)
    for k in range(26):
        at = 0.1 + r.random() * 1.1
        g = np.maximum(t - at, 0)
        y += 0.35 * np.sin(2 * np.pi * (1800 + 4200 * r.random()) * g) * np.exp(-g / 0.05) * (t > at)
    y += 0.7 * noise(r, n, 60, 700, 2) * np.exp(-t / 0.5)
    return finish(echo(soft(y, 1.6), 0.21, 0.35), -2.0, fout=0.4)


def bubble():
    """A shot dies on the carrier's shield."""
    t = times(0.28)
    y = tone(sweep(t, 700, 1500, 0.05), (1, 0.3, 0.4)) * np.exp(-t / 0.06)
    y += 0.5 * tone(330 + 0 * t, (1, 0.2)) * np.exp(-t / 0.10)
    return finish(y, -4.0, fout=0.05)


def sting():
    """What the alien fighters shoot with: a wet, falling chirp."""
    r = rng("sting")
    t = times(0.26)
    y = tone(sweep(t, 980, 190, 0.05), (1, 0.7, 0.2, 0.3)) * np.exp(-t / 0.07)
    y += 0.4 * noise(r, len(t), 700, 3000, 2) * np.exp(-t / 0.03)
    return finish(soft(y, 1.8), -4.0, fout=0.04)


def bells():
    """Sleigh bells: a dozen small ones, shaken in the rhythm of a trot."""
    r = rng("bells")
    y = np.zeros(len(times(1.7)))
    for beat in range(9):
        at = beat * 0.17 + (0.03 if beat % 2 else 0.0)
        for _ in range(5):
            f = r.choice([2093.0, 2349.3, 2637.0, 3136.0, 3520.0]) * r.uniform(0.992, 1.008)
            place(y, note(0.24, f, (1, 0.0, 0.45, 0.0, 0.2), 0.001, decay=0.07, release=0.05) * r.uniform(0.35, 1.0) * (1.0 if beat % 2 == 0 else 0.6), at + r.uniform(0, 0.022))
    return finish(echo(y, 0.09, 0.2), -4.0, fout=0.2)


def call():
    """The Leviathan picks someone: a moan as from a whale the size of a town, and a growl under it."""
    r = rng("call")
    t = times(3.0)
    n = len(t)
    pitch = 74 + 58 * np.exp(-((t - 0.95) / 0.42) ** 2) - 13 * t + 2.5 * np.sin(2 * np.pi * 4.6 * t)
    moan = tone(pitch, (1, 0.7, 0.42, 0.5, 0.22, 0.26, 0.1)) + 0.7 * tone(pitch * 1.498, (0.6, 0.4, 0.2, 0.15))
    growl = tone(39 - 3 * t, (1, 0.8, 0.7, 0.55, 0.4, 0.3)) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 19 * t)))
    y = moan * np.minimum(1, t / 0.35) + 0.75 * growl * np.minimum(1, t / 0.15) + 0.35 * noise(r, n, 120, 900, 2)
    y *= np.minimum(1, (3.0 - t) / 1.3)
    return finish(echo(soft(y, 1.9), 0.31, 0.42, 3, 1800), -1.5, fout=0.25)


def bite():
    """Two rows of teeth as tall as houses meet."""
    r = rng("bite")
    t = times(1.1)
    n = len(t)
    y = 1.5 * tone(sweep(t, 128, 34, 0.09), (1, 0.6, 0.3)) * np.exp(-t / 0.22) * np.minimum(1, t / 0.002)
    y += 1.2 * noise(r, n, 300, 3800, 2) * np.exp(-t / 0.035)
    for at in (0.018, 0.041, 0.075):
        k = times(0.25)
        place(y, 0.8 * noise(r, len(k), 700, 5200, 2) * np.exp(-k / 0.018), at)
    y += 0.5 * noise(r, n, 40, 260, 2) * env(t, 0.02, 0.3)
    return finish(echo(soft(y, 2.0), 0.13, 0.35), -1.0, fout=0.2)


def heartbeat():
    """The heart of the Leviathan: two thumps that are felt more than heard."""
    r = rng("heartbeat")
    t = times(0.85)
    y = np.zeros(len(t))
    for at, f, g in [(0.02, 78.0, 1.0), (0.30, 96.0, 0.7)]:
        s = times(0.42)
        thump = tone(sweep(s, f, f * 0.5, 0.06), (1, 0.55, 0.3, 0.15)) * np.exp(-s / 0.10) * np.minimum(1, s / 0.006)
        place(y, g * (thump + 0.25 * noise(r, len(s), 90, 500, 2) * np.exp(-s / 0.03)), at)
    return finish(soft(y, 1.6), -2.0, fout=0.1)


def spit():
    """A parasite spits: wet and short."""
    r = rng("spit")
    t = times(0.24)
    y = tone(sweep(t, 760, 170, 0.035), (1, 0.4, 0.2)) * env(t, 0.003, 0.05)
    y += 0.7 * noise(r, len(t), 500, 3600, 2) * env(t, 0.004, 0.035) * (1 + 0.8 * np.sin(2 * np.pi * 70 * t))
    return finish(y, -4.0)


SOUNDS = [call, bite, heartbeat, spit, rail_charge, rail_fire, shield_down, bubble, sting, step, canopy, latch, power, engine_loop, boost_loop, pulse, repeater, cannon, scatter, shield_hit, hull_hit,
          hit_confirm, impact, explosion, crash, lock_warning, count, go, ui_move, ui_accept,
          ui_back, win, lose, whoosh, combo, alarm, locked, turret, roar, screech, rumble, siren, bells]


def write(name, x):
    pcm = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------- music of the menus ----------
# Four layers of one piece that run together: 16 bars, one chord to four bars.

BEAT = 60 / 88
BAR = 4 * BEAT
LONG = 16 * BAR
CHORDS = [(38, (57, 62, 65, 69, 76)), (34, (58, 62, 65, 69, 74)), (31, (58, 62, 65, 67, 74)), (33, (57, 62, 64, 69, 76))]  # D minor, B flat, G minor, A


def hertz(key):
    return 440.0 * 2 ** ((key - 69) / 12)


def blank():
    return np.zeros((2, int(round(LONG * SR))))


def add(buf, x, at, pan=0.0, amp=1.0):
    """Adds a mono sound that may run over the end into the start."""
    i = np.arange(len(x)) + int(round(at * SR))
    for side, gain in enumerate((np.sqrt(0.5 - pan / 2), np.sqrt(0.5 + pan / 2))):
        np.add.at(buf[side], i % buf.shape[1], x * gain * amp)


def hall(buf, name, seconds=3.2, wet=0.35, dull=3800):
    """A large room, computed all the way round so that the loop has no seam."""
    n = buf.shape[1]
    out = buf.copy()
    for side in range(2):
        r = rng(name + str(side))
        t = times(seconds * 1.6)
        ir = shape(r.standard_normal(len(t)), 120, dull, 2) * np.exp(-t * 6.9 / seconds) * np.minimum(1, t / 0.02)
        ir /= np.sqrt(np.sum(ir ** 2))
        whole = np.zeros(n)
        whole[:len(ir)] = ir
        out[side] += wet * np.fft.irfft(np.fft.rfft(buf[side]) * np.fft.rfft(whole), n)
    return out


def swell(length, rise, fall):
    t = times(length)
    return np.sin(np.pi / 2 * np.clip(t / rise, 0, 1)) ** 2 * np.sin(np.pi / 2 * np.clip((length - t) / fall, 0, 1)) ** 2


def music_calm():
    y = blank()
    r = rng("calm")
    for c, (low, keys) in enumerate(CHORDS):
        at = c * 4 * BAR - 1.2
        length = 4 * BAR + 2.6
        t = times(length)
        e = swell(length, 2.4, 2.6)
        for k, key in enumerate(keys[:4]):
            for voice in range(3):
                f = hertz(key) * (1 + 0.0016 * (voice - 1) + 0.0006 * np.sin(2 * np.pi * (0.13 + 0.05 * voice) * t + k))
                bright = 0.5 + 0.35 * np.sin(2 * np.pi * t / (4 * BAR) + k)
                x = tone(f, (1, 0.42)) + bright * tone(f, (0, 0, 0.24, 0.15, 0.10, 0.06))
                add(y, x * e, at, (voice - 1) * 0.8, 0.055)
        add(y, tone(hertz(low) + 0 * t, (1, 0.35, 0.10)) * e, at, 0, 0.20)
        # A few high notes, far away
        for n, beat in enumerate((2, 5.5, 9, 12.5)):
            key = keys[(n * 2 + c) % len(keys)] + 12
            ring = times(3.0)
            x = np.sin(2 * np.pi * hertz(key) * ring) * np.exp(-ring / 0.9) + 0.25 * np.sin(2 * np.pi * hertz(key) * 2.001 * ring) * np.exp(-ring / 0.35)
            add(y, x * np.minimum(1, ring / 0.006), c * 4 * BAR + beat * BEAT, r.uniform(-0.6, 0.6), 0.055)
    return hall(y, "calm", 4.5, 0.55, 3200)


def music_pulse():
    y = blank()
    for bar in range(16):
        low, keys = CHORDS[bar // 4]
        for step in range(16):
            at = bar * BAR + step * BEAT / 4
            if step % 2 == 0:
                t = times(0.32)
                hard = 1.0 if step % 8 == 0 else 0.62
                add(y, tone(hertz(low) + 0 * t, (1, 0.6, 0.35, 0.18, 0.08)) * np.exp(-t / 0.11) * np.minimum(1, t / 0.004), at, 0, 0.26 * hard)
            t = times(0.5)
            key = keys[(step * 3 + bar) % 5] + 12
            loud = (0.35 + 0.65 * abs(np.sin(np.pi * (bar * 16 + step) / 64))) * (1.0 if step % 4 == 0 else 0.6)
            add(y, tone(hertz(key) + 0 * t, (1, 0.25, 0.1)) * np.exp(-t / 0.10) * np.minimum(1, t / 0.003), at, 0.6 * np.sin(step * 1.7), 0.05 * loud)
    return hall(y, "pulse", 2.2, 0.28, 4200)


def music_drums():
    y = blank()
    r = rng("drums")
    def deep(power):
        t = times(1.2)
        return power * (tone(sweep(t, 105, 44, 0.05), (1, 0.4)) * np.exp(-t / 0.26) + 0.35 * noise(r, len(t), 60, 900, 2) * np.exp(-t / 0.05))
    def tick(power):
        t = times(0.07)
        return power * noise(r, len(t), 5200, 12000, 2) * np.exp(-t / 0.012)
    for bar in range(16):
        for beat, power in ((0, 1.0), (1.5, 0.55), (2.75, 0.45), (3.5 if bar % 2 else 2, 0.6)):
            add(y, deep(power), bar * BAR + beat * BEAT, 0, 0.5)
        if bar % 4 == 3:
            for n in range(6):
                add(y, deep(0.25 + 0.09 * n), bar * BAR + (2.5 + n * 0.25) * BEAT, 0.3 * (-1) ** n, 0.5)
        for step in range(16):
            add(y, tick(0.9 if step % 4 == 2 else 0.4), bar * BAR + step * BEAT / 4, 0.35 * (-1) ** step, 0.10)
    return hall(y, "drums", 1.8, 0.30, 5000)


def music_hall():
    """The hangar itself: air, a low hum, and now and then something far off."""
    y = blank()
    r = rng("hall")
    n = y.shape[1]
    t = np.arange(n) / SR
    whole = lambda f: round(f * LONG) / LONG  # so that it fits the loop
    for side in range(2):
        y[side] += 0.10 * shape(r.standard_normal(n), 60, 420, 2) * (1 + 0.3 * np.sin(2 * np.pi * t * 2 / LONG + side))
        y[side] += 0.05 * np.sin(2 * np.pi * whole(50) * t) + 0.03 * np.sin(2 * np.pi * whole(100.3) * t + side)
    for _ in range(9):
        x = times(1.6)
        base = r.uniform(180, 420)
        clank = sum(np.sin(2 * np.pi * base * m * x) * np.exp(-x / d) * a for m, d, a in ((1, 0.35, 1), (2.76, 0.2, 0.6), (5.4, 0.1, 0.4)))
        add(y, clank * np.minimum(1, x / 0.002), r.uniform(0, LONG), r.uniform(-0.8, 0.8), r.uniform(0.015, 0.05))
    return hall(y, "far", 5.0, 0.9, 2200)


MUSIC = [music_calm, music_pulse, music_drums, music_hall]


def write_music(name, x):
    """Needs ffmpeg."""
    x = x / np.max(np.abs(x)) * 0.8
    pcm = np.round(x.T * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")], input=pcm, check=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]  # names, or nothing for all
    for fn in SOUNDS:
        if not wanted or fn.__name__ in wanted:
            write(fn.__name__, fn())
    for fn in MUSIC:
        if not wanted or fn.__name__ in wanted:
            write_music(fn.__name__, fn())
