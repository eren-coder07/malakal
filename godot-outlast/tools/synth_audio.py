#!/usr/bin/env python3
"""Procedurally synthesises every sound effect / music loop used by the game (numpy only).
Run: python3 tools/synth_audio.py  -> writes assets/audio/*.wav (22.05 kHz, 16-bit mono)."""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def T(sec):
    return np.arange(int(SR * sec)) / SR


def noise(n):
    return rng.standard_normal(n)


def bandnoise(n, lo, hi, soft=0.15):
    """Noise filtered to [lo, hi] Hz with smooth edges (FFT mask) - periodic over n samples."""
    spec = np.fft.rfft(noise(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    m = np.ones_like(f)
    if lo > 0:
        m *= 1 / (1 + np.exp(-(f - lo) / (lo * soft + 1)))
    if hi < SR / 2:
        m *= 1 / (1 + np.exp((f - hi) / (hi * soft + 1)))
    x = np.fft.irfft(spec * m, n)
    return x / (np.max(np.abs(x)) + 1e-9)


def env_exp(n, decay):
    t = np.arange(n) / SR
    return np.exp(-t / decay)


def adsr(n, a, d, s, r):
    e = np.ones(n)
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    e[:na] = np.linspace(0, 1, max(na, 1))
    e[na:na + nd] = np.linspace(1, s, max(nd, 1))[: max(0, n - na)]
    e[na + nd: n - nr] = s
    e[n - nr:] = np.linspace(s, 0, max(nr, 1))[: nr] if nr else e[n - nr:]
    return e


def sine(freq, n, phase=0.0):
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * freq * t + phase) if np.isscalar(freq) else np.sin(2 * np.pi * np.cumsum(freq) / SR + phase)


def saw(freq, n):
    ph = np.cumsum(np.full(n, freq) if np.isscalar(freq) else freq) / SR
    return 2 * (ph % 1.0) - 1


def fade(x, ms=6):
    k = int(SR * ms / 1000)
    x = x.copy()
    x[:k] *= np.linspace(0, 1, k)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def save(name, x, peak=0.9, loop=False):
    x = np.asarray(x, dtype=np.float64)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    if not loop:
        x = fade(x)
    pcm = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{name:18s} {len(x)/SR:5.2f}s")


def lp(x, hz):
    """one-pole-ish low pass through FFT (fast, zero phase)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spec / (1 + (f / hz) ** 2), len(x))


def reverb(x, tail=0.6, mix=0.3):
    n = int(SR * tail)
    ir = noise(n) * np.exp(-np.arange(n) / (SR * tail / 4))
    spec = np.fft.rfft(x, len(x) + n) * np.fft.rfft(ir, len(x) + n)
    y = np.fft.irfft(spec, len(x) + n)
    y /= np.max(np.abs(y)) + 1e-9
    xx = np.concatenate([x, np.zeros(n)])
    return xx * (1 - mix) + y * mix * np.max(np.abs(x))


# ------------------------------------------------------------------ ambience
def ambient_drone():
    sec = 24
    n = SR * sec
    t = T(sec)
    x = np.zeros(n)
    for f, a in [(55, 1.0), (82.5, 0.6), (110, 0.5), (164.5, 0.25), (58.3, 0.5)]:
        f = round(f * sec) / sec
        lfo = 0.5 + 0.5 * np.sin(2 * np.pi * (round(0.05 * sec) / sec) * t + f)
        x += a * lfo * np.sin(2 * np.pi * f * t)
    x += 0.35 * bandnoise(n, 40, 260) * (0.6 + 0.4 * np.sin(2 * np.pi * (3 / sec) * t))
    x += 0.04 * bandnoise(n, 1500, 4000) * (0.5 + 0.5 * np.sin(2 * np.pi * (5 / sec) * t))
    save("ambient_drone", x, 0.7, True)


def wind_rain():
    sec = 20
    n = SR * sec
    t = T(sec)
    wind = bandnoise(n, 120, 900) * (0.55 + 0.45 * np.sin(2 * np.pi * (2 / sec) * t))
    rain = bandnoise(n, 2500, 9000) * 0.35
    gust = bandnoise(n, 300, 1400) * (np.sin(2 * np.pi * (3 / sec) * t) ** 2) * 0.5
    save("wind_rain", wind + rain + gust, 0.8, True)


def radio_static():
    sec = 4
    n = SR * sec
    x = bandnoise(n, 250, 4500) * (0.5 + 0.5 * rng.random(n) ** 3)
    crack = (rng.random(n) > 0.9995) * rng.standard_normal(n) * 3
    save("radio_static", x + lp(crack, 3000), 0.8, True)


def lamp_buzz():
    sec = 1
    t = T(sec)
    x = sum(np.sin(2 * np.pi * 100 * h * t) / h for h in range(1, 14)) + 0.15 * bandnoise(SR, 2000, 5000)
    save("lamp_buzz", x, 0.5, True)


def heartbeat():
    n = SR
    x = np.zeros(n)
    for start, amp in [(0.0, 1.0), (0.27, 0.7)]:
        i = int(start * SR)
        m = int(0.22 * SR)
        tt = np.arange(m) / SR
        f = 70 - 35 * tt / 0.22
        thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.06) * amp
        x[i:i + m] += thump
    save("heartbeat", x, 0.95, True)


def breath():
    sec = 3
    n = SR * sec
    t = T(sec)
    cyc = np.sin(2 * np.pi * (1 / 1.5) * t) ** 2
    x = bandnoise(n, 500, 3200) * cyc
    save("breath_heavy", x, 0.7, True)


def car_engine():
    sec = 1
    t = T(sec)
    base = 38
    x = sum((1 / h ** 0.85) * np.sin(2 * np.pi * base * h * t + h) for h in range(1, 18))
    x *= 0.75 + 0.25 * np.sin(2 * np.pi * (base / 2) * t)
    x += 0.25 * bandnoise(SR, 60, 700)
    x = lp(x, 900)
    save("car_engine", x, 0.8, True)


def car_scrape():
    n = SR
    t = T(1)
    x = bandnoise(n, 900, 5200) * 0.6 + 0.3 * np.sin(2 * np.pi * 1180 * t + 2 * np.sin(2 * np.pi * 7 * t))
    save("car_scrape", x, 0.7, True)


def car_stall():
    sec = 2.6
    n = int(SR * sec)
    t = T(sec)
    f = 38 * np.exp(-t / 1.1)
    ph = np.cumsum(f) / SR
    x = sum((1 / h) * np.sin(2 * np.pi * ph * h) for h in range(1, 12))
    pulses = (np.sin(2 * np.pi * 7 * np.cumsum(np.exp(-t / 0.8)) / SR * 7) > 0).astype(float)
    x = lp(x * (0.4 + 0.6 * pulses) * np.exp(-t / 1.3), 700) + 0.15 * bandnoise(n, 100, 600) * np.exp(-t / 0.4)
    save("car_stall", x, 0.8)


def radio_song():
    sec = 16
    n = SR * sec
    notes = [57, 60, 64, 62, 60, 57, 55, 57, 60, 59, 57, 55, 53, 55, 57, 52]  # lonely waltz-ish
    x = np.zeros(n)
    step = n // len(notes)
    for i, m in enumerate(notes):
        f = 440 * 2 ** ((m - 69) / 12)
        seg = np.arange(step) / SR
        tone = (np.sin(2 * np.pi * f * seg) + 0.4 * np.sin(2 * np.pi * 2 * f * seg) + 0.2 * np.sin(2 * np.pi * 3 * f * seg))
        tone *= np.exp(-seg / 0.9) * np.minimum(1, seg / 0.01)
        x[i * step:(i + 1) * step] += tone
    x = x + 0.15 * bandnoise(n, 300, 4000)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    spec *= ((f > 300) & (f < 3200))  # tinny radio band
    x = np.fft.irfft(spec, n)
    x = np.tanh(2.2 * x / (np.max(np.abs(x)) + 1e-9))
    save("radio_song", x, 0.7, True)


def thunder():
    sec = 5
    n = SR * sec
    t = T(sec)
    x = bandnoise(n, 30, 260) * np.exp(-t / 1.4) * (1 + 0.6 * np.sin(2 * np.pi * 3 * t))
    x += 0.8 * bandnoise(n, 200, 2500) * np.exp(-t / 0.18)
    x += 0.5 * bandnoise(n, 40, 180) * np.exp(-((t - 1.6) ** 2) / 0.3)
    save("thunder", x, 0.95)


# ------------------------------------------------------------------ player / pickups
def footsteps():
    for i in range(4):
        n = int(SR * 0.28)
        t = np.arange(n) / SR
        shoe = bandnoise(n, 90 + 40 * i, 1500 + 200 * i) * np.exp(-t / (0.035 + 0.01 * i))
        thump = np.sin(2 * np.pi * (85 + 10 * i) * t) * np.exp(-t / 0.05)
        scuff = bandnoise(n, 2000, 6000) * np.exp(-t / 0.02) * 0.25
        save(f"step_{i+1}", shoe + 0.8 * thump + scuff, 0.8)


def pickup():
    n = int(SR * 0.4)
    t = np.arange(n) / SR
    x = (np.sin(2 * np.pi * 660 * t) * (t < 0.12) + np.sin(2 * np.pi * 990 * t) * (t >= 0.1)) * np.exp(-t / 0.15)
    save("pickup", x, 0.6)


def paper():
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    x = bandnoise(n, 2000, 8000) * (0.6 + 0.4 * rng.random(n)) * (np.sin(np.pi * t / 0.7) ** 0.7)
    x *= 1 + 0.8 * (rng.random(n) > 0.995)
    save("paper", x, 0.6)


def battery():
    n = int(SR * 0.35)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 220 * t) * np.exp(-t / 0.03) + 0.6 * bandnoise(n, 800, 4000) * np.exp(-t / 0.02)
    x += 0.5 * np.sin(2 * np.pi * 1320 * t) * np.exp(-(t - 0.12) ** 2 / 0.0005) * (t > 0.1)
    save("battery", x, 0.7)


def nv():
    n = int(SR * 0.55)
    t = np.arange(n) / SR
    f = 700 + 2600 * t / 0.55
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / 0.02) * np.exp(-t / 0.5) + 0.6 * np.exp(-t / 0.01) * noise(n)
    save("nv_on", x, 0.55)
    x = np.sin(2 * np.pi * np.cumsum(3300 - 2600 * t / 0.55) / SR) * np.exp(-t / 0.3) + 0.6 * np.exp(-t / 0.01) * noise(n)
    save("nv_off", x, 0.55)


def flash_click():
    n = int(SR * 0.06)
    t = np.arange(n) / SR
    x = bandnoise(n, 1000, 6000) * np.exp(-t / 0.006) + 0.5 * np.sin(2 * np.pi * 420 * t) * np.exp(-t / 0.01)
    save("flash_click", x, 0.7)


def hit_and_hurt():
    n = int(SR * 0.5)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * np.cumsum(120 * np.exp(-t / 0.08)) / SR) * np.exp(-t / 0.12) + bandnoise(n, 100, 2500) * np.exp(-t / 0.06)
    save("hit", x, 0.95)
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    f = 190 - 70 * t
    v = saw(f * (1 + 0.02 * np.sin(2 * np.pi * 9 * t)), n)
    spec = np.fft.rfft(v)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec *= np.exp(-((fr - 700) / 500) ** 2) + 0.5 * np.exp(-((fr - 1500) / 600) ** 2)
    v = np.fft.irfft(spec, n) * np.minimum(1, t / 0.03) * np.exp(-t / 0.35) + 0.1 * bandnoise(n, 500, 3000) * np.exp(-t / 0.2)
    save("hurt", v, 0.8)


def death():
    sec = 3.0
    n = int(SR * sec)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * np.cumsum(80 * np.exp(-t / 1.2)) / SR) * np.exp(-t / 1.4)
    x += 0.5 * bandnoise(n, 60, 900) * np.exp(-t / 0.8)
    hb = np.zeros(n)
    for k, st in enumerate([0.2, 1.0, 2.0]):
        i = int(st * SR); m = int(0.2 * SR)
        tt = np.arange(m) / SR
        hb[i:i + m] += np.sin(2 * np.pi * 55 * tt) * np.exp(-tt / 0.07) * (1 - 0.3 * k)
    save("death", x + hb, 0.95)


# ------------------------------------------------------------------ enemies
def formant_voice(f0, sec, formants, vib=6, vib_amt=0.03, bend=0.0, breathy=0.1):
    n = int(SR * sec)
    t = np.arange(n) / SR
    f = f0 * (1 + vib_amt * np.sin(2 * np.pi * vib * t)) * (1 + bend * t / sec)
    v = saw(f, n) + breathy * noise(n)
    spec = np.fft.rfft(v)
    fr = np.fft.rfftfreq(n, 1 / SR)
    mask = sum(a * np.exp(-((fr - fc) / bw) ** 2) for fc, bw, a in formants)
    return np.fft.irfft(spec * mask, n), t


def growls():
    v, t = formant_voice(95, 1.4, [(450, 200, 1), (900, 300, 0.7), (1800, 400, 0.3)], vib=14, vib_amt=0.06, bend=-0.3, breathy=0.8)
    x = v * (np.sin(np.pi * t / 1.4) ** 0.6)
    save("growl_guard", x, 0.9)
    v, t = formant_voice(52, 2.2, [(250, 120, 1), (600, 250, 0.8), (1100, 300, 0.4)], vib=9, vib_amt=0.08, bend=-0.4, breathy=1.2)
    x = v * (np.sin(np.pi * t / 2.2) ** 0.5) + 0.5 * bandnoise(len(t), 40, 400) * np.sin(np.pi * t / 2.2)
    save("roar_monster", x, 0.95)
    v, t = formant_voice(70, 1.6, [(300, 150, 1), (700, 200, 0.6), (2200, 400, 0.3)], vib=5, vib_amt=0.05, bend=0.1, breathy=0.5)
    save("growl_patient", v * (np.sin(np.pi * t / 1.6) ** 0.5), 0.9)


def chant():
    sec = 6
    n = SR * sec
    t = T(sec)
    x = np.zeros(n)
    for f in [110, 130.8, 164.8, 196, 233.1]:
        for d in (-0.4, 0.0, 0.5):
            vib = 1 + 0.01 * np.sin(2 * np.pi * (4.5 + d) * t)
            x += saw((f + d) * vib, n) * 0.2
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec *= np.exp(-((fr - 650) / 260) ** 2) + 0.6 * np.exp(-((fr - 1100) / 300) ** 2) + 0.3 * np.exp(-((fr - 2600) / 400) ** 2)
    x = np.fft.irfft(spec, n) * (np.sin(np.pi * t / sec) ** 1.5)
    save("priest_chant", reverb(x, 1.2, 0.35), 0.85)


def alert_sting():
    sec = 1.6
    n = int(SR * sec)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f in [233, 247, 349, 370, 466, 740]:
        x += np.sin(2 * np.pi * f * t * (1 + 0.15 * t)) * (0.6 + 0.4 * np.sin(2 * np.pi * 11 * t))
    x *= np.minimum(1, t / 0.02) * np.exp(-t / 0.8)
    x += bandnoise(n, 200, 4000) * np.exp(-t / 0.05) * 1.5
    x += np.sin(2 * np.pi * 45 * t) * np.exp(-t / 0.4) * 2
    save("alert_sting", x, 0.9)


def jumpscare():
    sec = 1.8
    n = int(SR * sec)
    t = np.arange(n) / SR
    scr = saw(1800 - 900 * t / sec + 80 * np.sin(2 * np.pi * 30 * t), n) * np.exp(-t / 0.9)
    x = scr + 1.6 * bandnoise(n, 100, 6000) * np.exp(-t / 0.12) + 2 * np.sin(2 * np.pi * 40 * t) * np.exp(-t / 0.5)
    save("jumpscare", x, 0.95)


def enemy_steps():
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 48 * t) * np.exp(-t / 0.1) * 1.5 + bandnoise(n, 40, 500) * np.exp(-t / 0.08)
    save("step_heavy", x, 0.95)


# ------------------------------------------------------------------ world
def doors_and_gate():
    sec = 2.6
    n = int(SR * sec)
    t = np.arange(n) / SR
    squeal = np.sin(2 * np.pi * np.cumsum(1100 + 250 * np.sin(2 * np.pi * 3 * t) + 400 * t) / SR) * (0.5 + 0.5 * np.sin(2 * np.pi * 8 * t)) * 0.25
    x = bandnoise(n, 80, 700) * (0.5 + 0.5 * np.sin(2 * np.pi * 5 * t) ** 2) + squeal
    x *= np.minimum(1, t / 0.15) * np.minimum(1, (sec - t) / 0.3)
    x += 1.2 * np.sin(2 * np.pi * 50 * t) * np.exp(-((t - sec + 0.2) ** 2) / 0.002)
    save("gate_open", x, 0.9)
    sec = 1.8
    n = int(SR * sec)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * np.cumsum(60 * np.exp(-t / 0.5)) / SR) * np.exp(-t / 0.3) * 2 + bandnoise(n, 60, 3000) * np.exp(-t / 0.1)
    save("door_slam", reverb(x, 1.0, 0.4), 0.98)
    sec = 1.8
    n = int(SR * sec)
    t = np.arange(n) / SR
    f = 180 + 120 * np.sin(np.pi * t / sec) + 40 * np.sin(2 * np.pi * 9 * t)
    x = saw(f, n) * 0.6 + bandnoise(n, 300, 2500) * 0.3
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec *= np.exp(-((fr - 900) / 700) ** 2)
    x = np.fft.irfft(spec, n) * np.sin(np.pi * t / sec) ** 0.7
    save("door_creak", x, 0.7)


def ui():
    n = int(SR * 0.06)
    t = np.arange(n) / SR
    save("ui_hover", np.sin(2 * np.pi * 1500 * t) * np.exp(-t / 0.012) * 0.5 + 0.3 * bandnoise(n, 2000, 6000) * np.exp(-t / 0.005), 0.4)
    n = int(SR * 0.12)
    t = np.arange(n) / SR
    save("ui_click", np.sin(2 * np.pi * 180 * t) * np.exp(-t / 0.03) + 0.8 * bandnoise(n, 800, 5000) * np.exp(-t / 0.012), 0.7)


def menu_theme():
    sec = 32
    n = SR * sec
    t = T(sec)
    x = np.zeros(n)
    chords = [[57, 60, 64], [53, 57, 60], [52, 56, 59], [57, 60, 64]]  # Am F E(dim-ish) Am
    seg = n // 4
    for ci, ch in enumerate(chords):
        s = ci * seg
        tt = np.arange(seg) / SR
        w = np.sin(np.pi * tt / (seg / SR)) ** 2
        for m in ch:
            f = 440 * 2 ** ((m - 69 - 12) / 12)
            for d in (-0.5, 0.0, 0.5):
                x[s:s + seg] += saw(f + d, seg) * 0.06 * w
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec /= (1 + (fr / 700) ** 2)
    x = np.fft.irfft(spec, n)
    for k in range(12):  # distant plucks
        m = [69, 72, 64, 67, 60][k % 5]
        f = 440 * 2 ** ((m - 69) / 12)
        i = int((k * 2.6 + 1.0) * SR)
        mm = int(3.0 * SR)
        tt = np.arange(min(mm, n - i)) / SR
        p = sum(a * np.sin(2 * np.pi * f * r * tt) * np.exp(-tt / d) for r, a, d in [(1, 1, 1.4), (2.01, 0.4, 0.8), (3.97, 0.2, 0.4)])
        x[i:i + len(tt)] += p * 0.25
    x += 0.5 * np.sin(2 * np.pi * (round(55 * sec) / sec) * t)
    x += 0.2 * bandnoise(n, 30, 300)
    x = reverb(x[:n], 1.5, 0.3)[:n]
    save("menu_theme", x, 0.7, True)


if __name__ == "__main__":
    ambient_drone(); wind_rain(); radio_static(); lamp_buzz(); heartbeat(); breath()
    car_engine(); car_scrape(); car_stall(); radio_song(); thunder()
    footsteps(); pickup(); paper(); battery(); nv(); flash_click(); hit_and_hurt(); death()
    growls(); chant(); alert_sting(); jumpscare(); enemy_steps()
    doors_and_gate(); ui(); menu_theme()
