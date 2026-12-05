#!/usr/bin/env python3
"""v0.95 sound pack: real recordings (Freesound, CC0 unless noted) cut into the game's sounds.

    python3 tools/sound-pack.py          # downloads the previews (cache /tmp/sdz-snd), writes audio/*.ogg + *.wav (prints the rpm of each loop + horn loop offsets for js/cars.js)

Needs numpy + scipy + ffmpeg (libvorbis) and internet to cdn.freesound.org (the HQ previews; no login needed).
Every source, time cut and rpm is listed below, so the pack can be rebuilt or retuned at any time.

Engine loops: a steady piece of a recording is "pitch-flattened" (its firing frequency is tracked and the piece is resampled
so it stays at exactly one rpm), then cut to a whole number of engine cycles and crossfaded into itself, so it loops
seamlessly. godot/scripts/engine_audio.gd plays all loops of a car, each pitched by rpm / its own rpm, and crossfades the
two nearest. hz = the harmonic family followed (a strong line in the spectrum), rpm = hz * mul.
"""
import json, os, re, subprocess, sys, urllib.request
import numpy as np
import scipy.signal as S

SR = 44100
CACHE = "/tmp/sdz-snd"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")

SRC = {   # freesound id: (title, author, licence)
    628547: ("Toyota Matrix exterior chimes, car start, idle, drive away, return, idle off", "MixMessiah", "CC0"),
    183654: ("DynoJet Scion FR-S", "dezoris", "CC0"),
    128160: ("Diesel Truck Idling Front", "ibirdfilm", "CC0"),
    637914: ("truck big diesel engine work up a hill sustained rev", "kyles", "CC0"),
    406885: ("truck diesel start idle nearby and pull away slow", "kyles", "CC0"),
    451666: ("school bus truck ext idle engine close shut off", "kyles", "CC0"),
    610774: ("Crown Victoria Startup and idle", "Therancher01", "CC0"),
    195994: ("Car Turn Signal Blinker Left and Right", "ProductionNow", "CC0"),
    36838: ("click-seatbelt-1-cs", "csproductions", "CC0"),
    629306: ("Take seatbelt off", "greatsoundstube", "CC0"),
    629324: ("gear select", "greatsoundstube", "CC0"),
    689226: ("Car door closing from inside 2", "zoombackcamera", "CC0"),
    384412: ("Turning off engine & removing the car key", "Caitlin_100", "CC0"),
    505322: ("S63 AMG Horn Honking", "marcelweiss", "CC0"),
    871628: ("Car Horn Skoda Fabia", "innov8_Music", "CC0"),
    198837: ("'36 Chevy Truck Horn", "bone666138", "CC BY 4.0"),
    371853: ("J1 Car Horn", "Iamgiorgio", "CC0"),
    66586: ("car horn 2x", "zerolagtime", "CC0"),
}

# engine loops per car: (name, source, centre s, length s, hz, mul)
LOOPS = {
    "cam": [  # Toyota Camry 4-cyl: warm idle of a Toyota 1.8 four, then a full-throttle dyno pull of a Toyota/Subaru 2.0 four
        ("cam-0", 628547, 51.0, 3.0, 49.8, 15),     # 747 rpm idle
        ("cam-1", 183654, 3.0, 0.7, 65.0, 30),       # ~1950
        ("cam-2", 183654, 8.2, 0.6, 104.0, 30),      # ~3100
        ("cam-3", 183654, 13.0, 0.6, 147.0, 30),     # ~4400
        ("cam-4", 183654, 17.5, 0.5, 193.0, 30),     # ~5800
        ("cam-5", 183654, 21.0, 0.5, 229.0, 30),     # ~6900
    ],
    "dsl": [  # Chevrolet Colorado turbo diesel: diesel truck idle, then a diesel working up a hill (steady, under load)
        ("dsl-0", 128160, 10.0, 3.0, 42.6, 15),      # ~640 rpm idle
        ("dsl-1", 637914, 8.0, 1.6, 84.8, 30),       # ~2540 (load)
    ],
}
# one-shots: (name, source, from s, to s, fade in, fade out, peak dB)
SHOTS = [
    ("start-cam", 628547, 16.40, 18.40, 0.01, 0.45, -3),   # crank 16.45 -> catch ~17.3 -> flare -> idle
    ("stop-cam", 628547, 68.55, 69.45, 0.05, 0.25, -6),
    ("start-dsl", 406885, 1.20, 3.70, 0.05, 0.5, -3),      # crank -> catch ~2.9
    ("stop-dsl", 451666, 12.00, 13.20, 0.08, 0.3, -6),
    ("start-v8", 610774, 2.35, 4.40, 0.02, 0.5, -3),       # crank -> catch ~3.05 -> flare
    ("tick", 195994, 0.695, 0.80, 0.002, 0.03, -3),
    ("tock", 195994, 1.025, 1.13, 0.002, 0.03, -3),
    ("stalk", 195994, 0.32, 0.47, 0.002, 0.05, -3),
    ("belt-on", 36838, 0.36, 0.56, 0.01, 0.04, -3),
    ("belt-off", 629306, 0.24, 0.78, 0.01, 0.1, -4),
    ("gear", 629324, 0.29, 0.66, 0.01, 0.08, -4),
    ("door", 689226, 1.38, 1.85, 0.005, 0.12, -3),
    ("key", 384412, 1.555, 1.70, 0.003, 0.04, -4),
    ("horn-car", 371853, 1.75, 2.30, 0.01, 0.04, -3),      # traffic horns
    ("horn-car2", 66586, 0.0, 0.82, 0.005, 0.05, -3),
    ("horn-truck", 198837, 0.02, 0.62, 0.005, 0.05, -3),
]
# held horns (attack + looping sustain): (name, source, attack from, sustain from, sustain to)
HORNS = [
    ("horn-cls", 505322, 2.285, 2.42, 2.90),
    ("horn-cam", 871628, 0.300, 0.37, 0.52),
    ("horn-dsl", 198837, 0.915, 1.05, 2.15),
]


