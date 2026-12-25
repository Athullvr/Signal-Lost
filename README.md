# SIGNAL LOST

**SIGNAL LOST** is a 2D top-down cooperative survival-horror LAN game built with Godot `4.7.2.stable` and authoritative ENet UDP multiplayer for **4–10 players** (validated cleanly at 4, 7, and 10 players on localhost; solo evaluation supported via **Solo Practice**).

> **Zero Internet Required:** Normal LAN multiplayer runs directly between peers over local Wi-Fi or Ethernet on UDP port **`31853`** with no external servers, cloud matchmaking, or databases. Optional remote play over long distances works cleanly via **Tailscale** ([docs/REMOTE_MULTIPLAYER_TAILSCALE.md](docs/REMOTE_MULTIPLAYER_TAILSCALE.md)).

---

## Quick Start

### Controls & Core Mechanics
- **Move:** `WASD` or Arrow keys
- **Sprint:** Hold `Shift` (faster travel; emits sprint noise heard by the Hunter outside the spawn sanctuary)
- **Interact / Repair / Rescue / Extract:** Hold `E`
  - **Signal Terminals:** 6 s hold
  - **Cooperative Relay:** 18 s on one pad, **6 s** when two active crew hold both pads simultaneously
  - **Rescue Captured Crew:** 3 s hold within the 45 s rescue window
  - **Extraction:** 1 s hold at the unlocked exit bulkhead
- **Flashlight:** Press `F` (120 s battery; low-battery warning at 15 s; two 10 s facility blackouts dim lights and shift ambience)
- **Menu / How to Play / Settings:** `Esc`
- **Dynamic Shortcut:** Safety-validated shutter opens at `75 s` and closes at `210 s` without stranding players, captives, objectives, or the exit.
- **Required Signal Fragments:** `3` (4–5 players) · `4` (6–7 players) · `5` (8–10 players).

### Hosting & Joining
1. **Host:** Launch **SIGNAL LOST** → **Host Game** → leave listen address `0.0.0.0` (binds all interfaces, including LAN Wi-Fi and Tailscale) and UDP port `31853` → **Create Lobby**. Click **Copy** beside the displayed session address (`LAN` or `Tailscale` IPv4).
2. **Guests:** Launch **SIGNAL LOST** → **Join Game** → enter the host's LAN IP (e.g., `192.168.1.24`) or Tailscale IP (`100.x.y.z`) and UDP port `31853` → **Connect**.
3. **Solo Evaluation:** Select **Solo Practice** on the title menu to inspect controls, movement, objectives, and the Facility in a single-player lobby.

---

## Running Without Export Templates (Linux Source Launch)

If standalone binaries are not yet exported, run directly with Godot `4.7.2.stable`:

```sh
# Production default (Protocol v5: ENet range coding + input suppression)
godot --path .

# Collect per-round host/guest LAN telemetry (writes to user://lan-telemetry/)
godot --path . -- --lan-telemetry

# Experimental Compact Candidate (Protocol v7, 1,549.5 B/s @ 7p localhost; all peers must pass it)
godot --path . -- --compact-snapshots --lan-telemetry

# Uncompressed Reference Baseline (Protocol v4; all peers must pass it)
godot --path . -- --reference --lan-telemetry

# Development mode (allows 1-3 player starts and unlocks Bunker / Woods previews)
godot --path . -- --development --preview-bunker
godot --path . -- --development --preview-woods
```

Optional overrides: `--low-lighting` (reduced lighting cost), `--lan-telemetry-dir <dir>` (custom telemetry folder; default `user://lan-telemetry` is writable in standalone builds).

---

## Standalone Desktop Export Status

Export presets for **Linux (`x86_64`)** and **Windows Desktop (`x86_64`)** are configured in [export_presets.cfg](export_presets.cfg) using the GL Compatibility renderer, original icon [assets/ui/app_icon.png](assets/ui/app_icon.png), and exclusions stripping `.git/`, `.mcp/`, raw benchmarks, reference photos, and dev scripts.

- **Current Blocker:** Official Godot `4.7.2.stable` export templates are not yet installed in `~/.local/share/godot/export_templates/4.7.2.stable/`.
- Install the official `Godot_v4.7.2-stable_export_templates.tpz` archive into `~/.local/share/godot/export_templates/4.7.2.stable/`, then export:
  ```sh
  mkdir -p build/linux build/windows
  godot --headless --path . --export-release "Linux" build/linux/signal-lost.x86_64
  godot --headless --path . --export-release "Windows Desktop" build/windows/signal-lost.exe
  ```
- **Platform Status:**
  - **Linux x86_64 (from project):** Verified graphical Compatibility renderer (`4.7.2.stable`, Mesa Intel UHD), localhost multiplayer, audio, and UI suites. Standalone exported binary verification awaits template installation.
  - **Windows x86_64:** Export preset configured; export generation and runtime validation are **pending** template installation & Windows testing.
  - **Physical LAN Wi-Fi & Tailscale Remote Play:** Prepared; field trials pending user execution (see [PHASE_07_LAN_TEST_GUIDE.md](PHASE_07_LAN_TEST_GUIDE.md) and [docs/REMOTE_MULTIPLAYER_TAILSCALE.md](docs/REMOTE_MULTIPLAYER_TAILSCALE.md)).
  - **Android (Phase 08C):** Not implemented; architectural prep in [docs/ANDROID_PREPARATION.md](docs/ANDROID_PREPARATION.md).

---

## Networking Summary (Localhost Lab Baselines, 7 Players)

| Protocol Configuration | CLI Flag | Mean ENet / Client | Est. IPv4 / Client | Status |
| --- | --- | ---: | ---: | --- |
| Reference v4 | `--reference` | 4,249.2 B/s | 5,856–5,858 B/s | Lab comparison reference |
| **Lossless v5 (Default)** | *(none)* | **2,898.9 B/s** | 4,037–4,043 B/s | **Production default** |
| Compact v7 | `--compact-snapshots` | 1,549.5 B/s | 2,684–2,685 B/s | Eligible release candidate pending Wi-Fi validation |

All historical engineering reports remain preserved in the root `PHASE_*.md` files (Phase 08A reorganization had not yet moved them), and Phase 08B release notes are in [docs/reports/PHASE_08B_RELEASE_REPORT.md](docs/reports/PHASE_08B_RELEASE_REPORT.md).
