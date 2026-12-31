#!/usr/bin/env python3
"""Build the interface sounds of the game.

Usage: python3 build_sfx.py <output folder>

Every sound is synthesised here from sines, triangle-like partials and
filtered noise. There are no samples and no downloads, so the licence is clean.
The output is deterministic: the same script always writes the same bytes.

Format: 44.1 kHz, 16-bit, mono WAV, peak-normalised to -6 dBFS.
Standard library only.
"""

import math
import os
import random
import struct
import sys
import wave

SR = 44100
PEAK = 10 ** (-6.0 / 20.0)  # -6 dBFS
FADE_IN = 0.003
FADE_OUT = 0.005  # safety fade; the envelopes already end near silence
TWO_PI = 2.0 * math.pi


# ---------------------------------------------------------------- basics

def samples(dur):
    return int(round(dur * SR))


def silence(dur):
    return [0.0] * samples(dur)


def rng_for(name):
    """A fixed seed for each sound, stable between Python runs."""
    return random.Random(1000 + sum((i + 1) * ord(c) for i, c in enumerate(name)))


def mix(buf, src, at=0.0, gain=1.0):
    """Add src into buf at time `at` (seconds). Clips src to the buffer."""
    start = samples(at)
    end = min(len(buf), start + len(src))
    for i in range(start, end):
        buf[i] += gain * src[i - start]
    return buf


def tone(dur, f0, tau, amp=1.0, f1=None, sweep_tau=0.02, attack=0.0):
    """Sine with an exponential amplitude decay.

    With f1, the pitch moves from f0 to f1: f(t) = f1 + (f0 - f1) * exp(-t / sweep_tau).
    """
    out = []
    phase = 0.0
    for i in range(samples(dur)):
        t = i / SR
        f = f0 if f1 is None else f1 + (f0 - f1) * math.exp(-t / sweep_tau)
        env = amp * math.exp(-t / tau)
        if attack > 0.0 and t < attack:
            env *= 0.5 - 0.5 * math.cos(math.pi * t / attack)
        out.append(env * math.sin(phase))
        phase += TWO_PI * f / SR
    return out


def noise(dur, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(samples(dur))]


def decay(x, tau):
    return [v * math.exp(-(i / SR) / tau) for i, v in enumerate(x)]


def release(x, start, tau):
    """Extra exponential decay from `start` seconds, so the tail ends near silence."""
    s = samples(start)
    return [v if i < s else v * math.exp(-((i - s) / SR) / tau) for i, v in enumerate(x)]


# --------------------------------------------------------------- filters

def one_pole_lp(x, fc):
    a = 1.0 - math.exp(-TWO_PI * fc / SR)
    y, out = 0.0, []
    for v in x:
        y += a * (v - y)
        out.append(y)
    return out


def biquad_bp(x, fc, q):
    """Band-pass biquad (RBJ, 0 dB peak gain). fc is a number or a function of time."""
    moving = callable(fc)
    x1 = x2 = y1 = y2 = 0.0
    out = []
    b0 = a1 = a2 = 0.0
    for i, v in enumerate(x):
        if moving or i == 0:
            f = fc(i / SR) if moving else fc
            w0 = TWO_PI * f / SR
            alpha = math.sin(w0) / (2.0 * q)
            a0 = 1.0 + alpha
            b0 = alpha / a0
            a1 = -2.0 * math.cos(w0) / a0
            a2 = (1.0 - alpha) / a0
        y = b0 * v - b0 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, v
        y2, y1 = y1, y
        out.append(y)
    return out


def dc_block(x, fc=20.0):
    r = 1.0 - TWO_PI * fc / SR
    px = py = 0.0
    out = []
    for v in x:
        py = v - px + r * py
        px = v
        out.append(py)
    return out


# ------------------------------------------------------------ instruments

