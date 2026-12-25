# SIGNAL LOST

**SIGNAL LOST** is a 2D top-down cooperative survival-horror LAN game built with Godot `4.7.2.stable` and authoritative ENet UDP multiplayer for **4–10 players** (tuned for 6–7 players; **Solo Practice** included for single-evaluator exploration).

![Main Menu](docs/screenshots/phase-05b5-screenshots/01-main-menu.png)

> **Zero Internet Required:** Local LAN Wi-Fi multiplayer runs directly between peers over UDP port **`31853`** with no internet access, external servers, or cloud matchmaking. Optional long-distance play over WireGuard virtual LAN works cleanly via **Tailscale** ([docs/REMOTE_MULTIPLAYER_TAILSCALE.md](docs/REMOTE_MULTIPLAYER_TAILSCALE.md)).

---

## Screenshots

| Containment Facility (Active Round) | Cooperative Relay Station |
| :---: | :---: |
| ![Gameplay HUD](docs/screenshots/phase-05b5-screenshots/05-gameplay-hud.png) | ![Cooperative Relay](docs/screenshots/phase-05b5-screenshots/07-coop-relay.png) |

---

## Installation & Running

### Standalone Cross-Platform Releases (v0.9.0)
1. **Linux (`x86_64`):** Unzip `Signal-Lost-v0.9.0-Linux-x86_64.zip` and run `./signal-lost.x86_64`.
2. **Windows (`x86_64`):** Extract `Signal-Lost-v0.9.0-Windows-x86_64.zip` (keeping `signal-lost.exe` and `signal-lost.pck` in the same folder) and launch `signal-lost.exe`.
3. **Android (`arm64-v8a`):** Install `build/dist/Signal-Lost-v0.9.0-Android-arm64-debug.apk` via `adb install -r` or sideloading (see [docs/ANDROID_MULTIPLAYER_GUIDE.md](docs/ANDROID_MULTIPLAYER_GUIDE.md)). *Note: physical Android runtime, Windows runtime, and physical multi-device Wi-Fi field tests remain pending.*
*(Linux source launch without archives: `godot --path .`; see [CHANGELOG.md](CHANGELOG.md) for `v0.9.0` vs `v0.8.2` release notes.)*

### Wire Flags (All Peers Must Match)
```sh
# Production default (Protocol v5: ENet range coding + unchanged-input suppression)
./signal-lost.x86_64

# Experimental Compact Candidate (Protocol v7: 1,549.5 B/s @ 7p localhost)
./signal-lost.x86_64 -- --compact-snapshots

# Uncompressed Reference Baseline (Protocol v4)
./signal-lost.x86_64 -- --reference

# Collect host/client telemetry JSON (writes to writable user://lan-telemetry/)
./signal-lost.x86_64 -- --lan-telemetry

# Development mode (allows 1–3 player lobbies and unlocks Bunker & Woods previews)
./signal-lost.x86_64 -- --development
```

---

## Gameplay & Controls

### Controls
- **Move:** `WASD` or Arrow Keys *(Desktop)* · Drag lower-left virtual thumbstick *(Android)*
- **Sprint:** Hold `Shift` / Hold **SPRINT** *(faster travel; emits footsteps noise outside the spawn sanctuary heard by the Hunter)*
- **Repair / Relay / Rescue / Extract:** Hold `E` / Hold **ACT**
- **Flashlight:** Press `F` / Tap **LAMP** *(120 s active battery; low-battery warning at 15 s; two 10 s facility blackouts dim lights)*
- **Expedition Menu / How to Play / Settings:** Press `Esc` / Tap **Menu** (top right)

### Winning, Capture & Rescue (8:00 Limit)
- **Signal Fragments:** Repair required fragments (**3** at 4–5 players, **4** at 6–7 players, **5** at 8–10 players) across **Signal Terminals (`6 s`)** and the **Cooperative Relay (`18 s` solo on one pad, `6 s` with two crew holding both pads)**.
- **Dynamic Shortcut:** A safety-validated shutter opens at `75 s` and closes at `210 s` without stranding crew, captives, objectives, or the exit.
- **Capture & Rescue:** Captured crew remain rescuable for **`45 s`** via a **`3 s`** `E` hold (`2 s` immunity afterward).
- **Extraction:** Hold `E` for `1 s` at the unlocked exit bulkhead. Remaining active crew play on until everyone escapes (**Victory**), survivors extract while others fail (**Partial Escape**), no rescuable crew remain (**Defeat**), or the clock runs out (**Time Expired**).

### Environments
- **The Containment Facility:** **Released** for standard play.
- **The Forgotten Bunker** & **The Hollow Woods:** Development previews (`--development` + `--preview-bunker` / `--preview-woods`), still gated pending multi-device manual acceptance.

---

## Solo Practice, Hosting & Joining

- **Solo Practice:** Click **Solo Practice** on the title menu to open a 1-player local round (`127.0.0.1`) to inspect movement, lighting, objectives, and extraction.
- **Host Game:** Choose **Host Game** → leave `0.0.0.0` (listens on LAN Wi-Fi and Tailscale interfaces) and UDP port `31853` → **Create Lobby** → click **Copy** beside the address.
- **Join Game:** Choose **Join Game** → enter the host's LAN IPv4 (`192.168.x.x` / `10.x.x.x`) or Tailscale IPv4 (`100.x.y.z`) and UDP port `31853` → **Connect**.

---

## Networking Performance Summary (Localhost, 7 Players)

| Wire Mode | Combined ENet / Client | Est. IPv4 / Client | Latency P50 / P95 | Status |
| --- | ---: | ---: | ---: | --- |
| Reference v4 (`--reference`) | 4,249.2 B/s | 5,856–5,858 B/s | 66.5–66.6 / 83.4 ms | Baseline reference |
| **Lossless v5 (Default)** | **2,898.9 B/s** | 4,037–4,043 B/s | 66.4 / 83.3–83.4 ms | **Production default** |
| Compact v7 (`--compact-snapshots`) | 1,549.5 B/s (**−63.5%**) | 2,684–2,685 B/s | 66.4 / 67.2–83.1 ms | Phase 07 Wi-Fi release candidate |

*(All figures above are localhost loopback; real 802.11 physical Wi-Fi and remote Tailscale field tests remain pending.)*

---

## Documentation Index

- **[Consolidated Technical Report](docs/TECHNICAL_REPORT.md)** — interviewer engineering summary
- **[Gameplay Guide](docs/GAMEPLAY_GUIDE.md)** — full rules, controls, and preview selection
- **[Architecture](docs/ARCHITECTURE.md)** & **[Networking Reference](docs/NETWORKING.md)** — listen server, channels, compact codec, recovery
- **[Benchmark Results](docs/BENCHMARK_RESULTS.md)** & **[Benchmark Specification](docs/BENCHMARK_SPEC.md)** — Phase 06F raw comparisons & methodology
- **[LAN Wi-Fi Test Guide](docs/LAN_TEST_GUIDE.md)** & **[Android Multiplayer Guide](docs/ANDROID_MULTIPLAYER_GUIDE.md)** — physical multi-device checklists, APK setup, & `tshark` commands
- **[Changelog](CHANGELOG.md)** — `v0.9.0` cross-platform preview release history and known limitations
- **[Tailscale Remote Multiplayer Guide](docs/REMOTE_MULTIPLAYER_TAILSCALE.md)** — friend onboarding & direct-vs-DERP diagnostics
- **[Developer Guide](docs/DEVELOPMENT.md)** & **[Android Preparation](docs/ANDROID_PREPARATION.md)**
- Historical phase artifacts: [docs/reports/](docs/reports/)
