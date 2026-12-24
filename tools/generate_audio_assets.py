#!/usr/bin/env python3
"""Generate original procedural survival-horror WAV assets for SIGNAL LOST Phase 05C.

Python standard library only (wave, struct, math, random).
Output: 22050 Hz, 16-bit signed mono PCM WAV files under assets/audio/.
"""
from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

SR = 22050


def save_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.85 / peak if peak > 0.85 else 1.0
    pcm = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        pcm.extend(struct.pack("<h", int(v * 32767.0)))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm)


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (math.tau * cutoff_hz)
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    prev = 0.0
    for i, s in enumerate(samples):
        prev = prev + alpha * (s - prev)
        out[i] = prev
    return out


def env_ad(i: int, n: int, attack_s: float = 0.005) -> float:
    t = i / SR
    a = min(1.0, t / max(attack_s, 1e-4))
    d = max(0.0, 1.0 - (i / max(1, n)))
    return a * d


def lab_hum() -> list[float]:
    dur = 4.0
    n = int(SR * dur)
    rng = random.Random(101)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    vent = lowpass(lowpass(noise, 180.0), 140.0)
    out = []
    for i in range(n):
        t = i / SR
        hum = 0.20 * math.sin(math.tau * 60.0 * t) + 0.08 * math.sin(math.tau * 120.0 * t)
        mod = 0.85 + 0.15 * math.sin(math.tau * 0.25 * t)
        # Crossfade loop seam
        out.append((vent[i] * 0.55 + hum) * mod * 0.45)
    return out


def blackout_drone() -> list[float]:
    dur = 4.0
    n = int(SR * dur)
    rng = random.Random(202)
    noise = lowpass(lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 110.0), 90.0)
    out = []
    for i in range(n):
        t = i / SR
        d1 = 0.24 * math.sin(math.tau * 42.0 * t)
        d2 = 0.16 * math.sin(math.tau * 43.5 * t)
        d3 = 0.06 * math.sin(math.tau * 84.0 * t + 0.5 * math.sin(math.tau * 0.5 * t))
        out.append((d1 + d2 + d3 + noise[i] * 0.35) * 0.5)
    return out


def step_concrete(seed: int) -> list[float]:
    n = int(SR * 0.11)
    rng = random.Random(seed)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    grit = lowpass(raw, 650.0 + (seed % 3) * 120.0)
    out = []
    for i in range(n):
        t = i / SR
        thud = 0.42 * math.sin(math.tau * (95.0 - 40.0 * (t / 0.11)) * t) * math.exp(-t * 36.0)
        scuff = grit[i] * math.exp(-t * 28.0) * 0.55
        out.append((thud + scuff) * 0.72)
    return out


def step_metal(seed: int) -> list[float]:
    n = int(SR * 0.14)
    rng = random.Random(seed)
    raw = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1600.0)
    f0 = 320.0 + (seed % 2) * 55.0
    out = []
    for i in range(n):
        t = i / SR
        ring = (0.30 * math.sin(math.tau * f0 * t) + 0.16 * math.sin(math.tau * f0 * 1.47 * t)) * math.exp(-t * 24.0)
        impact = raw[i] * math.exp(-t * 48.0) * 0.42
        out.append((ring + impact) * 0.65)
    return out


def hunter_step(seed: int) -> list[float]:
    n = int(SR * 0.24)
    rng = random.Random(seed)
    scrape = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 480.0)
    out = []
    for i in range(n):
        t = i / SR
        thud = 0.65 * math.sin(math.tau * (68.0 - 30.0 * (t / 0.24)) * t) * math.exp(-t * 18.0)
        gravel = scrape[i] * math.exp(-t * 14.0) * 0.45
        out.append((thud + gravel) * 0.78)
    return out


def hunter_breath() -> list[float]:
    n = int(SR * 1.1)
    rng = random.Random(303)
    raw = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 520.0)
    out = []
    for i in range(n):
        t = i / SR
        shape = math.sin(math.pi * (t / 1.1)) ** 1.4
        trem = 0.8 + 0.2 * math.sin(math.tau * 7.0 * t)
        out.append(raw[i] * shape * trem * 0.52)
    return out


def hunter_pursue() -> list[float]:
    n = int(SR * 0.65)
    out = []
    for i in range(n):
        t = i / SR
        shape = math.sin(math.pi * (t / 0.65)) ** 0.7
        s = 0.42 * math.sin(math.tau * 110.0 * t) + 0.35 * math.sin(math.tau * 116.5 * t)
        out.append(s * shape * 0.6)
    return out


def hunter_capture() -> list[float]:
    n = int(SR * 0.5)
    rng = random.Random(404)
    raw = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1200.0)
    out = []
    for i in range(n):
        t = i / SR
        hit = 0.68 * math.sin(math.tau * (140.0 - 95.0 * (t / 0.5)) * t) * math.exp(-t * 8.0)
        clang = raw[i] * math.exp(-t * 20.0) * 0.55
        out.append((hit + clang) * 0.85)
    return out


def machinery_loop() -> list[float]:
    dur = 2.0
    n = int(SR * dur)
    rng = random.Random(505)
    buzz = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 900.0)
    out = []
    for i in range(n):
        t = i / SR
        motor = 0.26 * math.sin(math.tau * 88.0 * t) + 0.14 * math.sin(math.tau * 176.0 * t)
        pulse = 0.65 + 0.35 * math.sin(math.tau * 4.0 * t)
        out.append((motor + buzz[i] * 0.25) * pulse * 0.5)
    return out


