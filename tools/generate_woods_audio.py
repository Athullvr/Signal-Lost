#!/usr/bin/env python3
"""Original procedural forest audio (stdlib only), reusing the project synth helpers."""
import math
import random

import generate_audio_assets as base
import generate_bunker_audio as shared

R = base.SR
ROOT = base.Path(__file__).resolve().parent.parent / "assets/audio"


def wind(seconds, cutoff, gain, seed, creaks=(), rustles=()):
    n = int(R * seconds)
    air = base.lowpass(base.lowpass(shared.noise(n + R, seed), cutoff), cutoff)[R:]
    leaves = shared.noise(n, seed + 1)
    soft = base.lowpass(leaves, 2600)
    fade = R // 2
    for i in range(fade):  # fold the tail into the head
        k = i / fade
        air[n - fade + i] = air[n - fade + i] * (1 - k) + air[0] * k
    out = []
    for i in range(n):
        t = i / R
        gust = 0.65 + 0.35 * math.sin(math.tau * 2 * t / seconds) * math.sin(math.tau * 5 * t / seconds)
        v = air[i] * gain * gust
        for at, length, level in rustles:
            if at <= t < at + length:
                v += (leaves[i] - soft[i]) * level * math.sin(math.pi * (t - at) / length) ** 2
        for at, pitch, level in creaks:
            d = t - at
            if 0 <= d < 0.7:
                grain = 1.0 if math.sin(math.tau * 23 * d) > 0.3 else 0.25
                v += math.sin(math.tau * (pitch - 30 * d) * d) * level * grain * math.sin(math.pi * d / 0.7)
        out.append(v)
    return out


def generator():
    n = R * 2
    hiss = base.lowpass(shared.noise(n, 71), 900)
    out = []
    for i in range(n):
        t = i / R
        fire = math.exp(-((t * 25) % 1) * 5)  # 50 whole strokes per loop
        out.append(fire * (0.3 * math.sin(math.tau * 75 * t) + hiss[i] * 0.55) * 0.7)
    return out


def creak_gate():
    n = int(R * 1.3)
    scrape = base.lowpass(shared.noise(n, 72), 700)
    out = []
    for i in range(n):
        t = i / R
        env = min(1.0, t / 0.1) * min(1.0, (1.3 - t) / 0.2)
        squeal = math.sin(math.tau * (210 + 60 * math.sin(math.tau * 1.3 * t)) * t)
        v = scrape[i] * 0.55 + squeal * 0.16 * (1.0 if math.sin(math.tau * 17 * t) > 0 else 0.3)
        if t > 1.05:
            v += math.sin(math.tau * 74 * t) * math.exp(-(t - 1.05) * 20) * 0.8
        out.append(v * env * 0.7)
    return out


def chime():
    out = []
    for i in range(int(R * 0.9)):
        t = i / R
        v = sum(math.sin(math.tau * f * (t - s)) * math.exp(-(t - s) * 6) * 0.22
                for f, s in ((523, 0.05), (659, 0.2), (784, 0.35)) if t >= s)
        out.append(v)
    return out


def main():
    amb, sfx = ROOT / "ambience", ROOT / "sfx"
    base.save_wav(amb / "woods_wind.wav", wind(12.0, 420, 1.5, 61,
                  creaks=((3.1, 190, 0.07), (9.4, 150, 0.05)), rustles=((1.0, 2.2, 0.05), (6.2, 2.8, 0.07))))
    base.save_wav(amb / "woods_blackout.wav", wind(8.0, 170, 2.4, 62, creaks=((5.0, 110, 0.09),)))
    base.save_wav(sfx / "woods_generator.wav", generator())
    for i in range(3):
        base.save_wav(sfx / f"step_woods_soil_{i}.wav", shared.step(120 + i, [(70 + 8 * i, 0.4, 34)], 34, 700, 0.15))
    for i in range(2):
        crunch = shared.step(130 + i, [], 26, 4200, 0.2)
        rng = random.Random(140 + i)
        base.save_wav(sfx / f"step_woods_gravel_{i}.wav",
                      [v * (1.0 if rng.random() > 0.55 else 0.25) for v in crunch])
        base.save_wav(sfx / f"step_woods_timber_{i}.wav",
                      shared.step(150 + i, [(150 + 24 * i, 0.55, 22), (372, 0.18, 30)], 30, 1300, 0.2))
    base.save_wav(sfx / "woods_gate.wav", creak_gate())
    base.save_wav(sfx / "woods_signal.wav", chime())


if __name__ == "__main__":
    main()
