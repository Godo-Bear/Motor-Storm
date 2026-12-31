#!/usr/bin/env python3
"""Synthesises the placeholder sound set into assets/audio/*.wav.

Replace any file with a real recording of the same name; loops only need to be seamless.
Engine loops must be recorded at the RPM listed in data/game/audio_library.tres.
Usage: python3 tools/bake_audio.py   (needs numpy)
"""
import wave
from pathlib import Path

import numpy as np

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = np.random.default_rng(7)


def save(name, x, peak=0.85):
    x = np.asarray(x, dtype=float)
    x = x - x.mean()
    x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def loop_noise(n, low, high, tilt=0.0):
    """n samples of band-limited noise built in the frequency domain, so it loops perfectly."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    gain = 1 / (1 + (low / np.maximum(f, 1e-3)) ** 4) / (1 + (f / high) ** 4)
    gain *= np.maximum(f, 20.0) ** tilt
    return np.fft.irfft(gain * np.exp(1j * rng.uniform(0, 2 * np.pi, f.size)), n)


def normal(x):
    return x / np.abs(x).max()


def engine(rpm, cycles, roughness, brightness):
    """Uneven-firing V8: harmonics of the two-revolution engine cycle, soft clipped."""
    cycle = 120.0 / rpm
    n = round(cycle * cycles * RATE)
    t = np.arange(n) / n * cycles
    x = np.zeros(n)
    for h in range(1, 64):
        freq = h / cycle
        if freq > RATE * 0.45:
            break
        firing = 1.0 if h % 8 == 0 else 0.5 if h % 4 == 0 else 0.2 if h % 2 == 0 else 0.1
        body = np.exp(-((np.log2(freq / 130.0)) ** 2) / 3.2) + 0.35 * np.exp(-((np.log2(freq / 750.0)) ** 2) / 1.6) * brightness
        x += firing * body * np.sin(2 * np.pi * h * t + rng.uniform(0, 2 * np.pi))
    x = normal(x)
    pulse = 0.55 + 0.45 * np.cos(2 * np.pi * 8 * t)
    x += normal(loop_noise(n, 300, 2600)) * roughness * pulse
    return np.tanh(x * 2.1)


def decay(seconds, rate):
    return np.exp(-np.arange(int(seconds * RATE)) / RATE * rate)


def shot_noise(seconds, low, high, rate, tilt=0.0):
    return normal(loop_noise(int(seconds * RATE), low, high, tilt)) * decay(seconds, rate)


def sweep(seconds, f0, f1, rate):
    t = np.arange(int(seconds * RATE)) / RATE
    f = f1 + (f0 - f1) * np.exp(-t * rate)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE)


def tone(seconds, freq, rate, shape=1.0):
    t = np.arange(int(seconds * RATE)) / RATE
    return np.tanh(np.sin(2 * np.pi * freq * t) * shape) * np.exp(-t * rate)


def crackle(seconds, count, low, high, length=0.02):
    n = int(seconds * RATE)
    x = np.zeros(n)
    m = int(length * RATE)
    grain = np.exp(-np.arange(m) / m * 6)
    for start in rng.integers(0, n, count):
        piece = normal(rng.standard_normal(m)) * grain * rng.uniform(0.2, 1)
        x[(start + np.arange(m)) % n] += piece
    f = np.fft.rfftfreq(n, 1 / RATE)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (low / np.maximum(f, 1e-3)) ** 4) / (1 + (f / high) ** 4), n)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    save("engine_idle", engine(1100, 9, 0.12, 0.5))
    save("engine_mid", engine(3600, 28, 0.16, 1.0))
    save("engine_high", engine(6800, 52, 0.2, 1.8))

    t = np.arange(2 * RATE) / RATE
    roar = normal(loop_noise(2 * RATE, 60, 420, -0.5)) + 0.6 * normal(loop_noise(2 * RATE, 700, 5200, -0.3)) * (0.8 + 0.2 * np.sin(2 * np.pi * 23 * t))
    save("boost_roar", np.tanh(roar * 1.6))
    save("surface_dirt", normal(loop_noise(2 * RATE, 70, 700, -0.6)) + 0.3 * normal(crackle(2, 260, 500, 3500)))
    save("surface_gravel", 0.5 * normal(loop_noise(2 * RATE, 120, 1400, -0.3)) + normal(crackle(2, 900, 700, 6500, 0.012)))
    save("surface_sand", normal(loop_noise(2 * RATE, 250, 3200, -0.4)))
    save("surface_mud", normal(loop_noise(2 * RATE, 50, 420, -0.5)) * (0.7 + 0.3 * np.sin(2 * np.pi * 7 * t)) + 0.6 * normal(crackle(2, 120, 150, 1100, 0.05)))
    save("surface_water", normal(loop_noise(2 * RATE, 350, 5200, -0.35)) + 0.35 * normal(crackle(2, 300, 600, 4000, 0.03)))
    save("surface_rock", normal(loop_noise(2 * RATE, 60, 380, -0.4)) + 0.5 * normal(crackle(2, 140, 300, 2200, 0.02)))
    save("skid", normal(loop_noise(2 * RATE, 450, 2300, -0.2)) * (0.75 + 0.25 * np.sin(2 * np.pi * 31 * t)))
    save("heat_hiss", normal(loop_noise(2 * RATE, 2800, 8000)) * 0.6 + normal(crackle(2, 60, 1800, 7000, 0.008)))
    alarm = np.where((t % 0.5) < 0.24, np.tanh(3 * np.sin(2 * np.pi * 440 * t)) + 0.5 * np.sin(2 * np.pi * 880 * t), 0.0)
    save("heat_alarm", alarm[:RATE], 0.6)

    boom = sweep(2.6, 150, 26, 5) * decay(2.6, 1.7) * 1.3
    boom += shot_noise(2.6, 30, 900, 2.4, -0.4) * 1.2 + shot_noise(2.6, 900, 7000, 9) * 0.8
    save("explosion", np.tanh(boom * 2.2), 0.95)
    save("splash", shot_noise(1.1, 250, 5200, 4.2, -0.2) + 0.7 * shot_noise(1.1, 60, 420, 8))
    metal = sum(tone(0.9, f, r, 1.5) for f, r in [(311, 9), (523, 12), (787, 14), (1243, 18), (1877, 24)])
    save("crunch", metal * 0.35 + shot_noise(0.9, 150, 5200, 9) + 0.8 * sweep(0.9, 180, 45, 14) * decay(0.9, 11))
    save("scrape", shot_noise(0.35, 900, 6500, 11) + 0.4 * tone(0.35, 1320, 14))
    save("landing", 1.3 * sweep(0.55, 130, 42, 16) * decay(0.55, 9) + 0.5 * shot_noise(0.55, 90, 1500, 14))
    save("shift_pop", shot_noise(0.22, 90, 1800, 24) + 0.6 * sweep(0.22, 210, 70, 30) * decay(0.22, 20))
    save("count_low", tone(0.4, 330, 6, 2.0), 0.6)
    save("count_go", tone(0.9, 660, 3.5, 2.0) + 0.5 * tone(0.9, 990, 4), 0.7)
    chime = np.concatenate([tone(0.09, 784, 6, 1.4), tone(0.5, 1175, 6, 1.4)])
    save("gate", chime, 0.5)
    stunt = np.concatenate([tone(0.09, 587, 5, 1.6), tone(0.09, 784, 5, 1.6), tone(0.6, 1175, 5, 1.6)])
    save("stunt", stunt, 0.6)

    t = np.arange(4 * RATE) / RATE
    gusts = 0.6 + 0.25 * np.sin(2 * np.pi * 0.5 * t) + 0.15 * np.sin(2 * np.pi * 0.75 * t + 1.0)
    save("storm_wind", normal(loop_noise(4 * RATE, 120, 900, -0.7)) * gusts + 0.25 * normal(loop_noise(4 * RATE, 900, 2600, -0.2)) * gusts ** 2)
    save("storm_rain", normal(loop_noise(4 * RATE, 900, 7000, -0.2)) + 0.4 * normal(crackle(4, 1800, 1200, 7000, 0.006)))
    rumble = shot_noise(3.2, 25, 260, 1.3, -0.5) * (0.6 + 0.4 * np.sin(np.arange(int(3.2 * RATE)) / RATE * 11)) + 0.5 * shot_noise(3.2, 400, 4000, 7)
    save("thunder", np.tanh(rumble * 2.0), 0.9)
    save("cash", np.concatenate([tone(0.07, 1318, 8, 1.3), tone(0.45, 1760, 7, 1.3)]), 0.5)


if __name__ == "__main__":
    main()