def marimba(freq, dur, rng, tau=0.12, amp=1.0, bell=0.0):
    """Fundamental + a 4x partial at 0.25 that decays 4x faster + a 5 ms onset click.

    `bell` adds weak, longer partials for the marimba+bell voices.
    """
    out = tone(dur, freq, tau, amp)
    mix(out, tone(dur, freq * 4.0, tau / 4.0, 0.25 * amp))
    click = decay(biquad_bp(noise(0.005, rng), 2200.0, 1.0), 0.0015)
    mix(out, click, gain=0.12 * amp)
    if bell > 0.0:
        mix(out, tone(dur, freq * 2.0, tau * 0.9, bell * amp))
        mix(out, tone(dur, freq * 3.0, tau * 0.6, bell * 0.5 * amp))
    return out


def small_bell(freq, dur, amp=1.0):
    """A tiny high bell that is silent at the end of `dur`."""
    tau = dur / 6.0
    out = tone(dur, freq, tau, amp)
    if freq * 2.76 < 12000.0:
        mix(out, tone(dur, freq * 2.76, tau * 0.5, 0.2 * amp))
    return out


# ----------------------------------------------------------------- sounds

def tap(rng):
    out = silence(0.020)
    mix(out, decay(biquad_bp(noise(0.020, rng), 3500.0, 1.4), 0.0026))
    mix(out, tone(0.020, 900.0, 0.003, 0.22))
    return out


def press(rng):
    out = tone(0.080, 320.0, 0.011, 1.0, f1=640.0, sweep_tau=0.012)
    mix(out, decay(biquad_bp(noise(0.006, rng), 2500.0, 1.0), 0.0015), gain=0.2)
    return out


def pop(rng):
    return tone(0.060, 500.0, 0.008, 1.0, f1=1100.0, sweep_tau=0.010)


def tick(rng):
    out = tone(0.025, 1800.0, 0.0029, 1.0)
    mix(out, tone(0.025, 1800.0 * 2.7, 0.0015, 0.25))
    mix(out, decay(biquad_bp(noise(0.004, rng), 2600.0, 1.2), 0.001), gain=0.2)
    return out


def whoosh(rng):
    dur = 0.320
    ratio = 2500.0 / 400.0
    body = biquad_bp(noise(dur, rng), lambda t: 400.0 * ratio ** (t / dur), 1.3)
    out = []
    for i, v in enumerate(body):
        x = i / len(body)
        sigma = 0.24 if x < 0.65 else 0.105  # bell shape, peak at 65 %
        out.append(v * math.exp(-0.5 * ((x - 0.65) / sigma) ** 2))
    return out


def land(rng):
    dur = 0.220
    out = tone(dur, 140.0, 0.034, 1.0, f1=70.0, sweep_tau=0.040)
    mix(out, decay(one_pole_lp(noise(0.012, rng), 1200.0), 0.004), gain=0.35)
    mix(out, tone(dur, 300.0, 0.020, 0.14))
    return out


def stamp(rng):
    dur = 0.260
    out = tone(dur, 110.0, 0.040, 1.0, f1=55.0, sweep_tau=0.035)
    burst = decay(biquad_bp(noise(0.030, rng), math.sqrt(1000.0 * 3000.0), 0.87), 0.006)
    mix(out, burst, gain=0.55)
    mix(out, tone(dur, 420.0, 0.016, 0.38))
    return out


def point(rng):
    dur = 0.450
    out = tone(dur, 1318.5, 0.075, 1.0)
    mix(out, tone(dur, 1975.5, 0.055, 0.5))
    mix(out, tone(dur, 2637.0, 0.035, 0.15))
    return out


def join(rng):
    out = silence(0.380)
    mix(out, marimba(392.0, 0.380, rng), at=0.0, gain=0.85)
    mix(out, marimba(523.25, 0.270, rng), at=0.110)
    return release(out, 0.200, 0.035)


def turn(rng):
    out = silence(0.600)
    mix(out, marimba(659.25, 0.600, rng, tau=0.12, bell=0.10), at=0.0, gain=0.85)
    mix(out, marimba(880.0, 0.470, rng, tau=0.17, bell=0.12), at=0.130)
    return release(out, 0.380, 0.050)