def fetch(i):
    os.makedirs(CACHE, exist_ok=True)
    p = os.path.join(CACHE, "%d.mp3" % i)
    if not os.path.exists(p):
        page = urllib.request.urlopen("https://freesound.org/s/%d/" % i, timeout=60).read().decode("utf8", "ignore")
        u = re.search(r"https://cdn\.freesound\.org/previews/\d+/%d_\d+-hq\.mp3" % i, page).group(0)
        open(p, "wb").write(urllib.request.urlopen(u, timeout=120).read())
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", p, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def write_ogg(name, y, q=5):
    y = np.clip(y, -1, 1)
    p = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), p], input=y.astype(np.float32).tobytes(), check=True)
    return os.path.getsize(p)


def write_wav(name, y):
    """loops + horns are WAV: an exact sample count (Ogg adds padding at the end, which clicks in a loop)"""
    import scipy.io.wavfile as W
    p = os.path.join(OUT, name + ".wav")
    W.write(p, SR, (np.clip(y, -1, 1) * 32767).astype(np.int16))
    return os.path.getsize(p)


def hp(y, f=22):
    b, a = S.butter(2, f / (SR / 2), "high")
    return S.filtfilt(b, a, y)


def track(x, hz, hop=256, n=4096):
    """firing-frequency track near hz (+-12 %), one value per sample"""
    f, t, Z = S.stft(x, SR, nperseg=n, noverlap=n - hop, boundary=None, padded=False)
    M = np.log(np.abs(Z) + 1e-7); df = f[1]
    cands = np.linspace(hz * 0.88, hz * 1.12, 241)
    sc = np.zeros((len(cands), M.shape[1]))
    for i, c in enumerate(cands):
        ks = [k for k in range(1, 13) if k * c < 3000]
        for k in ks:
            j = k * c / df; j0 = int(j); w = j - j0
            sc[i] += (1 - w) * M[j0] + w * M[j0 + 1]
        sc[i] /= len(ks)
    tr = cands[np.argmax(sc, 0)]
    tr = S.medfilt(tr, 9)
    if len(tr) > 31:
        tr = S.savgol_filter(tr, 31, 2)
    tt = t  # frame centres
    return np.interp(np.arange(len(x)) / SR, tt, tr)


