#!/usr/bin/env python3
"""Original procedural bunker audio (stdlib only), reusing the lab synth helpers."""
import math
import random

import generate_audio_assets as base

R = base.__dict__.get("SAMPLE_RATE", 22050)
ROOT = base.Path(__file__).resolve().parent.parent / "assets/audio"


def noise(n, seed):
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def loop(seconds, partials, hiss, cutoff, seed, throb=0.0):
    """Partials use whole cycles per loop, so the seam is continuous."""
    n = int(R * seconds)
    air = base.lowpass(noise(n + R, seed), cutoff)[R:]
    fade = R // 4
    for i in range(fade):  # crossfade the noise bed into its own start
        k = i / fade
        air[n - fade + i] = air[n - fade + i] * (1 - k) + air[0] * k
    out = []
    for i in range(n):
        t = i / R
        tone = sum(a * math.sin(math.tau * round(f * seconds) / seconds * t) for f, a in partials)
        pulse = 1.0 - throb + throb * (0.5 + 0.5 * math.sin(math.tau * 3 / seconds * t))
        out.append((tone * pulse + air[i] * hiss) * 0.8)
    return out


def step(seed, ring, decay, cutoff, length):
    n = int(R * length)
    body = base.lowpass(noise(n, seed), cutoff)
    out = []
    for i in range(n):
        t = i / R
        env = min(1.0, t / 0.004) * math.exp(-t * decay)
        tone = sum(a * math.sin(math.tau * f * t) * math.exp(-t * d) for f, a, d in ring)
        out.append((body[i] * 0.9 + tone) * env * 0.55)
    return out


def door():
    n = int(R * 1.2)
    grind = base.lowpass(noise(n, 91), 420)
    out = []
    for i in range(n):
        t = i / R
        env = min(1.0, t / 0.08) * min(1.0, (1.2 - t) / 0.15)
        v = grind[i] * (0.7 + 0.3 * math.sin(math.tau * 11 * t)) + 0.22 * math.sin(math.tau * 47 * t)
        if t > 0.95:
            v += math.sin(math.tau * 62 * t) * math.exp(-(t - 0.95) * 22) * 0.9
        out.append(v * env * 0.6)
    return out


def radio():
    n = int(R * 0.8)
    static = noise(n, 33)
    out = []
    for i in range(n):
        t = i / R
        beep = math.sin(math.tau * 880 * t) if (0.12 < t < 0.2 or 0.28 < t < 0.36 or 0.46 < t < 0.66) else 0.0
        out.append((beep * 0.3 + static[i] * 0.07 * math.exp(-t * 2)) * min(1.0, (0.8 - t) / 0.1))
    return out


def main():
    amb, sfx = ROOT / "ambience", ROOT / "sfx"
    base.save_wav(amb / "bunker_vent.wav", loop(6.0, [(41, 0.16), (82, 0.05), (100, 0.03)], 0.55, 340, 5, 0.3))
    base.save_wav(amb / "bunker_blackout.wav", loop(6.0, [(29, 0.3), (43, 0.14)], 0.25, 160, 6, 0.6))
    base.save_wav(sfx / "bunker_transformer.wav",
                  loop(2.0, [(100, 0.2), (200, 0.12), (300, 0.07), (500, 0.03)], 0.12, 1800, 7, 0.15))
    for i in range(3):
        base.save_wav(sfx / f"step_bunker_concrete_{i}.wav", step(40 + i, [(95 + 9 * i, 0.5, 30)], 38, 1100, 0.14))
    for i in range(2):
        base.save_wav(sfx / f"step_bunker_plate_{i}.wav",
                      step(50 + i, [(310 + 40 * i, 0.35, 14), (787, 0.14, 20)], 24, 2400, 0.22))
    base.save_wav(sfx / "bunker_door.wav", door())
    base.save_wav(sfx / "bunker_radio.wav", radio())


if __name__ == "__main__":
    main()