def chime(freqs: list[float], dur: float, decay: float = 5.0) -> list[float]:
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        s = 0.0
        for idx, f in enumerate(freqs):
            start = idx * 0.08
            if t >= start:
                lt = t - start
                s += 0.35 * math.sin(math.tau * f * lt) * math.exp(-lt * decay)
        out.append(s)
    return out


def door_servo() -> list[float]:
    n = int(SR * 0.75)
    rng = random.Random(606)
    noise = lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 420.0)
    out = []
    for i in range(n):
        t = i / SR
        env = math.sin(math.pi * min(1.0, t / 0.75)) ** 0.6
        motor = 0.28 * math.sin(math.tau * (75.0 + 35.0 * (t / 0.75)) * t)
        clunk = 0.45 * math.sin(math.tau * 64.0 * (t - 0.58)) * math.exp(-(t - 0.58) * 28.0) if t > 0.58 else 0.0
        out.append((motor * env + noise[i] * 0.28 * env + clunk) * 0.75)
    return out


def lamp_click() -> list[float]:
    n = int(SR * 0.045)
    rng = random.Random(707)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    out = []
    for i in range(n):
        t = i / SR
        snap = 0.5 * math.sin(math.tau * 1850.0 * t) * math.exp(-t * 140.0)
        out.append((snap + raw[i] * 0.25 * math.exp(-t * 110.0)) * 0.7)
    return out


def battery_low() -> list[float]:
    n = int(SR * 0.35)
    out = []
    for i in range(n):
        t = i / SR
        p1 = 1.0 if 0.0 <= t < 0.08 else 0.0
        p2 = 1.0 if 0.14 <= t < 0.22 else 0.0
        out.append(0.32 * math.sin(math.tau * 680.0 * t) * (p1 + p2))
    return out


def blackout_drop() -> list[float]:
    n = int(SR * 0.85)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = max(32.0, 260.0 * math.exp(-t * 3.8))
        phase += math.tau * freq / SR
        s = 0.55 * math.sin(phase) * math.exp(-t * 2.8)
        out.append(s)
    return out


def blackout_restore() -> list[float]:
    n = int(SR * 0.65)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 55.0 + 180.0 * (t / 0.65)
        phase += math.tau * freq / SR
        env = math.sin(math.pi * (t / 0.65))
        out.append(0.35 * math.sin(phase) * env)
    return out


def ui_click() -> list[float]:
    n = int(SR * 0.035)
    return [0.35 * math.sin(math.tau * 980.0 * (i / SR)) * math.exp(-(i / SR) * 160.0) for i in range(n)]


def countdown_tick() -> list[float]:
    n = int(SR * 0.12)
    return [0.38 * math.sin(math.tau * 440.0 * (i / SR)) * math.exp(-(i / SR) * 32.0) for i in range(n)]


def main() -> None:
    amb = Path("assets/audio/ambience")
    sfx = Path("assets/audio/sfx")
    ui = Path("assets/audio/ui")
    save_wav(amb / "lab_hum.wav", lab_hum())
    save_wav(amb / "blackout_drone.wav", blackout_drone())
    for idx in range(3):
        save_wav(sfx / f"step_concrete_{idx}.wav", step_concrete(10 + idx))
    for idx in range(2):
        save_wav(sfx / f"step_metal_{idx}.wav", step_metal(20 + idx))
        save_wav(sfx / f"hunter_step_{idx}.wav", hunter_step(30 + idx))
    save_wav(sfx / "hunter_breath.wav", hunter_breath())
    save_wav(sfx / "hunter_pursue.wav", hunter_pursue())
    save_wav(sfx / "hunter_capture.wav", hunter_capture())
    save_wav(sfx / "machinery_loop.wav", machinery_loop())
    save_wav(sfx / "fragment_complete.wav", chime([523.25, 659.25], 0.55, 5.5))
    save_wav(sfx / "door_servo.wav", door_servo())
    save_wav(sfx / "lamp_click.wav", lamp_click())
    save_wav(sfx / "battery_low.wav", battery_low())
    save_wav(sfx / "blackout_drop.wav", blackout_drop())
    save_wav(sfx / "blackout_restore.wav", blackout_restore())
    save_wav(sfx / "exit_unlock.wav", chime([440.0, 554.37, 659.25], 0.75, 4.0))
    save_wav(sfx / "extracted.wav", chime([523.25, 659.25, 783.99], 0.85, 3.5))
    save_wav(ui / "ui_click.wav", ui_click())
    save_wav(ui / "countdown_tick.wav", countdown_tick())
    save_wav(ui / "outcome_victory.wav", chime([392.0, 493.88, 587.33, 783.99], 1.2, 2.8))
    save_wav(ui / "outcome_partial.wav", chime([392.0, 466.16, 523.25], 1.0, 3.0))
    save_wav(ui / "outcome_defeat.wav", chime([220.0, 207.65, 164.81], 1.3, 2.2))
    print("Generated Phase 05C audio assets under assets/audio/")


if __name__ == "__main__":
    main()