def make_loop(x, c, L, hz, mul):
    pad = 0.25
    a, b = int((c - L / 2 - pad) * SR), int((c + L / 2 + pad) * SR)
    seg = x[a:b]
    f = track(seg, hz)
    ref = float(np.median(f[int(pad * SR):-int(pad * SR)]))
    rpm = ref * mul
    # cycle (720 deg) = 120 / rpm s; make it a whole number of samples
    P = int(round(SR * 120.0 / rpm)); rpm = SR * 120.0 / P; ref = rpm / mul
    ph = np.cumsum(f) / SR                       # in "hz cycles"
    tau_ph = np.arange(0, ph[-1], ref / SR)      # uniform phase at the reference frequency
    y = np.interp(np.interp(tau_ph, ph, np.arange(len(seg))), np.arange(len(seg)), seg)
    X = P if P > 0.03 * SR else int(np.ceil(0.03 * SR / P)) * P     # crossfade = whole cycles, >= 30 ms
    n = int((len(y) - 2 * X - int(pad * SR)) // P)
    n = max(2, min(n, int(L * SR / P)))
    s0 = X + int(pad * SR * 0.5)
    # level flattening: a dyno pull gets louder as it climbs, which would pulse once per loop
    env = np.sqrt(S.savgol_filter(y ** 2, int(0.12 * SR) | 1, 1).clip(1e-9))
    y = y / env * np.median(env)
    # loop length near n cycles where the end matches the start best (no dip at the seam)
    Ls, best = n * P, -2.0
    for d in range(-P // 3, P // 3 + 1, 4):
        e = n * P + d
        if s0 + e > len(y) or e < 2 * X:
            continue
        u, v = y[s0 + e - X:s0 + e], y[s0 - X:s0]
        cc = float(np.dot(u, v) / (np.linalg.norm(u) * np.linalg.norm(v) + 1e-12))
        if cc > best:
            best, Ls = cc, e
    out = y[s0:s0 + Ls].copy()
    r = np.linspace(0, 1, X, endpoint=False)
    out[Ls - X:] = y[s0 + Ls - X:s0 + Ls] * np.cos(r * np.pi / 2) + y[s0 - X:s0] * np.sin(r * np.pi / 2)
    out = hp(np.concatenate([out, out, out]))[Ls:2 * Ls]   # filter as a loop
    out *= 10 ** (-12 / 20) / np.sqrt(np.mean(out ** 2))   # about as loud as the recorded V8 loops
    pk = np.max(np.abs(out))
    if pk > 0.95:
        out *= 0.95 / pk
    jit = float(np.std(f[int(pad * SR):-int(pad * SR)]) / np.median(f))
    return out, rpm, jit, best


def make_shot(x, a, b, fi, fo, peak_db):
    y = hp(x[int(a * SR):int(b * SR)].copy())
    n = len(y); i = int(fi * SR); o = int(fo * SR)
    if i: y[:i] *= np.linspace(0, 1, i)
    if o: y[n - o:] *= np.linspace(1, 0, o) ** 2
    return y * 10 ** (peak_db / 20) / np.max(np.abs(y))


def make_horn(x, a, s0, s1):
    X = int(0.03 * SR)
    A, B = int(a * SR), int(s0 * SR)
    Cc, best = int(s1 * SR), -2.0
    for e in range(int(s1 * SR) - 400, int(s1 * SR) + 400):   # end where the wave lines up with the loop start
        u, v = x[e - X:e], x[B - X:B]
        cc = float(np.dot(u, v) / (np.linalg.norm(u) * np.linalg.norm(v) + 1e-12))
        if cc > best:
            best, Cc = cc, e
    head = x[A:B].copy()
    loop = x[B:Cc].copy(); L = len(loop)
    r = np.linspace(0, 1, X, endpoint=False)
    loop[L - X:] = x[Cc - X:Cc] * (1 - r) + x[B - X:B] * r
    y = np.concatenate([head, loop])
    y[:int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))
    y = hp(y, 60)
    y *= 10 ** (-3 / 20) / np.max(np.abs(y))
    print("%-9s loop %.2f s  seam match %.2f" % ("", L / SR, best))
    return y, (B - A) / SR


def main():
    os.makedirs(OUT, exist_ok=True)
    cache = {}
    get = lambda i: cache.setdefault(i, fetch(i))
    info = {"loops": {}, "horns": {}, "sources": {str(k): list(v) for k, v in SRC.items()}}
    total = 0
    for car, Ls in LOOPS.items():
        info["loops"][car] = []
        for name, src, c, L, hz, mul in Ls:
            y, rpm, jit, cc = make_loop(get(src), c, L, hz, mul)
            total += write_wav(name, y)
            info["loops"][car].append({"f": name, "rpm": round(rpm, 1)})
            print("%-7s %6.0f rpm  %.2f s  wobble before flattening %.1f %%  seam match %.2f" % (name, rpm, len(y) / SR, jit * 100, cc))
    for name, src, a, b, fi, fo, pk in SHOTS:
        total += write_ogg(name, make_shot(get(src), a, b, fi, fo, pk))
    for name, src, a, s0, s1 in HORNS:
        y, off = make_horn(get(src), a, s0, s1)
        total += write_wav(name, y)
        info["horns"][name] = round(off, 4)
    json.dump(info, open(os.path.join(CACHE, "sound-pack.json"), "w"), indent=1); print(json.dumps({"loops": info["loops"], "horns": info["horns"]}))
    print("sound pack: %d files, %.0f KB" % (len(SHOTS) + len(HORNS) + sum(len(v) for v in LOOPS.values()), total / 1024))


if __name__ == "__main__":
    main()
