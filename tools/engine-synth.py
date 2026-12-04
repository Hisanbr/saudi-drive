#!/usr/bin/env python3
"""Engine loops made in code (v0.75: each car its own engine sound; no licences needed).

    python3 tools/engine-synth.py            # writes audio/eng-<id>-low.ogg + -high.ogg (needs numpy + ffmpeg)

Model: every cylinder firing is an impulse (each cylinder its own fixed strength + timing offset = the engine's
character, plus a little random per cycle) sent through the exhaust (a few damped resonances), plus a burst of
combustion noise, intake hiss and, for diesels, the injection "clatter" (very short 2-6 kHz clicks).
Everything is built over a whole number of engine cycles and filtered with circular FFT convolution, so each loop
repeats seamlessly. The low loop is made at LOW_RPM and the high loop at HIGH_RPM exactly; godot/scripts/engine_audio.gd
pitches them by rpm / that rpm (same crossfade as the recorded V8). Numbers per engine live in ENGINES below.
"""
import os, subprocess, sys, tempfile, zlib
import numpy as np

SR = 44100
LOW_RPM = 930.0
HIGH_RPM = 4830.0
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")

# cyl: cylinders · firing: crank angle (deg, over 720) of each firing · amp / off: per-cylinder strength + timing error (deg)
# res: exhaust resonances [Hz, decay /s, gain] · roar: combustion noise [low-pass Hz, gain] · hiss: intake noise gain
# clatter: diesel knock gain · drive: saturation · bright: high-loop extra brightness
ENGINES = {
    # Camry 2.4 / 2.5 four-cylinder: smooth, buzzy, mid-pitched
    "i4": dict(cyl=4, firing=[0, 180, 360, 540], amp=[1.0, 0.93, 0.97, 0.9], off=[0, 3, -2, 4],
               res=[[105, 30, 1.0], [230, 45, 0.7], [470, 80, 0.45], [980, 160, 0.22]],
               roar=[1600, 0.35], hiss=0.05, clatter=0.0, drive=1.6, bright=1.0),
    # small hatch 1.3-1.5 four-cylinder: thinner, raspier, higher resonances
    "i4s": dict(cyl=4, firing=[0, 180, 360, 540], amp=[1.0, 0.86, 0.95, 0.88], off=[0, 5, -3, 6],
                res=[[150, 38, 0.8], [330, 60, 0.75], [690, 110, 0.5], [1400, 210, 0.3]],
                roar=[2400, 0.45], hiss=0.08, clatter=0.0, drive=2.2, bright=1.25),
    # Land Cruiser-style big V8 (cross-plane, uneven firing gaps by bank): deep burble
    "v8t": dict(cyl=8, firing=[0, 90, 180, 270, 360, 450, 540, 630], amp=[1.0, 0.72, 0.9, 0.78, 0.97, 0.7, 0.88, 0.8],
                off=[0, 9, -4, 7, 2, -8, 5, -6],
                res=[[62, 18, 1.0], [140, 30, 0.8], [290, 55, 0.45], [610, 110, 0.2]],
                roar=[1100, 0.3], hiss=0.03, clatter=0.0, drive=1.8, bright=0.9),
    # Colorado 2.8 Duramax turbo diesel four: low, gruff, clattery at idle
    "d4": dict(cyl=4, firing=[0, 180, 360, 540], amp=[1.0, 0.9, 0.96, 0.86], off=[0, 4, -3, 5],
               res=[[80, 22, 1.0], [175, 40, 0.7], [380, 70, 0.4], [820, 140, 0.18]],
               roar=[900, 0.4], hiss=0.04, clatter=0.55, drive=2.0, bright=0.85),
}


def circ_filter(x, h):
    n = len(x)
    hh = np.zeros(n); m = min(n, len(h)); hh[:m] = h[:m]
    return np.real(np.fft.ifft(np.fft.fft(x) * np.fft.fft(hh)))


def bandpass(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    w = np.clip((f - lo * 0.7) / (lo * 0.3 + 1e-9), 0, 1) * np.clip((hi * 1.3 - f) / (hi * 0.3), 0, 1)
    return np.fft.irfft(X * w, len(x))


def lowpass(x, fc):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(X / np.sqrt(1 + (f / fc) ** 4), len(x))


def make(E, rpm, high, seed):
    rng = np.random.default_rng(seed)
    cyc = int(round(SR * 120.0 / rpm))       # samples per engine cycle (2 revolutions)
    ncyc = max(1, int(round(2.4 * SR / cyc)))
    n = cyc * ncyc
    deg = cyc / 720.0                        # samples per crank degree
    exc = np.zeros(n)
    env = np.zeros(n)                        # firing envelope for the noises
    clk = np.zeros(n)
    tk = np.arange(int(0.03 * SR)) / SR
    for c in range(ncyc):
        for i, a in enumerate(E["firing"]):
            j = rng.normal(0, 1.2)
            p = int(round(c * cyc + (a + E["off"][i] + j) * deg)) % n
            amp = E["amp"][i] * (1 + rng.normal(0, 0.06))
            exc[p] += amp
            idx = (p + np.arange(len(tk))) % n
            env[idx] += amp * np.exp(-tk * (90 if high else 60))
            if E["clatter"] > 0:
                ck = (p + int(rng.integers(0, 12)) + np.arange(int(0.006 * SR))) % n
                clk[ck] += amp * np.exp(-np.arange(len(ck)) / SR * 900) * rng.normal(0, 1, len(ck))
    t = np.arange(int(0.25 * SR)) / SR
    h = np.zeros_like(t)
    for f0, d, g in E["res"]:
        f1 = f0 * (1.12 if high else 1.0)
        h += g * np.sin(2 * np.pi * f1 * t) * np.exp(-t * d * (1.4 if high else 1.0))
    y = circ_filter(exc, h)
    y /= np.max(np.abs(y)) + 1e-9
    noise = rng.normal(0, 1, n)
    roar = lowpass(noise * env, E["roar"][0] * (1.6 * E["bright"] if high else 1.0))
    roar /= np.max(np.abs(roar)) + 1e-9
    y += roar * E["roar"][1] * (1.5 if high else 1.0)
    hiss = bandpass(rng.normal(0, 1, n), 1500, 6000)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    y += hiss * E["hiss"] * (2.0 if high else 1.0)
    if E["clatter"] > 0:
        ck = bandpass(clk, 1800, 6500); ck /= np.max(np.abs(ck)) + 1e-9
        y += ck * E["clatter"] * (0.45 if high else 1.0)
    y = np.tanh(y * E["drive"] * (1.3 if high else 1.0))
    y = y / (np.max(np.abs(y)) + 1e-9) * 0.89
    return y.astype(np.float32), SR * 120.0 / cyc


def write_ogg(path, y):
    with tempfile.NamedTemporaryFile(suffix=".f32", delete=False) as f:
        f.write(y.tobytes()); raw = f.name
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", raw,
                    "-c:a", "libvorbis", "-q:a", "4", path], check=True)
    os.unlink(raw)


if __name__ == "__main__":
    only = sys.argv[1:]
    for k, E in ENGINES.items():
        if only and k not in only:
            continue
        for tag, rpm, hi in (("low", LOW_RPM, False), ("high", HIGH_RPM, True)):
            y, real = make(E, rpm, hi, zlib.crc32((k + tag).encode()))
            p = os.path.join(OUT, "eng-%s-%s.ogg" % (k, tag))
            write_ogg(p, y)
            print("%s: %.1f s at %.0f rpm -> %s" % (k, len(y) / SR, real, os.path.basename(p)))
