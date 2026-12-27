#!/usr/bin/env python3
"""Synthesise the game's sound effects into ../sounds/*.wav (mono, 16-bit, 44.1 kHz),
and the music of the menus and of Jupiter 2011 into ../sounds/music_*.ogg.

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



# ---------- Jupiter 2011: the radio ----------

def spoken(f0, formants, top=3400.0):
    """A voice: every overtone of `f0` as loud as the mouth lets it be.
    `formants`: (frequency, width, loudness), each a number or a curve."""
    ph = phase(f0)
    y = np.zeros(len(f0))
    for k in range(1, int(top / np.min(f0)) + 1):
        f = k * f0
        y += sum(a / (1 + ((f - c) / w) ** 2) for c, w, a in formants) * np.sin(k * ph + k * k * 0.7) * (f < top)
    return y


VOWELS = {"a": (760, 1250, 2500), "e": (520, 1850, 2550), "i": (310, 2150, 2850), "o": (480, 880, 2400), "u": (340, 760, 2250), "m": (260, 1050, 2100)}


def mumble(name, dur, words, tremble=0.0, rough=0.0, dirt=2.5, peak_db=-3.0):
    """Someone talks through a bad radio, and not one word can be made out.
    `words`: (start, length, pitch at its start, at its end, two vowels, hiss before it)."""
    r = rng(name)
    t = times(dur)
    n = len(t)
    at, pitch, loud = [0.0], [words[0][2]], np.zeros(n)
    mouth = [[VOWELS[words[0][4][0]][k]] for k in range(3)]
    hiss = np.zeros(n)
    for start, length, high, low, vowels, breathy in words:
        for part, f, v in ((0.15, high, vowels[0]), (0.85, low, vowels[1])):
            at.append(start + part * length)
            pitch.append(f)
            for k in range(3):
                mouth[k].append(VOWELS[v][k])
        inside = np.clip((t - start) / length, 0, 1)
        loud = np.maximum(loud, np.sin(np.pi * inside ** 0.6) ** 0.7 * r.uniform(0.75, 1.0))
        hiss += breathy * np.exp(-((t - start) / 0.022) ** 2)
    f0 = np.interp(t, at, pitch) * (1 + 0.012 * noise(r, n, 0, 9, 2) + tremble * np.sin(2 * np.pi * 6.4 * t))
    curves = [shape(np.pad(np.interp(t, at, m), 4096, "edge") - m[0], 0, 14, 1)[4096:-4096] for m in mouth]
    curves = [c - np.mean(c) + np.mean(np.interp(t, at, m)) for c, m in zip(curves, mouth)]
    y = spoken(f0, [(curves[0], 90, 1.0), (curves[1], 120, 0.75), (curves[2], 170, 0.4)])
    if rough:  # a throat that tears
        y *= 1 + rough * np.sign(np.sin(phase(f0 / 2))) * (0.6 + 0.4 * noise(r, n, 0, 40, 2))
    y = y / np.max(np.abs(y)) * loud + 0.22 * noise(r, n, 1300, 3000) * hiss
    y = shape(y, 340, 2900, 4)
    y = soft(y, dirt)
    y += 0.25 * y * np.sin(2 * np.pi * 47 * t)  # the receiver is not tuned in
    drop = np.interp(t, np.linspace(0, dur, 26), np.where(r.random(26) < 0.16, 0.25, 1.0))
    y = y * drop + (0.045 + 0.10 * (1 - drop)) * noise(r, n, 400, 3000) + 0.10 * crackle(r, t, 24, 500, 3000)
    return finish(shape(y, 320, 2900, 5), peak_db, fin=0.004, fout=0.03)


def mumble_a():
    """Calm: a pilot reads out numbers."""
    return mumble("mumble_a", 1.5, [(0.04, 0.15, 122, 126, "oe", 0.3), (0.21, 0.12, 124, 116, "ie", 0.8), (0.35, 0.22, 118, 108, "ao", 0.2),
        (0.66, 0.13, 116, 122, "eu", 1.0), (0.80, 0.12, 120, 112, "im", 0.4), (0.94, 0.14, 113, 106, "ae", 0.9), (1.10, 0.33, 106, 84, "ou", 0.2)])


def mumble_b():
    """Worried: quicker, higher, and it ends as a question."""
    return mumble("mumble_b", 1.25, [(0.03, 0.10, 178, 190, "ai", 0.9), (0.14, 0.09, 188, 176, "eu", 0.5), (0.24, 0.17, 205, 182, "ao", 0.3),
        (0.47, 0.09, 184, 190, "ie", 1.0), (0.57, 0.09, 192, 186, "om", 0.3), (0.67, 0.11, 196, 204, "ea", 0.9), (0.80, 0.38, 198, 282, "ae", 0.6)],
        tremble=0.022, dirt=3.2)


def mumble_c():
    """Screaming, until the radio gives up."""
    return mumble("mumble_c", 1.45, [(0.02, 0.12, 330, 390, "oa", 0.8), (0.16, 0.13, 400, 372, "ea", 1.0), (0.32, 0.99, 520, 372, "aa", 0.7)],
        tremble=0.045, rough=0.38, dirt=6.0, peak_db=-2.0)


def click(r, power=1.0, low=700.0):
    """A relay: two contacts."""
    t = times(0.03)
    y = noise(r, len(t), 900, 5000, 2) * np.exp(-t / 0.0025) + 0.8 * np.sin(2 * np.pi * low * t) * np.exp(-t / 0.006)
    return power * y * np.minimum(1, t / 0.0004)


def static_burst():
    """The recording tears: a click, noise that never sits still, a click."""
    r = rng("static_burst")
    t = times(0.7)
    n = len(t)
    held = np.repeat(r.uniform(0.35, 1.0, 40), n // 40 + 1)[:n]  # jumps like a bad cable
    y = noise(r, n, 350, 4200, 3) * shape(held - 0.7, 0, 160, 1) * 1.1 + noise(r, n, 350, 4200, 3) * 0.6
    y += 0.8 * crackle(r, t, 90, 600, 6000)
    y += 0.30 * tone(1450 + 900 * np.sin(2 * np.pi * 1.1 * t) ** 3 + 60 * noise(r, n, 0, 25), (1, 0.3)) * np.sin(np.pi * t / 0.7)
    y *= np.minimum(1, t / 0.004) * (t < 0.665)
    place(y, click(r, 3.0), 0.0)
    place(y, click(r, 3.4, 480), 0.665)
    return finish(soft(y, 1.6), -4.0, fout=0.006)


def radio_open():
    """Someone presses the button: click, a breath of squelch, and the line is open."""
    r = rng("radio_open")
    t = times(0.25)
    y = noise(r, len(t), 500, 3600, 3) * (np.exp(-t / 0.035) + 0.16) * np.minimum(1, t / 0.006) * np.minimum(1, (0.25 - t) / 0.05)
    y += 0.25 * tone(sweep(t, 1900, 1100, 0.02)) * np.exp(-t / 0.03)
    place(y, click(r, 1.6, 820), 0.0)
    place(y, click(r, 0.8, 560), 0.085)
    return finish(y, -4.0, fout=0.03)


# ---------- Jupiter 2011: the keys ----------

BAR_MODES = (1.0, 2.756, 5.404, 8.933)  # how a free metal bar rings


def brass(t, f, decay, bright=0.6, twist=1.83):
    """A piece of brass is struck: a bar that also twists, each mode doubled so that it shimmers."""
    y = np.zeros(len(t))
    for m, ratio in enumerate(BAR_MODES + (twist, twist * 2.02)):
        if f * ratio > 15000:
            continue
        d = decay / ratio ** 0.55
        a = (1.0, bright, bright ** 2, bright ** 3, 0.5 * bright, 0.3 * bright)[m]
        y += a * (np.sin(2 * np.pi * f * ratio * t) + 0.6 * np.sin(2 * np.pi * f * ratio * 1.0045 * t + m)) * np.exp(-t / d)
    return y * np.minimum(1, t / 0.0006)


def room(x, name, seconds, wet, dull=2500.0):
    """The same place around every giant thing: a dark space without walls nearby."""
    r = rng("room " + name)
    t = times(seconds * 1.3)
    ir = shape(r.standard_normal(len(t)), 60, dull, 1) * np.exp(-t * 6.9 / seconds) * np.minimum(1, t / 0.015)
    ir /= np.sqrt(np.sum(ir ** 2))
    n = len(x) + len(ir)
    return x + wet * np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[:len(x)]


def key_jingle():
    """A bunch of keys, shaken twice."""
    r = rng("key_jingle")
    y = np.zeros(len(times(0.5)))
    for shake, count, power in ((0.0, 11, 1.0), (0.16, 13, 0.8), (0.30, 5, 0.35)):
        for _ in range(count):
            t = times(0.18)
            hit = brass(t, r.choice([1975.5, 2349.3, 2637.0, 3136.0, 3951.1]) * r.uniform(0.96, 1.04), r.uniform(0.02, 0.055), 0.7)
            place(y, hit * power * r.uniform(0.25, 1.0), shake + 0.075 * r.random() ** 1.4)
    r2 = noise(r, len(y), 3500, 9000, 2) * np.interp(times(0.5), [0, 0.02, 0.1, 0.16, 0.19, 0.3, 0.5], [0, 1, 0.1, 0.1, 0.8, 0.1, 0])
    return finish(y + 0.25 * r2, -5.0, fout=0.08)


def key_snap():
    """A brass key breaks. Heard ten times a second, so it is over at once: crack, ping, and half a key flying off.
    In the key of the music."""
    r = rng("key_snap")
    t = times(0.25)
    n = len(t)
    y = 1.5 * noise(r, n, 900, 7000, 2) * np.exp(-t / 0.0035)
    y += 1.3 * tone(sweep(t, 900, 240, 0.012), (1, 0.4)) * env(t, 0.0008, 0.016)  # the body of it
    y += 0.85 * brass(t, 1318.5, 0.034, 0.55, 2.0)
    late = times(0.21)
    place(y, 0.42 * brass(late, 2637.0, 0.030, 0.4, 1.5), 0.028)
    place(y, 0.6 * noise(r, len(late), 1500, 6000, 2) * np.exp(-late / 0.003), 0.028)
    return finish(soft(y, 1.7), -3.0, fout=0.08)


def key_bite():
    """The teeth of a key go into the hull, one after another."""
    r = rng("key_bite")
    t = times(0.3)
    n = len(t)
    y = partial_bank(t, [(118, 1.2, 0.07), (263, 0.8, 0.05), (437, 0.6, 0.035), (811, 0.35, 0.02)])
    for k, at in enumerate((0.0, 0.014, 0.027, 0.043, 0.062)):
        s = times(0.12)
        place(y, (0.9 - 0.11 * k) * (noise(r, len(s), 600, 5000, 2) * np.exp(-s / 0.004) + 0.5 * brass(s, 1050 * 1.09 ** k, 0.015, 0.6)), at)
    grind = tone(sweep(t, 900, 420, 0.08) * (1 + 0.05 * noise(r, n, 0, 300)), (1, 0.7, 0.6, 0.4, 0.3))
    y += 0.30 * grind * env(t, 0.03, 0.05) + 0.35 * crackle(r, t, 200, 700, 5000) * env(t, 0.03, 0.06)
    y *= np.minimum(1, t / 0.0008)
    return finish(soft(y, 2.2), -2.0, fout=0.07)


def key_clang():
    """A shot glances off brass as thick as a door."""
    r = rng("key_clang")
    t = times(0.35)
    n = len(t)
    y = brass(t, 587.3, 0.10, 0.65, 1.62) + 0.5 * brass(t, 830.6, 0.07, 0.5)
    y += 1.1 * noise(r, n, 1200, 6000, 2) * np.exp(-t / 0.003)
    y += 0.30 * tone(sweep(t, 3400, 1500, 0.09), (1, 0.2)) * env(t, 0.012, 0.05)  # and flies off
    y += 0.7 * tone(sweep(t, 260, 130, 0.02)) * np.exp(-t / 0.03)
    return finish(y, -4.0, fout=0.08)


def key_scream():
    """Ten metres of brass that is angry: a scrape with a throat."""
    r = rng("key_scream")
    dur = 1.6
    t = times(dur)
    n = len(t)
    rise = np.interp(t, [0, 0.10, 0.34, 0.75, 1.1, dur], [300, 520, 830, 760, 690, 330])
    f = shape(np.pad(rise, 8192, "edge") - 300, 0, 10, 1)[8192:-8192]
    f = f - np.mean(f) + np.mean(rise)
    f = f * (1 + 0.035 * np.sin(2 * np.pi * 7.5 * t) * np.minimum(1, t / 0.5) + 0.007 * noise(r, n, 0, 60, 1))
    throat = [(1050 + 500 * np.sin(np.pi * t / dur), 260, 1.0), (2650 + 300 * np.sin(np.pi * t / dur), 420, 0.8), (5200, 900, 0.35)]
    cry = spoken(f, throat, 9000.0)
    cry /= np.max(np.abs(cry))
    split = np.minimum(1, np.maximum(0, t - 0.4) / 0.25)  # the voice breaks and a lower one joins
    cry += 0.55 * split * soft(spoken(f * 0.5 * 1.012, throat, 6000.0), 1.0)
    scrape = np.zeros(n)
    for ratio, a in ((1.0, 1.0), (1.31, 0.8), (2.17, 0.7), (3.4, 0.45), (4.75, 0.3)):  # sticks and slips
        scrape += a * np.sin(ratio * 1.7 * phase(f) + 0.9 * noise(r, n, 30, 500, 1))
    grain = 0.45 + 0.55 * np.abs(np.sin(np.pi * np.cumsum(58 + 34 * np.sin(2 * np.pi * 1.3 * t)) / SR)) ** 0.5
    y = 1.1 * cry * (0.75 + 0.25 * np.sin(2 * np.pi * 31 * t)) + 0.20 * scrape * grain + 0.06 * noise(r, n, 2500, 9000, 2) * grain
    y += 0.09 * tone(f * 0.125, (0.6, 0.8, 0.8, 0.6, 0.5, 0.4)) * np.minimum(1, t / 0.2)
    y *= np.minimum(1, t / 0.03) * np.minimum(1, (dur - t) / 0.45)
    return finish(room(soft(y, 2.0), "scream", 0.9, 0.3, 4000), -2.0, fout=0.1)


def key_jam():
    """It rams the rock and sticks, and the blade goes on shaking."""
    r = rng("key_jam")
    t = times(0.9)
    n = len(t)
    y = 1.7 * tone(sweep(t, 150, 40, 0.05), (1, 0.5, 0.25)) * env(t, 0.002, 0.13)
    y += 1.0 * noise(r, n, 120, 2600, 2) * np.exp(-t / 0.03)
    y += 0.7 * crackle(r, t, 130, 250, 3500, 0.004) * env(t, 0.01, 0.16)
    y += 0.8 * brass(t, 392.0, 0.16, 0.6, 1.62)
    shake = np.cumsum(sweep(t, 19, 34, 0.35)) / SR  # like a ruler on the edge of a table
    blade = tone(np.full(n, 233.0) * (1 + 0.03 * np.sin(2 * np.pi * shake)), (1, 0.8, 0.7, 0.5, 0.45, 0.3, 0.25, 0.15))
    y += 0.65 * blade * np.abs(np.sin(np.pi * shake)) ** 1.5 * env(t, 0.03, 0.26)
    return finish(echo(soft(y, 2.0), 0.12, 0.25, 2, 2000), -1.5, fout=0.15)


# ---------- Jupiter 2011: the giant key and the lock ----------

def giant_call():
    """Two kilometres of brass, bowed: it climbs into a note, a tritone grows over it, and it sinks."""
    r = rng("giant_call")
    dur = 3.5
    t = times(dur)
    n = len(t)
    bend = np.interp(t, [0, 0.35, 0.8, 2.3, dur], [0.80, 0.97, 1.0, 1.0, 0.84])
    smooth = shape(np.pad(bend, 8192, "edge"), 0, 4, 1)[8192:-8192]
    bend = smooth - np.mean(smooth) + np.mean(bend)
    bow = 1 + 0.0012 * noise(r, n, 0, 9, 2)
    opening = 260 + 1150 * np.sin(np.pi * np.clip(t / dur, 0, 1) ** 0.7) ** 1.5  # the horn opens and shuts
    y = np.zeros(n)
    for f, a, late in ((41.2, 1.0, 0.0), (41.2 * 1.004, 0.7, 0.0), (82.4 * 0.996, 0.7, 0.0), (61.7, 0.45, 0.25), (116.5, 0.65, 0.75), (116.5 * 1.005, 0.4, 0.75), (164.8, 0.9, 0.15), (164.8 * 1.006, 0.6, 0.15), (233.1, 0.7, 0.9)):
        voice = spoken(f * bend * bow, [(opening, 330, 1.0), (170, 160, 0.9), (2300, 700, 0.16)], 3600.0)
        y += a * voice / np.sqrt(np.mean(voice ** 2)) * np.sin(np.pi / 2 * np.clip((t - late) / 0.5, 0, 1)) ** 2
    y *= 1 + 0.18 * np.sin(2 * np.pi * np.cumsum(sweep(t, 23, 11, 1.2)) / SR)  # felt in the seat
    metal = np.zeros(n)
    for f in (523.0, 743.0, 1046.0, 1181.0, 1666.0, 2217.0, 2960.0):
        metal += np.sin(phase(f * bend * (1 + 0.0012 * noise(r, n, 0, 9, 2)))) * (0.5 + 0.5 * noise(r, n, 0, 7, 2)) * (523.0 / f) ** 0.6
    y += 0.4 * metal * np.sin(np.pi * t / dur) ** 1.5
    y += 0.25 * noise(r, n, 60, 500, 2) * np.minimum(1, t / 0.6)
    y *= np.minimum(1, t / 0.10) * np.minimum(1, (dur - t) / 0.95)
    return finish(room(soft(y, 1.8), "giant", 3.0, 0.3, 1800), -1.0, fout=0.3)


def house(t, f, power=1.0):
    """Something of steel as big as a house is struck."""
    modes = [(f, 1.0, 0.30), (f * 1.53, 0.8, 0.22), (f * 2.41, 0.7, 0.16), (f * 3.87, 0.55, 0.11), (f * 5.9, 0.4, 0.08), (f * 9.3, 0.25, 0.05), (f * 14.1, 0.14, 0.03)]
    return power * partial_bank(t, modes) * np.minimum(1, t / 0.0012)


def lock_turn():
    """Tumblers the size of houses: teeth run past, and five pins fall."""
    r = rng("lock_turn")
    dur = 3.0
    t = times(dur)
    n = len(t)
    y = np.zeros(n)
    at = 0.05
    while at < 2.72:  # the ratchet, slower under load just before each pin
        s = times(0.22)
        place(y, house(s, r.uniform(150, 178), r.uniform(0.22, 0.34)) + 0.55 * noise(r, len(s), 500, 3500, 2) * np.exp(-s / 0.005), at)
        at += 0.085 + 0.055 * (np.sin(2 * np.pi * at / 0.55) > 0.3) + r.uniform(-0.006, 0.006)
    for k, pin in enumerate((0.42, 0.97, 1.52, 2.07, 2.66)):
        s = times(min(0.9, dur - pin))
        power = 0.75 + 0.12 * k
        place(y, house(s, 78 * 1.06 ** k, power) + power * (tone(sweep(s, 120, 45, 0.04), (1, 0.5)) * np.exp(-s / 0.12) + 0.5 * noise(r, len(s), 200, 3000, 2) * np.exp(-s / 0.012)), pin)
    groan = tone(52 * (1 + 0.06 * np.sin(2 * np.pi * t / 0.55)) * (1 + 0.02 * noise(r, n, 0, 30, 1)), [1 / k ** 0.6 for k in range(1, 22)])
    y += 0.13 * groan * (0.6 + 0.4 * np.sin(2 * np.pi * t / 0.55)) * np.minimum(1, t / 0.2) * np.minimum(1, (dur - t) / 0.4)
    y += 0.10 * noise(r, n, 90, 900, 2) * np.minimum(1, t / 0.2) * np.minimum(1, (dur - t) / 0.4)
    return finish(room(soft(y, 1.8), "lock", 1.8, 0.35, 2200), -2.0, fout=0.2)


def lock_clunk():
    """One bolt of the giant lock slides, and slams open."""
    r = rng("lock_clunk")
    t = times(1.6)
    n = len(t)
    y = 0.35 * noise(r, n, 200, 2200, 2) * np.clip(t / 0.13, 0, 1) ** 2 * (t < 0.13)
    for at, power, f in ((0.13, 1.0, 66.0), (0.31, 0.36, 84.0)):  # and bounces once
        s = times(1.6 - at)
        hit = house(s, f) + 1.7 * tone(sweep(s, 135, 31, 0.07), (1, 0.55, 0.3)) * env(s, 0.002, 0.28)
        hit += 1.1 * noise(r, len(s), 150, 5000, 2) * np.exp(-s / 0.014) + 0.35 * brass(s, 311.0, 0.35, 0.5, 1.62)
        place(y, power * hit, at)
    return finish(room(soft(y, 2.3), "clunk", 2.4, 0.45, 2400), -1.0, fout=0.35)


def giant_break():
    """The blade cracks, holds for a moment, and snaps; what is left of it rings."""
    r = rng("giant_break")
    dur = 3.0
    t = times(dur)
    n = len(t)
    y = np.zeros(n)
    for at, power in ((0.0, 0.45), (0.09, 0.3), (0.24, 1.0)):
        s = times(dur - at)
        crack = 1.7 * noise(r, len(s), 300, 9000, 2) * np.exp(-s / 0.016) + 1.6 * tone(sweep(s, 170, 32, 0.08), (1, 0.6, 0.3)) * env(s, 0.002, 0.3)
        place(y, power * (crack + 0.8 * crackle(r, s, 160, 400, 6000, 0.003) * np.exp(-s / 0.15)), at)
    y = soft(y, 2.2)
    s = times(dur - 0.24)
    ring = np.zeros(len(s))
    for f, a, d in ((82.4, 0.9, 1.3), (164.0, 0.8, 1.2), (233.1, 1.0, 1.15), (331.0, 0.8, 1.0), (466.0, 0.6, 0.85), (642.0, 0.6, 0.75), (912.0, 0.45, 0.6), (1289.0, 0.35, 0.45), (1822.0, 0.25, 0.33), (2637.0, 0.2, 0.25)):
        fall = f * (1 - 0.05 * np.minimum(1, s / 2.5))
        ring += a * (np.sin(phase(fall)) + 0.7 * np.sin(phase(fall * 1.006) + f)) * np.exp(-s / d)
    place(y, 0.24 * ring * np.minimum(1, s / 0.004), 0.24)
    for _ in range(22):  # splinters as big as cars
        at = 0.45 + 2.0 * r.random() ** 1.3
        place(y, 0.09 * r.uniform(0.3, 1.0) * brass(times(0.4), r.uniform(700, 2600), 0.08, 0.6), at)
    return finish(room(y, "break", 3.2, 0.42, 3000), -0.8, fout=0.5)


# ---------- Jupiter 2011: outside, alone ----------

def airlock():
    """The outer door: a bolt, the air leaves and takes the sound with it, a last clunk through the boots."""
    r = rng("airlock")
    t = times(0.9)
    n = len(t)
    thin = np.exp(-np.maximum(0, t - 0.08) / 0.17) * np.clip((t - 0.05) / 0.03, 0, 1)
    y = 0.55 * noise(r, n, 2200, 8000, 2) * thin ** 1.6 + 0.5 * noise(r, n, 500, 2200, 2) * thin + 0.25 * noise(r, n, 120, 500, 2) * thin ** 0.5
    for at, power, dull in ((0.0, 1.0, 3500), (0.66, 0.8, 500)):
        s = times(0.9 - at)
        hit = 1.4 * tone(sweep(s, 125, 52, 0.04), (1, 0.45)) * env(s, 0.002, 0.07) + partial_bank(s, [(205, 0.7, 0.06), (430, 0.4, 0.04), (870, 0.2, 0.03)])
        place(y, power * shape(hit * np.minimum(1, s / 0.0015) + 0.7 * noise(r, len(s), 200, 4000, 2) * np.exp(-s / 0.01), 0, dull, 1), at)
    return finish(soft(y, 1.5), -3.0, fout=0.08)


def breath():
    """In, and out again, with glass right before the mouth."""
    r = rng("breath")
    t = times(2.0)
    n = len(t)
    def air(peaks, f, g):  # noise through a throat
        x = sum(a * noise(r, n, c - w, c + w, 1) for c, w, a in peaks)
        return x * np.interp(t, f, g) * (1 + 0.15 * noise(r, n, 0, 18, 1))
    y = air([(1250, 350, 1.0), (2700, 600, 0.7), (4300, 900, 0.3)], [0, 0.10, 0.55, 0.80, 0.90, 2], [0, 0.12, 0.62, 0.45, 0, 0])
    y += air([(560, 220, 1.0), (1500, 400, 0.55), (2500, 500, 0.25)], [0, 1.02, 1.14, 1.35, 1.93, 2], [0, 0, 1.0, 0.65, 0, 0])
    y = y + 0.5 * shape(y, 180, 420, 2)
    place(y, click(r, 0.35, 380), 0.93)  # the valve
    return finish(echo(y, 0.0071, 0.4, 3, 2500), -8.0, fin=0.03, fout=0.06)


def flatline():
    """Two beats of a monitor, then one long note."""
    r = rng("flatline")
    t = times(2.2)
    on = np.zeros(len(t))
    for start, stop in ((0.02, 0.11), (0.60, 2.17)):
        on = np.maximum(on, np.clip((t - start) / 0.006, 0, 1) * np.clip((stop - t) / (0.02 if stop < 1 else 0.7), 0, 1))
    y = tone(np.full(len(t), 987.8), (1, 0.10, 0.05)) * on + 0.006 * noise(r, len(t), 400, 3000)
    return finish(echo(y, 0.09, 0.18, 2, 2000), -10.0, fout=0.05)


def shard():
    """A living key throws a splinter of brass: a bright, short clink."""
    r = rng("shard")
    t = times(0.26)
    y = sum(a * np.sin(2 * np.pi * f * t) * env(t, 0.001, d) for f, a, d in ((2350, 1.0, 0.045), (3720, 0.6, 0.03), (5480, 0.35, 0.02), (1240, 0.4, 0.03)))
    y += 0.6 * noise(r, len(t), 2500, 9000, 2) * env(t, 0.001, 0.02)
    return finish(y, -4.0)


SOUNDS = [call, bite, heartbeat, spit, shard, rail_charge, rail_fire, shield_down, bubble, sting, step, canopy, latch, power, engine_loop, boost_loop, pulse, repeater, cannon, scatter, shield_hit, hull_hit,
          hit_confirm, impact, explosion, crash, lock_warning, count, go, ui_move, ui_accept,
          ui_back, win, lose, whoosh, combo, alarm, locked, turret, roar, screech, rumble, siren, bells,
          static_burst, radio_open, mumble_a, mumble_b, mumble_c, key_jingle, key_snap, key_bite, key_clang,
          key_scream, key_jam, giant_call, lock_turn, lock_clunk, giant_break, airlock, breath, flatline]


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


def blank(seconds=LONG):
    return np.zeros((2, int(round(seconds * SR))))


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



# ---------- music of Jupiter 2011 ----------
# Two layers of one piece: 24 bars at 120, so that its clock ticks real seconds.
# The top voice creeps up over the six chords, E to B flat, and the loop drops it back.

BEAT2 = 0.5
LONG2 = 24 * 4 * BEAT2
DREAD = [(28, (52, 55, 59, 64)), (28, (52, 55, 60, 64)), (29, (53, 57, 60, 65)), (28, (51, 57, 59, 66)), (31, (55, 58, 62, 67)), (34, (55, 58, 64, 70))]


def quiet_down(y, drive):
    """Rounds off the peaks of a mix."""
    return np.tanh(drive * y / np.max(np.abs(y))) / np.tanh(drive)


def music_dread():
    """A clock, a music box that is out of tune, and a radio nobody answers."""
    y = blank(LONG2)
    r = rng("dread")
    for c, (low, keys) in enumerate(DREAD):
        at = c * 8.0 - 1.5
        t = times(11.0)
        e = swell(11.0, 3.0, 3.0)
        slow = 0.5 + 0.5 * np.sin(2 * np.pi * t / 5.5 + c)
        for pan, f in ((-0.5, hertz(low + 12) * 0.9965), (0.5, hertz(low + 12) * 1.0035), (0.0, hertz(28))):
            x = tone(f + 0 * t, (1, 0.6, 0.35)) + slow * tone(f + 0 * t, (0, 0, 0, 0.3, 0.26, 0.2, 0.2, 0.12, 0.1))
            add(y, x * e, at, pan, 0.10)
        for k, key in enumerate((keys[0], keys[3])):  # bowed, thin, sliding into place
            f = hertz(key + 12) * (1 - 0.02 * np.exp(-t / 1.2) + 0.002 * np.sin(2 * np.pi * (0.31 + 0.1 * k) * t))
            add(y, (tone(f, (1, 0.15, 0.2)) + tone(f * 1.007, (0.8, 0.1, 0.1))) * e * (0.35 + 0.65 * slow), at, 0.7 - 1.4 * k, 0.016)
    # Tick, tock: a key on a table edge. Every so often one is missing.
    for beat in range(96):
        if beat in (31, 62, 63, 95):
            continue
        t = times(0.12)
        x = brass(t, 1975.5 if beat % 2 == 0 else 1480.0, 0.016, 0.7) + 0.5 * noise(r, len(t), 1500, 6000, 2) * np.exp(-t / 0.002)
        add(y, x, beat * BEAT2, 0.25 * (-1) ** beat, 0.055 * (1.0 + 0.35 * np.sin(2 * np.pi * beat / 32)))
        if beat % 8 == 5:
            add(y, x, (beat + 0.5) * BEAT2, -0.4, 0.028)
    # The music box: bar, beat, key
    for bar, beat, key in ((1, 0, 76), (1, 1, 83), (1, 2, 82), (1, 3, 83), (2, 2, 79), (3, 0, 77), (3, 2, 76), (6, 0, 76), (6, 1, 84), (6, 2, 82), (6, 3, 79), (7, 2, 77),
                           (9, 0, 77), (9, 1, 84), (9, 2, 83), (9, 3, 84), (10, 2, 81), (11, 0, 77), (13, 0, 78), (13, 1.5, 75), (14, 0, 81), (14, 3, 83), (17, 0, 79), (17, 1, 86), (17, 2, 85), (17, 3, 86), (18, 2, 82), (19, 0, 79),
                           (20, 0, 82), (20, 1, 88), (20, 2, 85), (21, 0, 82), (21, 2, 79), (22, 1, 77)):
        t = times(2.6)
        f = hertz(key) * 2 ** (r.uniform(-22, 14) / 1200)
        x = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.6) + 0.7 * np.sin(2 * np.pi * f * 1.008 * t) * np.exp(-t / 0.5)
        x += 0.35 * np.sin(2 * np.pi * f * 2.756 * t) * np.exp(-t / 0.12) + 0.15 * np.sin(2 * np.pi * f * 5.404 * t) * np.exp(-t / 0.04)
        add(y, x * np.minimum(1, t / 0.002), (bar * 4 + beat) * BEAT2 + r.uniform(0.0, 0.016), r.uniform(-0.5, 0.5), 0.060)
    # Far away
    for who, at, pan, power in ((mumble_a, 10.1, -0.8, 0.034), (mumble_b, 25.6, 0.8, 0.034), (mumble_a, 41.2, 0.5, 0.055)):
        add(y, who(), at, pan, power)
    for at, length, pan in ((9.0, 3.4, -0.8), (24.4, 3.0, 0.8), (40.0, 3.6, 0.5)):
        t = times(length)
        add(y, noise(r, len(t), 700, 3000, 2) * swell(length, 1.0, 1.2) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.7 * t)), at, pan, 0.008)
    return hall(y, "dread", 4.5, 0.6, 2800)


def music_vault():
    """The fight, on top of music_dread: drums made of locks and keys, a bass that grinds, a choir that climbs.
    Bars 0-7 drive, 8-11 add the choir, 12-15 hold their breath, 16-23 give everything."""
    y = blank(LONG2)
    drums = blank(LONG2)
    r = rng("vault")
    step_time = BEAT2 / 4

    t = times(0.8)
    kick = tone(sweep(t, 150, 43, 0.035), (1, 0.45, 0.15)) * np.exp(-t / 0.17) + 0.5 * noise(r, len(t), 500, 3000, 2) * np.exp(-t / 0.004)
    t = times(0.5)
    bolt = house(t, 196.0, 0.5) + 0.35 * brass(t, 493.9, 0.09, 0.6, 1.62) + 0.9 * noise(r, len(t), 500, 5000, 2) * np.exp(-t / 0.022)
    t = times(2.0)
    slam = 1.3 * tone(sweep(t, 125, 36, 0.06), (1, 0.6, 0.3)) * np.exp(-t / 0.35) + house(t, 73.4) + 0.8 * noise(r, len(t), 150, 3500, 2) * np.exp(-t / 0.02)
    t = times(0.4)
    toms = [house(t, f, 0.7) + 0.8 * tone(sweep(t, f * 1.5, f, 0.03)) * np.exp(-t / 0.1) for f in (98.0, 123.5, 146.8, 164.8)]
    t = times(0.09)
    shakes = [sum(brass(t, f * r.uniform(0.95, 1.05), 0.011, 0.8) for f in (2637.0, 3520.0, 4186.0)) * 0.3 + 0.4 * noise(r, len(t), 5000, 11000, 2) * np.exp(-t / 0.010) for _ in range(6)]

    accents = (0, 3, 6, 10, 13)
    for bar in range(24):
        part = 0 if bar < 8 else 1 if bar < 12 else 2 if bar < 16 else 3
        start = bar * 4 * BEAT2
        fill = bar in (7, 11, 19, 23)
        if bar % 4 == 0:
            add(drums, slam, start, 0, 0.55)
        if part == 2:  # the clock of music_dread and a heart are left
            if bar < 15:
                for s in (0, 3):
                    add(drums, kick, start + s * step_time, 0, 0.42 if s == 0 else 0.28)
                add(drums, bolt, start + 12 * step_time, 0.2, 0.18)
            if bar % 2 == 1 and bar < 15:
                add(drums, toms[0], start + 10 * step_time, -0.4, 0.25)
            if bar == 15:  # and it all comes back
                for s in range(16):
                    add(drums, toms[s // 4], start + s * step_time, 0.3 * (-1) ** s, 0.10 + 0.018 * s)
        else:
            beats = (0, 4, 8, 12, 14) if part == 3 else (0, 3, 6, 10) if bar % 2 == 0 else (0, 3, 6, 10, 13)
            for s in beats:
                if not (fill and s >= 10):
                    add(drums, kick, start + s * step_time, 0, 0.50 if s == 0 else 0.38)
            for s in (4, 12):
                if not (fill and s == 12):
                    add(drums, bolt, start + s * step_time, 0.12, 0.34)
            if bar % 2 == 1:
                add(drums, bolt, start + 15 * step_time, -0.3, 0.13)
            for s, which in ((7, 2), (9, 1)) if bar % 4 in (1, 2) else ((11, 3), (14, 0)):
                add(drums, toms[which], start + s * step_time, 0.5 - 0.3 * which, 0.20)
            if fill:
                for n, s in enumerate((10, 11, 12, 13, 14, 15)):
                    add(drums, toms[(3 - n // 2) if bar != 23 else min(3, n // 2 + 1)], start + s * step_time, 0.6 - 0.24 * n, 0.24 + 0.03 * n)
            for s in range(16):
                hard = 1.0 if s % 4 == 2 else 0.55 if s % 2 == 0 else 0.32
                add(drums, shakes[r.integers(0, 6)], start + s * step_time + r.uniform(0, 0.004), 0.45 * np.sin(1.3 * s + bar), 0.10 * hard * (1.0 if part else 0.75))

    # The bass: every sixteenth, leaning on 3-3-4-3-3
    figure = (0, 0, 12, 1, 0, 0, 7, 0, 0, 12, 1, 0, 0, 6, 0, 0)
    turn = (0, 0, 12, 1, 0, 0, 7, 0, 0, 12, 13, 12, 7, 6, 3, 1)
    bass = blank(LONG2)
    for bar in range(24):
        root = DREAD[bar // 4][0]
        if 12 <= bar < 16:  # one long growl for each bar of the breath
            t = times(2.3)
            f = hertz(root + (0, 1, 0, 3)[bar - 12]) * (1 + 0.004 * np.sin(2 * np.pi * 5 * t))
            x = spoken(f, [(200 + 700 * np.sin(np.pi * t / 2.3), 200, 1.0), (90, 80, 1.2)], 2000.0)
            add(bass, soft(x, 2.5) * swell(2.3, 0.15, 0.7), bar * 2.0, 0, 0.17)
            continue
        for s in range(16):
            on = s in accents
            key = root + (turn if bar % 4 == 3 else figure)[s]
            length = 0.20 if on else 0.115
            t = times(length)
            wide = (1000 if on else 950) * (1 + 0.5 * (bar % 4) / 3) * (1.35 if bar >= 16 else 1.0)
            f = hertz(key) + 0 * t
            x = tone(f, [1 / k / (1 + (k * f[0] / wide) ** 2) for k in range(1, 30)]) + 0.6 * tone(f * 1.006, [1 / k / (1 + (k * f[0] / wide) ** 2) for k in range(1, 30)])
            x = soft(x, 3.2 if on else 2.8) * np.minimum(1, t / 0.003) * np.minimum(1, (length - t) / 0.03) * np.exp(-t / 0.22)
            add(bass, x, bar * 2.0 + s * step_time, 0, 0.62 if on else 0.54)
    y += bass

    # Choir and organ
    pad = blank(LONG2)
    for c, (low, keys) in enumerate(DREAD):
        power = (0.35, 0.6, 1.0, 0.9, 1.0, 1.2)[c]
        t = times(8.9)
        e = swell(8.9, 0.5 if c >= 2 else 2.5, 0.9) * (0.7 + 0.3 * t / 8.9)
        for k, key in enumerate(keys):
            for voice in range(2):
                drift = 1 + 0.004 * np.sin(2 * np.pi * (4.7 + 0.35 * voice + 0.2 * k) * t + k) * np.minimum(1, t / 1.5) + 0.003 * (voice * 2 - 1)
                x = spoken(hertz(key) * drift, [(520 + 180 * t / 8.9, 130, 1.0), (980 + 180 * t / 8.9, 160, 0.6), (2600, 300, 0.16)], 3300.0)
                add(pad, x / np.sqrt(np.mean(x ** 2)) * e, c * 8.0 - 0.1, (voice * 2 - 1) * (0.3 + 0.15 * k), 0.034 * power)
            add(pad, tone(hertz(key) + 0 * t, (1, 0.7, 0.2, 0.45, 0, 0.2, 0, 0.16)) * e, c * 8.0 - 0.1, 0.4 - 0.27 * k, 0.018 * power)
    # In the last eight bars the organ runs up and up
    for bar in range(16, 24):
        keys = DREAD[bar // 4][1]
        for s in range(16):
            key = keys[(s + s // 4) % 4] + 12 * (s // 8) + (12 if bar % 2 else 0)
            t = times(0.22)
            add(pad, tone(hertz(key) + 0 * t, (1, 0.5, 0.35, 0.3, 0.1, 0.12)) * np.exp(-t / 0.07) * np.minimum(1, t / 0.004), bar * 2.0 + s * step_time, 0.6 * np.sin(s * 0.8), 0.050 * (0.7 + 0.5 * (bar - 16) / 7))
    # Drawn breath before the big entries
    for end, length in ((8, 3.0), (16, 3.5), (24, 4.0)):
        t = times(length)
        up = t / length
        add(pad, noise(r, len(t), 900, 6000, 2) * up ** 3 * np.minimum(1, (length - t) / 0.03), end * 2.0 - length, 0, 0.05)
        add(pad, tone(sweep(length - t, 1318.5, 330, 1.2), (1, 0.3, 0.2)) * up ** 3 * np.minimum(1, (length - t) / 0.03), end * 2.0 - length, 0, 0.03)

    # The bass and the choir step back for a kick
    duck = np.ones(y.shape[1])
    dip = 1 - 0.32 * np.exp(-times(0.35) / 0.08)
    for bar in range(24):
        for s in (0, 4, 8, 12):
            i = int(round((bar * 2.0 + s * step_time) * SR))
            duck[i:i + len(dip)] *= dip[:len(duck) - i]
    y = hall(y, "bass", 0.9, 0.12, 2500) * duck + hall(pad, "choir", 3.6, 0.55, 3600) * duck + hall(drums, "locks", 1.5, 0.30, 4200)
    return quiet_down(y, 2.3)


MUSIC = [music_calm, music_pulse, music_drums, music_hall, music_dread, music_vault]


def write_music(name, x, quality=4):
    """Needs ffmpeg."""
    x = x / np.max(np.abs(x)) * 0.8
    pcm = np.round(x.T * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(quality), os.path.join(OUT, name + ".ogg")], input=pcm, check=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]  # names, or nothing for all
    for fn in SOUNDS:
        if not wanted or fn.__name__ in wanted:
            write(fn.__name__, fn())
    for fn in MUSIC:
        if not wanted or fn.__name__ in wanted:
            write_music(fn.__name__, fn(), 2 if fn in (music_dread, music_vault) else 4)