def sparkle(rng):
    dur = 0.700
    out = silence(dur)
    count = rng.randint(10, 14)
    starts = sorted([0.0] + [rng.uniform(0.03, dur - 0.125) for _ in range(count - 1)])
    for i, at in enumerate(starts):
        freq = 2500.0 * (6000.0 / 2500.0) ** rng.random()
        length = rng.uniform(0.060, 0.120)
        mix(out, small_bell(freq, length), at=at, gain=0.86 ** i)
    return out


def fanfare(rng):
    dur = 1.300
    out = silence(dur)
    c5, e5, g5, c6 = 523.25, 659.25, 783.99, 1046.5
    mix(out, marimba(c5, 0.6, rng, bell=0.12), at=0.000, gain=0.80)
    mix(out, marimba(e5, 0.6, rng, bell=0.12), at=0.080, gain=0.85)
    mix(out, marimba(g5, 0.6, rng, bell=0.12), at=0.160, gain=0.90)
    mix(out, marimba(c6, dur - 0.240, rng, tau=0.30, bell=0.15), at=0.240)
    for f in (c5, e5, g5):  # soft major chord under the held note
        mix(out, tone(dur - 0.240, f, 0.28, 0.13, attack=0.040), at=0.240)
    shimmer = ((0.62, 2093.0), (0.70, 3135.96), (0.77, 2637.02), (0.85, 4186.0),
               (0.93, 3135.96), (1.01, 5274.0))
    for i, (at, f) in enumerate(shimmer):  # gentle shimmer at the end
        mix(out, small_bell(f, 0.110 + 0.02 * rng.random()), at=at, gain=0.10 * 0.88 ** i)
    return release(out, 0.950, 0.070)


def error(rng):
    def soft_note(freq, length):
        note = silence(length)
        for k, a in ((1, 1.0), (3, -1.0 / 9.0), (5, 1.0 / 25.0)):  # triangle-like
            mix(note, tone(length, freq * k, 0.038, a, attack=0.006))
        return note

    out = silence(0.200)
    mix(out, soft_note(220.0, 0.200), at=0.0)
    mix(out, soft_note(174.6, 0.110), at=0.090, gain=0.9)
    return release(one_pole_lp(out, 1800.0), 0.150, 0.012)


SOUNDS = (
    ("tap", tap), ("press", press), ("pop", pop), ("tick", tick),
    ("whoosh", whoosh), ("land", land), ("stamp", stamp), ("point", point),
    ("join", join), ("turn", turn), ("sparkle", sparkle), ("fanfare", fanfare),
    ("error", error),
)


# ----------------------------------------------------------------- output

def finish(x):
    """DC block, 3 ms fade in, safety fade out, peak-normalise to -6 dBFS."""
    x = dc_block(x)
    n = len(x)
    fin, fout = samples(FADE_IN), samples(FADE_OUT)
    for i in range(min(fin, n)):
        x[i] *= 0.5 - 0.5 * math.cos(math.pi * i / fin)
    for i in range(min(fout, n)):
        x[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / fout)
    # Remove the mean that stays in a short sound. A flat subtraction puts a step
    # (a click) at both ends, so subtract a Hann-shaped curve that is zero at the ends.
    total = sum(x)
    for i in range(n):
        x[i] -= total / n * (1.0 - math.cos(TWO_PI * (i + 0.5) / n))
    peak = max(abs(v) for v in x) or 1.0
    return [v * PEAK / peak for v in x]


def write_wav(path, x):
    ints = [max(-32767, min(32767, int(round(v * 32767.0)))) for v in x]
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(struct.pack("<%dh" % len(ints), *ints))


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    out_dir = argv[1]
    os.makedirs(out_dir, exist_ok=True)
    total = 0
    for name, build in SOUNDS:
        path = os.path.join(out_dir, name + ".wav")
        write_wav(path, finish(build(rng_for(name))))
        size = os.path.getsize(path)
        total += size
        print("%-12s %7d bytes" % (name + ".wav", size))
    print("total        %7d bytes (%.1f KB)" % (total, total / 1024.0))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
